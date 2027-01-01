import Foundation
import Testing

@testable import HomerDomain

private struct HelpSamples: Decodable {
    let first, additional, fragments, review, stress, ambiguity, expansion, prompts, concern: [String: [String]]
    let none, safety, routine, noPickup: [String]
    static func read() throws -> Self {
        try VectorFixtures.decode(Self.self, fromVector: "help-questions.json")
    }
}

struct HelpSearchTests {
    @Test func firstAdviceForAnOfferOrTruckInEitherLanguage() throws {
        typealias Cases = [String: [String: [String]]]
        let cases = try VectorFixtures.decode(Cases.self, fromVector: "before-hiring.json")
        let totals = ["first": 199, "more": 160, "mixed": 80]
        #expect(Set(cases.keys) == Set(totals.keys))
        for (name, groups) in cases {
            var missed: [String] = []
            for (expected, questions) in groups {
                for text in questions {
                    var flow = HelpSearch()
                    flow.type(text)
                    let first = flow.first
                    let danger = TruckGuide(spanish: false)[.danger]
                    if expected == "routine" {
                        if flow.choices.contains(where: { $0.title == danger }) { missed.append(text) }
                        continue
                    }
                    let actual = first?.title == danger ? "safety" : first?.concern?.rawValue ?? first?.tool.rawValue
                    guard expected == actual, let first else {
                        missed.append(text)
                        continue
                    }
                    #expect(flow.choices.filter { $0.tool == first.tool }.count == 1)
                    #expect(flow.choices.count <= HelpSearch.maximumResults)
                    flow.changeLanguage()
                    let translated = try #require(flow.first)
                    #expect(translated.tool == first.tool && translated.concern == first.concern)
                    #expect(translated.title != first.title)
                    if expected == "safety" {
                        #expect(translated.title == TruckGuide(spanish: true)[.danger])
                    }
                    let target = flow.choose(translated, in: .init())
                    let pick = try #require(target)
                    #expect(pick.spanish && pick.tool == first.tool && pick.concern == first.concern)
                    #expect(flow.query.isEmpty && flow.finished)
                }
            }
            #expect(groups.values.map(\.count).reduce(0, +) == totals[name])
            #expect(missed.isEmpty, "Check \(missed.count) results in \(name) · \(missed.sorted())")
        }
    }

    @Test func matchAnEnglishOrSpanishQuestionBeforeSetupInEitherDisplayLanguage() throws {
        let examples = try HelpSamples.read()
        #expect(Set(examples.first.keys).union(examples.expansion.keys) == Set(HelpTool.allCases.map(\.rawValue)))
        var total = 0
        for set in [
            examples.first, examples.additional, examples.fragments, examples.review, examples.stress,
            examples.ambiguity, examples.expansion,
        ] {
            for (expected, questions) in set {
                for question in questions {
                    var flow = HelpSearch()
                    flow.type(question)
                    total += 1
                    let ranking = flow.choices.map(\.tool)
                    #expect(
                        flow.mode == .results && ranking.first?.rawValue == expected, "Unexpected topic for \(question)"
                    )
                    #expect(ranking.count <= HelpSearch.maximumResults && Set(ranking).count == ranking.count)
                    #expect((flow.directHelp != nil) != ranking.contains(.urgent))
                    let label = flow.first?.title
                    flow.changeLanguage()
                    #expect(flow.choices.map(\.tool) == ranking && flow.spanish && flow.query == question)
                    #expect(label != flow.first?.title, "Check translation of \(expected)")
                    let prepared = try #require(flow.first)
                    let pick = flow.choose(prepared, in: .init())
                    let request = try #require(pick)
                    #expect(request.spanish)
                    #expect(flow.finished && flow.query == "" && flow.choices.isEmpty)
                }
            }
        }
        #expect(total >= 746)
    }

    @Test func aPaymentAlreadyMadeOpensADifferentSectionFromPressureOrAnUnknownCrew() throws {
        let samples = try HelpSamples.read()
        #expect(Set(samples.concern.keys) == Set(TruckGuide.topics.map(\.rawValue)))
        var count = 0
        for (key, questions) in samples.concern {
            for text in questions {
                var flow = HelpSearch(spanish: true)
                flow.type(text)
                count += 1
                let first = try #require(flow.first)
                #expect(first.tool == .urgent && first.concern?.rawValue == key, "Check \(text)")
                let label = try #require(HelpWords.Phrase(rawValue: key))
                #expect(first.title == flow.words(label))
                let pick = flow.choose(first, in: .init())
                let request = try #require(pick)
                #expect(request.spanish && request.tool == .urgent && request.concern?.rawValue == key)
                #expect(flow.choose(first, in: .init()) == nil)
            }
        }
        #expect(count >= 194)
    }

    @Test func aLateDeliveryOrAnOldMattressIsNotAMissedMoverAndHousingStillComesFirst() throws {
        let samples = try HelpSamples.read()
        #expect(samples.noPickup.count >= 41)
        #expect(samples.concern["pickup", default: []].count >= 80)
        for text in samples.noPickup {
            var flow = HelpSearch()
            flow.type(text)
            #expect(!flow.choices.contains { $0.concern == .pickup }, "Check \(text)")
        }
        for text in [
            "eviction and missed pickup", "lockout notice, missed pickup",
            "no llegaron los de la mudanza y me están desalojando", "the movers are late and i need shelter",
        ] {
            var flow = HelpSearch(spanish: true)
            flow.type(text)
            #expect(flow.first?.tool == .housing)
            #expect(flow.choices.dropFirst().first?.concern == .pickup, "Check \(text)")
        }
    }

    @Test func dangerWordsShowConditionalHelpButAnAddressOrBillDoesNot() throws {
        let sample = try HelpSamples.read()
        #expect(sample.safety.count >= 24 && sample.routine.count >= 19)
        for spanish in [true, false] {
            let danger = TruckGuide(spanish: spanish)[.danger]
            for text in sample.safety {
                var flow = HelpSearch(spanish: spanish)
                flow.type(text)
                let first = try #require(flow.first)
                #expect(first.title == danger && first.tool == .urgent && first.concern == nil, "Check \(text)")
                #expect(flow.choices.filter { $0.tool == .urgent }.count == 1)
                #expect(flow.choices.count <= HelpSearch.maximumResults && !flow.finished)
                #expect(flow.choose(first, in: .init())?.tool == .urgent)
            }
            for text in sample.routine {
                var flow = HelpSearch(spanish: spanish)
                flow.type(text)
                #expect(!flow.choices.contains { $0.title == danger }, "Check \(text)")
            }
        }
    }

    @Test func unknownAndOverlongInputsOfferDirectHelpWithoutInventingAnAnswer() throws {
        let sample = try HelpSamples.read()
        #expect(sample.none.count >= 45)
        var flow = HelpSearch()
        for input in sample.none {
            flow.type(input)
            #expect(flow.mode == .empty && flow.first == nil && flow.directHelp?.tool == .urgent, "Check \(input)")
            #expect(flow.directHelp?.concern == nil)
            flow.changeLanguage()
            #expect(flow.mode == .empty && flow.query == input && flow.first == nil)
        }
        let long = String(repeating: "\u{301}", count: 200_000) + "mail"
        for q in [long, String(repeating: "x", count: 161), String(repeating: "🚌", count: 81)] {
            flow.type(q)
            #expect(flow.mode == .limit && flow.query.isEmpty && flow.first == nil)
            flow.changeLanguage()
            #expect(flow.mode == .limit && flow.directHelp?.tool == .urgent)
        }
        flow.type("mail" + String(repeating: " ", count: 156))
        #expect(flow.first?.tool == .mail)
        flow.type("  \t\n")
        #expect(flow.mode == .browse && flow.choices.count == 17)
        #expect(flow.first?.tool == .urgent && flow.directHelp == nil)
        flow.type("☂")
        let button = try #require(flow.directHelp)
        #expect(flow.choose(button, in: .init())?.tool == .urgent)
    }

    @Test func theTitleInEitherLanguageFindsTheNamedTool() throws {
        let sample = try HelpSamples.read()
        var total = 0
        for spanish in [true, false] {
            let labels = HelpWords(spanish: spanish)
            var flow = HelpSearch(spanish: !spanish)
            for topic in HelpLibrary.topics {
                let openers = try #require(sample.prompts[spanish ? "es" : "en"])
                for prefix in [""] + openers {
                    flow.type(prefix + labels(topic.title))
                    #expect(flow.first?.tool == topic.tool)
                    total += 1
                }
            }
        }
        #expect(total == 272)
    }

    @Test func aRepeatedWordCannotBuryASeparateIssue() throws {
        for pair in ["parking permit", "correo cargo", "lost mail", "truck weight", "rental deposit", "claim coverage"]
        {
            var flow = HelpSearch()
            flow.type(pair)
            let order = flow.choices.map(\.tool)
            let last = try #require(pair.split(separator: " ").last)
            flow.type(pair + String(repeating: " " + last, count: 8))
            #expect(!order.isEmpty && flow.choices.map(\.tool) == order, "Check \(pair)")
        }
    }

    @Test func retypingClearingSwitchingAndReopeningInvalidateEveryOldChoice() throws {
        var flow = HelpSearch()
        let initial = try #require(flow.first)
        flow.type("mail")
        let first = try #require(flow.first)
        let recovery = try #require(flow.directHelp)
        flow.type("correo")
        let spanishWord = try #require(flow.first)
        flow.changeLanguage()
        let translated = try #require(flow.first)
        flow.type("")
        flow.type("mail")
        for stale in [initial, first, recovery, spanishWord, translated] {
            #expect(flow.choose(stale, in: .init()) == nil)
            #expect(!flow.finished && flow.query == "mail")
        }
        let current = try #require(flow.first)
        flow.close()
        flow.type("parking")
        #expect(flow.finished && flow.directHelp == nil && flow.choices.isEmpty && flow.query.isEmpty)
        var second = HelpSearch(spanish: true)
        second.type("mail")
        #expect(second.choose(current, in: .init()) == nil)
        let row = try #require(second.first)
        #expect(second.choose(row, in: .init())?.tool == .mail)
    }

    @Test func resultsDescribeTheOpenContextWithoutReadingAnyOfItsNames() throws {
        var original = OvernightTrip()
        try original.setupMail()
        let unique = "Coriander Quartz"
        try original.setHomes(pickup: unique, delivery: unique)
        original.addRoom(unique)
        original.name = unique
        try original.select(unique)
        let current = HelpContext(original.board)
        var flow = HelpSearch(context: current, spanish: true)
        #expect(flow.groups.count == 4 && flow.choices.map(\.tool) == HelpTool.allCases)
        let topics = flow.choices
        for row in topics {
            let linked = ![HelpTool.math, .company, .cleanout, .coverage, .packing, .housing, .refund].contains(row.tool)
            #expect(row.scope == flow.words(linked ? .uses : .separate))
            #expect(row.language == nil)
            #expect(!row.title.contains(unique) && !row.hint.contains(unique))
        }
        flow.type(unique)
        #expect(flow.mode == .empty && flow.directHelp != nil)
        flow.type("utilities")
        let row = try #require(flow.first)
        let another = HelpContext(OvernightTrip().board)
        #expect(flow.choose(row, in: another) == nil)
        #expect(flow.finished && flow.query.isEmpty && flow.groups.isEmpty)
        var active = HelpSearch(context: current)
        active.type("correo")
        let beforeClose = try #require(active.first)
        try original.add(.stage(.closed))
        let ended = HelpContext(original.board)
        #expect(active.choose(beforeClose, in: ended) == nil && active.finished)
        var closed = HelpSearch(context: ended)
        closed.type("correo")
        #expect(closed.first?.scope == closed.words(.closed))
        #expect(HelpSearch().choices.allSatisfy { $0.scope == nil })
    }
}
