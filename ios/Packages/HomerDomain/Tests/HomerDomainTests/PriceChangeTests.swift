import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct PriceChangeTests {
    typealias Check = PriceChangeReview
    typealias Key = Check.Key
    private struct Example: Decodable {
        let path, ask, notes, links: [String]
        let lead: String
    }

    @Test func everyPublishedDecisionLeadsToItsOwnQuestionInBothLanguages() throws {
        let rows = try VectorFixtures.decode([Example].self, fromVector: "estimate-changes.json")
        var expected = Set<[Key]>()
        for row in rows {
            let keys = try row.path.map { try #require(Key(rawValue: $0)) }
            #expect(expected.insert(keys).inserted)
            #expect((2...3).contains(keys.count))
            var flow = Check()
            for option in keys {
                let page = try #require(flow.page)
                #expect(page.options.contains(option))
                #expect(page.script.isEmpty)
                #expect(page.sites.isEmpty)
                #expect(page.notes.isEmpty)
                let token = flow.revision
                try #require(flow.apply(.choose(option), from: token) == true)
                #expect(flow.apply(.choose(option), from: token) == false)
                #expect(flow.apply(.leave, from: token) == false)
            }
            let end = try #require(flow.page)
            #expect(end.title == .result)
            #expect(end.options.isEmpty)
            #expect(end.note.rawValue == row.lead)
            #expect(end.script.map(\.rawValue) == row.ask)
            #expect(end.notes.map(\.rawValue) == row.notes)
            #expect(end.sites.map(\.rawValue) == row.links)
            #expect(end.sites.allSatisfy { $0.url?.scheme == "https" })
            let text = end.request(spanish: false)
            let translation = end.request(spanish: true)
            #expect(text.hasSuffix("I’m asking for information only."))
            #expect(translation.hasSuffix("Solo solicito información."))
            #expect(text.count < 290 && translation.count < 300)
            #expect(!text.contains("$") && !translation.contains("$"))
            #expect(flow.apply(.switchLanguage, from: flow.revision) == true)
            #expect(flow.spanish)
            #expect(flow.path == keys)
            #expect(flow.page == end)
            #expect(flow.apply(.choose(.us), from: flow.revision) == false)
            #expect(flow.apply(.back, from: flow.revision) == true)
            #expect(flow.page?.note.rawValue == row.lead)
            #expect(flow.page?.title == .reason)
            #expect(flow.page?.script.isEmpty == true)
            #expect(flow.apply(.restart, from: flow.revision) == true)
            #expect(flow.path.isEmpty)
            #expect(flow.spanish)
        }
        func walk(_ path: [Key]) throws -> Set<[Key]> {
            let step = try #require(Check.review(path))
            if step.options.isEmpty {
                #expect(step.title == .result)
                return [path]
            }
            try #require(path.count < 3)
            #expect(Set(step.options).count == step.options.count)
            var answers = Set<[Key]>()
            for choice in step.options { answers.formUnion(try walk(path + [choice])) }
            return answers
        }
        #expect(expected.count == 56)
        #expect(try walk([]) == expected)
    }

    @Test func aSecondTapOrPreviousLanguageCannotActOnThisPage() throws {
        var flow = Check(spanish: true)
        let first = flow.revision
        #expect(flow.apply(.back, from: first) == false)
        #expect(flow.apply(.restart, from: first) == false)
        #expect(flow.apply(.choose(.usPart), from: first) == false)
        #expect(flow.apply(.choose(.wa), from: first) == true)
        let state = flow.revision
        #expect(flow.apply(.choose(.us), from: first) == false)
        #expect(flow.apply(.switchLanguage, from: state) == true)
        #expect(flow.apply(.choose(.waStarted), from: state) == false)
        #expect(flow.apply(.choose(.waStarted), from: flow.revision) == true)
        #expect(flow.apply(.choose(.items), from: flow.revision) == true)
        #expect(flow.page?.notes.contains(.waRates) == true)
        for _ in 0..<3 { #expect(flow.apply(.back, from: flow.revision) == true) }
        #expect(flow.apply(.choose(.wa), from: first) == false)
        for key in [Key.us, .usPart, .paperwork] {
            #expect(flow.apply(.choose(key), from: flow.revision) == true)
        }
        let end = try #require(flow.page)
        #expect(end.notes == [.usStandard, .usPaper])
        #expect(end.note == .usCheckPart)
        #expect(end.request(spanish: false).contains("before loading"))
        let revision = flow.revision
        #expect(flow.apply(.leave, from: revision) == true)
        #expect(flow.apply(.back, from: revision) == false)
        #expect(flow.apply(.restart, from: flow.revision) == false)
        #expect(flow.apply(.switchLanguage, from: flow.revision) == false)
        #expect(flow.page == nil)
        #expect(flow.path.isEmpty)
    }

    @Test func impossiblePathsDoNotYieldAdvice() {
        for picks: [Key] in [
            [.usPart], [.us, .waUnknown], [.wa, .usAfter, .bill], [.other, .waBefore], [.wa, .size],
            [.us, .usAfter, .bill, .items], [.other, .required, .requested], [.entry], [.otherScope], [.us, .wa],
            [.us, .usPart, .usGuide],
        ] {
            #expect(Check.review(picks) == nil)
        }
    }

    @Test func publicSourcesAndScopeAreVisible() {
        let en = PriceChangeWords()
        let es = PriceChangeWords(spanish: true)
        for key in Key.allCases {
            #expect(!en(key).isEmpty && !es(key).isEmpty)
        }
        #expect(Key.allCases.compactMap(\.url).count == 6)
        #expect(Key.waRule.url?.host == "app.leg.wa.gov")
        #expect(Key.usRule.url?.host == "www.ecfr.gov")
        #expect(Key.usForms.url?.host == "www.fmcsa.dot.gov")
        #expect(en(.waStandard).contains("before the additional work"))
        #expect(es(.waStandard).contains("antes del trabajo adicional"))
        #expect(en(.usStandard).contains("mutual agreement before loading"))
        #expect(es(.usStandard).contains("acuerdo mutuo antes de cargar"))
        #expect(es(.usPaper).contains("Rescission of Old Estimate"))
        #expect(en(.usNotice).contains("an hour to decide"))
        #expect(es(.usLater).contains("30 días"))
        #expect(es(.usVolume).contains("fórmula escrita"))
        #expect(es(.usRequest).contains("presupuesto vinculante"))
        #expect(es(.usItems).contains("no vinculante"))
    }

    @Test func revisedEstimateDoesNotHideRefusalOrAlterAnOrdinaryWeightQuestion() throws {
        let questions = try VectorFixtures.decode([String: [String]].self, fromVector: "estimate-questions.json")
        #expect(questions["higher"]?.count == 68)
        #expect(questions.values.flatMap { $0 }.count == 167)
        for (key, samples) in questions {
            for text in samples {
                var flow = HelpSearch()
                flow.type(text)
                let first = try #require(flow.first)
                let urgent = TruckGuide.topics.contains { $0.rawValue == key }
                #expect(first.tool.rawValue == (urgent ? "urgent" : key), "Expected \(key) for \(text)")
                #expect(first.concern?.rawValue == (urgent ? key : nil), "Check \(text)")
                flow.changeLanguage()
                let spanish = try #require(flow.first)
                let chosen = flow.choose(spanish, in: .init())
                let next = try #require(chosen)
                #expect(next.spanish, "Check tool language for \(key)")
                #expect(next.tool == first.tool && next.concern == first.concern, "Check \(text)")
                #expect(flow.query.isEmpty)
            }
        }
    }
}
