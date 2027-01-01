import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct PermitReviewTests {
    typealias Draft = QuickMoverCheck
    typealias Key = MoverWords.Phrase

    struct Examples: Decodable {
        struct Block: Decodable {
            let title: String
            let end: String
            let edits: [[String]]
            let expected: [String]?
            let accountInactive: Bool
        }
        struct Paper: Decodable {
            let title: String
            let input: String
            let note: String
            let indices: [Int]
        }
        let source: String
        let cases: [Block]
        let checks: [Paper]
        func raw(_ block: Block) -> String {
            block.edits.reduce(source + block.end) { $0.replacingOccurrences(of: $1[0], with: $1[1]) }
        }
        func sample(_ title: String) throws -> String {
            raw(try #require(cases.first { $0.title == title }))
        }
    }
    private func examples() throws -> Examples {
        try VectorFixtures.decode(Examples.self, fromVector: "utc-permits.json")
    }

    @Test func acceptOnlyCompleteRowsAndNeverMakeACandidate() throws {
        let examples = try examples()
        #expect(examples.cases.count == 49)
        for sample in examples.cases {
            let source = examples.raw(sample)
            let selection = ListedFields(.washington, text: source)
            #expect(selection.number == nil && selection.record == nil, "\(sample.title)")
            #expect(Draft.readListing(route: .wa, text: source) == nil)
            let review = Draft.selection(route: .wa, text: source)?.multiple
            #expect(review == selection.multiple)
            let rows = review?.rows.map { $0.permit + "/" + $0.status.rawValue }
            #expect(rows == sample.expected, "\(sample.title)")
            if let review {
                #expect(review.accountInactive == sample.accountInactive)
                #expect(review.hasTemporary == review.rows.contains(where: { $0.permit.hasPrefix("THG") }))
                for row in review.rows { #expect(row.temporary == row.permit.hasPrefix("THG")) }
                for key in [
                    "Marker", "555", "Río", "Brisa", "Main Contact", "Sample WA", "900123456", "41234", "9807643",
                    "example.invalid", "CC003456",
                ] {
                    #expect(!String(reflecting: review).contains(key))
                }
                for suffix in ["\n" + source, "\u{2060}", "\u{2028}", String(repeating: "x", count: 16_385)] {
                    #expect(Draft.selection(route: .wa, text: source + suffix) == nil)
                }
                for version in [
                    source.replacingOccurrences(of: "|", with: "\t"),
                    source.replacingOccurrences(of: "\n", with: "\r\n"),
                ] {
                    #expect(Draft.selection(route: .wa, text: version)?.multiple == review)
                }
            }
            for route in [MoveRoute.unknown, .otherState, .interstate] {
                #expect(ListedFields(route, text: source).multiple == nil)
            }
        }
    }

    @Test func numbersAreComparedAsWrittenAndRemainSeparateFromStatus() throws {
        let examples = try examples()
        #expect(examples.checks.count == 33)
        for test in examples.checks {
            let raw = try examples.sample(test.title)
            let rows = try #require(Draft.selection(route: .wa, text: raw)?.multiple)
            let result = rows.compare(with: test.input)
            #expect(result.indices == test.indices, "\(test.title)")
            #expect(result.note.rawValue == test.note, "\(test.title)")
            for spanish in [false, true] {
                let words = MoverWords(spanish: spanish)
                for key in [
                    result.note, .several, .severalIntro, .severalHeading, .writtenMark, .severalAsk, .severalPending,
                ] {
                    #expect(!words[key].isEmpty)
                }
            }
        }
    }

    @Test func detailsAndDenialSurviveAndNoActionCanAdoptTheRows() throws {
        let raw = try examples().sample("prefix")
        var draft = Draft()
        draft.answer(.route, .wa)
        draft.answer(.role, .carrier)
        draft.enter(.row, "207|Household Goods Carriers|Active||HG008888|Permanent")
        draft.enter(.offerNumber, "CC000719")
        draft.enter(.registryName, "Manual")
        draft.confirmSource(true)
        draft.answer(.response, .denied)
        draft.pasteListing(raw)
        draft.useListing(true)
        #expect(draft.pasted && !draft.usingListing && draft.listing == nil)
        #expect(!draft.source && draft.report.alerts.contains(.prior))
        #expect(draft.report.alerts.map(draft.displayAlert).contains(.severalPending))
        for key in MoverWords.Detail.allCases { #expect(draft.fromListing(key) == nil) }
        #expect(draft.multiple?.compare(with: draft[.offerNumber]).note == .severalRestricted)
        draft.enter(.offerNumber, "HG000719")
        draft.enter(.registryNumber, "HG000719")
        draft.confirmSource(true)
        draft.answer(.authority, .carrierActive)
        draft.answer(.response, .confirmed)
        #expect(draft.multiple?.compare(with: draft[.offerNumber]).note == .severalFound)
        #expect(draft.report.alerts.map(draft.displayAlert).contains(.severalPending))
        #expect(draft[.registryName] == "Manual" && draft.row?.permit == "HG008888")
        for step in 0..<5 {
            var current = draft
            switch step {
            case 0: current.pasteListing("not a record")
            case 1: current.answer(.role, .broker)
            case 2: current.answer(.route, .us)
            case 3: current.removeListing()
            default:
                current.pasteListing(
                    raw.components(separatedBy: "\n").filter { !$0.contains("CC000719") }.joined(separator: "\n"))
            }
            #expect(current.multiple == nil)
            #expect(!current.source && current.report.alerts.contains(.prior))
            #expect(current.displayAlert(.noListing) == .noListing)
            #expect(!String(reflecting: current).contains("CC000719"))
        }
    }
}
