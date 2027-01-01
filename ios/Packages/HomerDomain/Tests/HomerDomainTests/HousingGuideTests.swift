import Foundation
import Testing

@testable import HomerDomain

private struct HousingSamples: Decodable {
    let topics, others: [String: [String]]
    let unknown, safety, also, otherService, unrelated: [String]
    static func read() throws -> Self {
        try VectorFixtures.decode(Self.self, fromVector: "renter-help.json")
    }
}

struct HousingGuideTests {
    @Test func sameQuestionsReachTheSameEightPagesFromEitherLanguage() throws {
        let samples = try HousingSamples.read()
        #expect(Set(samples.topics.keys) == Set(HousingTopic.allCases.map(\.rawValue)))
        let danger = TruckGuide()[.danger]
        for topic in HousingTopic.allCases {
            let expected = topic.page
            let prompts = try #require(samples.topics[topic.rawValue])
            #expect(prompts.count >= 20)
            let labels = [false, true].map { HousingWords(spanish: $0)(expected.title) }
            for question in prompts + labels {
                var search = HelpSearch()
                search.type(question)
                let urgent = samples.safety.contains(question) || question == "necesitamos albergue de emergencia"
                let index = urgent ? 1 : 0
                if urgent { #expect(search.first?.title == danger) }
                let old = try #require(search.choices.dropFirst(index).first)
                #expect(old.tool == .housing && old.housing == topic, "Heard \(question)")
                #expect(old.title == labels[0] && old.concern == nil)
                search.changeLanguage()
                #expect(search.choose(old, in: .init()) == nil)
                let current = try #require(search.choices.dropFirst(index).first)
                #expect(current.title == labels[1] && current.hint == HousingWords(spanish: true)(expected.summary))
                let choice = search.choose(current, in: .init())
                let open = try #require(choice)
                #expect(open.tool == .housing && open.housing == topic && open.spanish)
                #expect(search.finished && search.query.isEmpty && search.choices.isEmpty)
                #expect(search.choose(current, in: .init()) == nil)
                let guide = HousingGuide(spanish: open.spanish, topic: open.housing)
                #expect(guide.title == current.title)
            }
        }
        for question in samples.unknown {
            var search = HelpSearch()
            search.type(question)
            #expect(search.first?.tool == .housing && search.first?.housing == nil, "Heard \(question)")
        }
    }

    @Test func keepOtherProblemsAndImmediateDangerDistinct() throws {
        let samples = try HousingSamples.read()
        for (key, questions) in samples.others {
            for question in questions {
                var search = HelpSearch(spanish: true)
                search.type(question)
                #expect(search.first?.tool.rawValue == key, "Heard \(question)")
                #expect(search.first?.housing == nil)
            }
        }
        #expect(samples.unrelated.count >= 118)
        #expect(samples.topics.values.joined().count >= 207)
        for q in samples.otherService {
            var search = HelpSearch()
            search.type(q)
            #expect(search.first?.housing == .notice && search.choices.dropFirst().first?.tool == .utility)
        }
        for q in samples.unrelated {
            var search = HelpSearch()
            search.type(q)
            #expect(search.first?.tool != .housing, "Heard \(q)")
        }
        for q in samples.also {
            var search = HelpSearch()
            search.type(q)
            #expect(search.first?.housing == .notice && search.choices.dropFirst().first?.tool == .mail)
        }
        for question in samples.safety {
            var search = HelpSearch(spanish: true)
            search.type(question)
            let first = try #require(search.first)
            #expect(first.tool == .urgent && first.housing == nil && first.concern == nil)
            #expect(first.title == TruckGuide(spanish: true)[.danger])
            let rent = try #require(search.choices.dropFirst().first)
            #expect(rent.tool == .housing && rent.housing != nil && !search.finished)
            #expect(search.choose(rent, in: .init())?.housing == rent.housing)
        }
    }

    @Test func aStaleTapCannotChangeAChoiceOrReachAnotherGuide() {
        for topic in HousingTopic.allCases {
            var guide = HousingGuide(spanish: false)
            let menu = guide.epoch
            let acceptedEmptyMenu = guide.follow(.all, from: menu)
            #expect(!acceptedEmptyMenu)
            let opened = guide.follow(.show(topic), from: menu)
            #expect(opened)
            let first = guide.epoch
            let changedFromOldMenu = guide.follow(.language, from: menu)
            #expect(!changedFromOldMenu)
            let jumped = guide.follow(.show(.listing), from: first)
            #expect(!jumped)
            #expect(guide.topic == topic && !guide.spanish)
            let changedLanguage = guide.follow(.language, from: first)
            #expect(changedLanguage)
            #expect(guide.topic == topic && guide.spanish)
            let leftAfterLanguageChange = guide.follow(.all, from: first)
            #expect(!leftAfterLanguageChange)
            let canGo = topic == .notice || topic == .arrears
            #expect(guide.offersCourt == canGo)
            let moved = guide.follow(.show(.court), from: guide.epoch)
            #expect(moved == canGo && guide.topic == (canGo ? .court : topic))
            let returned = guide.follow(.all, from: guide.epoch)
            #expect(returned)
            #expect(guide.topic == nil && guide.spanish && guide.title == guide.words(.title))
            let selectedAgain = guide.follow(.show(topic), from: menu)
            #expect(!selectedAgain)
            let v = guide.epoch
            guide.close()
            let usedAfterClose = guide.follow(.show(.court), from: v)
            #expect(!usedAfterClose)
            let reopenedAfterClose = guide.follow(.show(.court), from: guide.epoch)
            #expect(!reopenedAfterClose)
            let changedAfterClose = guide.follow(.language, from: guide.epoch)
            #expect(!changedAfterClose)
            #expect(guide.closed && guide.topic == nil)
        }
    }

    @Test func phoneLabelsNumbersAndLinksStayTogether() throws {
        let expected: [HousingPhone: (String, String)] = [
            .screening: ("1-855-657-8387", "tel:+18556578387"),
            .family: ("206-245-1026", "tel:+12062451026"),
            .city: ("206-684-5700", "tel:+12066845700"),
            .referral: ("211", "tel:211"),
            .backup: ("1-877-211-9274", "tel:+18772119274"),
            .youth: ("1-800-495-7802", "tel:+18004957802"),
        ]
        #expect(Set(expected.keys) == Set(HousingPhone.allCases))
        #expect(Set(expected.keys) == Set(HousingTopic.allCases.flatMap(\.page.contacts)))
        #expect(Set(HousingReference.allCases) == Set(HousingTopic.allCases.flatMap(\.page.resources)))
        let languages = [HousingWords(), HousingWords(spanish: true)]
        for (key, pair) in expected {
            let entry = key.number
            #expect(entry.digits == pair.0 && entry.link?.absoluteString == pair.1)
            #expect(languages[0](entry.label) != languages[1](entry.label))
        }
        for row in HousingTopic.allCases.map(\.page) {
            #expect(!row.resources.isEmpty && !row.detail.isEmpty)
            #expect(row.contacts.contains(.referral) == row.contacts.contains(.backup))
            #expect(row.contacts.contains(.referral) == row.resources.contains(.hours))
            #expect(row.contacts.contains(.referral) == row.resources.contains(.statewide))
            #expect(Set(row.contacts).count == row.contacts.count)
            #expect(Set(row.resources).count == row.resources.count)
            for w in languages {
                let prompts = [row.scope, row.title, row.summary, row.lead, row.script, row.paper] + row.detail
                for phrase in prompts {
                    #expect(!w(phrase).isEmpty && phrase.url == nil)
                }
                for item in row.resources {
                    let phrase = item.label(w.spanish)
                    let site = try #require(phrase.url)
                    #expect(site.scheme == "https" && site.user == nil && site.password == nil)
                    #expect(site.fragment == nil && !w(phrase).isEmpty)
                    #expect(item.hasSpanishPage == [.state, .listing, .recovery, .writ, .lockout].contains(item))
                }
            }
        }
    }
}
