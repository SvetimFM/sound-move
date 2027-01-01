import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct AgencyCallTests {
    private struct Example: Decodable {
        struct Expected: Decodable {
            let notes, papers, figures: [String]
            let route, parties: String
        }
        let title, route, kind, basis, status: String
        let mover, broker: Bool
        let updates: [String]
        let cents: [Int?]
        let expected: Expected
        func start() throws -> AgencyCall {
            let routes: [String: MoveRoute] = [
                "washington": .washington, "interstate": .interstate, "otherState": .otherState, "unknown": .unknown,
            ]
            let trip = try #require(routes[route])
            #expect(cents.count == 3)
            func amount(_ index: Int) -> Money? {
                cents[index].map { Money(amountCents: $0, currency: "USD") }
            }
            let account = ReleaseReport(
                kind: .init(rawValue: kind), company: "Private Company", basis: .init(rawValue: basis),
                demanded: amount(0), offered: amount(1), paid: amount(2), note: "Private shipment detail")
            try account.checkRelease()
            return .init(
                report: account, updates: Set(updates.map { ReleaseContactKind(rawValue: $0) }),
                status: .init(rawValue: status), broker: broker, wholeTrip: trip, mover: mover)
        }
    }
    @Test func theCallerChoosesThePapersAndFigures() throws {
        let rows = try VectorFixtures.decode([Example].self, fromVector: "agency-call.json")
        #expect(rows.count >= 28)
        for row in rows {
            var call = try row.start()
            let need = row.expected
            #expect(call.route.rawValue == need.route, "\(row.title)")
            #expect(call.parties.rawValue == need.parties, "\(row.title)")
            #expect(call.notes.map(\.rawValue) == need.notes, "\(row.title)")
            #expect(call.papers.map(\.rawValue) == need.papers, "\(row.title)")
            #expect(call.refusalQuestions == need.papers.contains("afterPayment"))
            let expectedNumber: String? =
                need.route == "utcRoute" ? "1-888-333-9882" : need.route == "federalRoute" ? "1-888-368-7238" : nil
            #expect(call.line?.number == expectedNumber)
            #expect(call.links.contains(.federalRefusal) == call.refusalQuestions)
            #expect(call.links.contains(.federalHelp) == (need.route == "federalRoute"))
            #expect(call.links.contains(.waHelp) == (need.route == "utcRoute"))
            #expect((call.agencyQuestion == .route) == (need.route == "confirmRoute"))
            #expect(call.checked.isEmpty && call.figures.isEmpty && !call.disclosed)
            #expect(call.hasAmounts == !need.figures.isEmpty)
            call.mark(.title, true)
            #expect(call.checked.isEmpty)
            call.showAmounts(true)
            let actual = call.figures.map { "\($0.label.rawValue):\($0.cents)" }
            #expect(actual == need.figures, "\(row.title)")
            #expect(call.disclosed == call.hasAmounts)
            for key in call.papers {
                call.mark(key, true)
                call.mark(key, true)
            }
            #expect(call.checked.count == call.papers.count)
            let first = try #require(call.papers.first)
            call.mark(first, false)
            #expect(call.checked.count == call.papers.count - 1 && !call.checked.contains(first))
            call.clearPapers()
            #expect(call.checked.isEmpty && call.disclosed == call.hasAmounts)
            call.mark(first, true)
            call.showAmounts(false)
            #expect(call.checked == [first] && call.figures.isEmpty)
            call.showAmounts(true)
            call.conceal()
            #expect(call.figures.isEmpty && call.checked.isEmpty && !call.disclosed)
            #expect(!String(reflecting: call).contains("Private"))
        }
    }
    @Test func phrasesAndCautionsWorkInBothLanguages() {
        let english = CallWords()
        let spanish = CallWords(spanish: true)
        for key in CallWords.Phrase.allCases {
            #expect(!english(key).isEmpty && !spanish(key).isEmpty)
            #expect(english(key) != spanish(key))
            if key == .federalQuestions {
                #expect(key.url?.absoluteString == "https://www.fmcsa.dot.gov/complaint-center/FAQs")
            } else {
                #expect(key.url == nil)
            }
        }
        let guide = TruckGuide()
        let guia = TruckGuide(spanish: true)
        #expect(!guide[.call].contains("asking for") && !guia[.call].contains("exige"))
        #expect(guide[.billNumber].contains("Other complaint") && guia[.billNumber].contains("Otras quejas"))
        #expect(guide[.incidentDay].contains("approximate") && guia[.incidentDay].contains("aproximada"))
        #expect(guide[.waFacts].contains("directly") && guia[.waFacts].contains("directamente"))
        #expect(guide[.nextContact].contains("reference") && guia[.nextContact].contains("referencia"))
    }
    @Test func noFallbackToUntrustedWordsOrWrongCurrencies() {
        let raw = ReleaseReport(
            kind: .unrecognized("secret"), company: nil, basis: .unrecognized("private"),
            demanded: Money(amountCents: 200, currency: "CAD"),
            offered: Money(amountCents: -1, currency: "USD"),
            paid: Money(amountCents: 1_000_000_000, currency: "USD"), note: nil)
        var call = AgencyCall(report: raw, updates: [], status: .open, broker: false, wholeTrip: .unknown, mover: false)
        call.showAmounts(true)
        #expect(call.notes == [.noDetail] && !call.disclosed && call.figures.isEmpty)
        #expect(!String(reflecting: call).contains("secret"))
    }
}
