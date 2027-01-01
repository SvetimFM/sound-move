import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct ListedFieldsTests {
    private struct Records: Decodable {
        struct Example: Decodable {
            struct Values: Decodable {
                let name: String
                let phone: String?
                let number: String
                let kind: String
                let accountInactive: Bool
            }
            let title: String
            let route: String
            let edits: [[String]]
            let expected: Values?
        }
        let raw: [String: String]
        let cases: [Example]
        func source(_ row: Example) throws -> String {
            let original = try #require(raw[row.route])
            return row.edits.reduce(original) { $0.replacingOccurrences(of: $1[0], with: $1[1]) }
        }
    }

    private struct Scenario: Decodable {
        let label: String
        let record: String
        let route, party, role, business, printed, source: String?
        let name, number, offeredPhone, listedPhone, paper, permitLine: String?
        let duplicate, long, includePhone: Bool?
        let count: Int?
        let stop, note: String?
    }

    @Test func partialPhonePromptNamesTheFieldThatNeedsAttention() {
        let cases: [(String, String, String)] = [
            ("", "", ""),
            ("  ", " ", ""),
            ("2065550138", "206-555-0138", ""),
            ("206 555 0138", "+1 (206) 555-0195", ""),
            ("", "2065550138", "Enter the phone on the offer"),
            ("  ", "2065550138", "Enter the phone on the offer"),
            ("(206) 555-0138", "", "Enter the independent number"),
            ("20655501", "", "Check the phone on the offer"),
            ("20655501", "206-555-0138", "Check the phone on the offer"),
            ("", "206-555-0138 x14", "Check the independent number"),
            ("2065550138", "206-555-0138 x14", "Check the independent number"),
            ("2065550138\n", "2065550138", "Check the phone on the offer"),
            ("\t", "2065550138", "Check the phone on the offer"),
            ("2065550138", "\u{200b}", "Check the independent number"),
        ]
        for (offered, office, expected) in cases {
            let guidance = CompanyInquiry.phonePrompt(offered, office)
            if expected.isEmpty {
                #expect(guidance == nil)
            } else {
                #expect(guidance?.hasPrefix(expected) == true)
                #expect(CompanyInquiry.comparePhone(offered, office) == .unknown)
            }
        }
    }

    @Test func readOnlyBusinessFieldsFromTheSameEightyOneSelections() throws {
        let records = try VectorFixtures.decode(Records.self, fromVector: "mover-listing.json")
        #expect(records.cases.count == 81)
        for sample in records.cases {
            let route: MoveRoute = sample.route == "wa" ? .washington : .interstate
            let candidate = ListedFields(route, text: try records.source(sample))
            guard let expected = sample.expected else {
                #expect(candidate.record == nil && candidate.number == nil, "\(sample.title)")
                continue
            }
            let row = try #require(candidate.record, "\(sample.title)")
            #expect(row.name == expected.name)
            #expect(row.phone == expected.phone)
            #expect(candidate.number == (route == .interstate ? "USDOT " : "") + expected.number)
            #expect(row.kind.rawValue == expected.kind && row.accountInactive == expected.accountInactive)
        }
    }

    @Test func applyToBlankFieldsOnlyAfterReviewingBothSides() throws {
        let records = try VectorFixtures.decode(Records.self, fromVector: "mover-listing.json")
        let tasks = try VectorFixtures.decode([Scenario].self, fromVector: "listed-fields.json")
        #expect(tasks.count >= 57)
        for test in tasks {
            let sample = try #require(records.cases.first { $0.title == test.record })
            var copy = try records.source(sample)
            if let input = test.source { copy = input }
            if test.duplicate == true { copy = copy + "\n" + copy }
            if test.long == true { copy += String(repeating: " ", count: 16_385) }
            let route: MoveRoute =
                switch test.route ?? sample.route {
                case "interstate", "us": .interstate
                case "washington", "wa": .washington
                case "otherState": .otherState
                default: .unknown
                }
            let carrier = test.party == "carrier"
            let business = test.business ?? "Río Example Moving LLC"
            let fallback = carrier ? "MC 074110" : route == .washington ? "HG000719" : "USDOT 0007341"
            let terms = MoveTerms(
                vendor: carrier ? "Fictional Cedar" : business,
                role: .init(rawValue: test.role ?? (carrier ? "broker" : "carrier")),
                carrier: carrier ? business : nil, identifier: test.printed ?? fallback, quoteType: .binding,
                total: nil, deposit: nil, pickup: nil, delivery: nil, valuation: .fullValue, cancellationOn: nil,
                terms: nil,
                written: true, surveyed: true, cashOnly: false, blankFields: false)
            let selection = ListedFields(route, text: copy)
            let answer = selection.assess(
                terms, subject: carrier ? .carrier : .company,
                name: test.name ?? "", registration: test.number ?? "",
                officialPhone: test.listedPhone ?? "", offeredPhone: test.offeredPhone ?? "2065550138",
                carrierPaper: test.paper ?? "", permitRow: test.permitLine ?? "",
                includePhone: test.includePhone ?? true)
            #expect(answer.stop?.rawValue == test.stop, "\(test.label)")
            #expect(answer.count == test.count ?? 0, "\(test.label)")
            if let note = test.note { #expect(answer.notes.contains(where: { $0.rawValue == note }), "\(test.label)") }
            if answer.name != nil { #expect(test.name == nil && answer.name == selection.record?.name) }
            if answer.number != nil { #expect(test.number == nil && answer.number == selection.number) }
            if answer.phone != nil { #expect(test.listedPhone == nil && answer.phone == selection.record?.phone) }
        }
    }

    @Test func accessCodeContactsAndNonBusinessNamesStayOutOfARecordedCheck() throws {
        let records = try VectorFixtures.decode(Records.self, fromVector: "mover-listing.json")
        let original = try #require(records.raw["wa"])
        for bad in [
            "Gate code 2468 LLC", "Door code 8472", "Call 2065550118 LLC", "hello@example.invalid",
            "https://example.invalid", "123 Example Road", "Untrusted\u{202e} LLC", "Test\\nChanged",
        ] {
            let input = original.replacingOccurrences(of: "Río Example Moving LLC", with: bad)
            let selection = ListedFields(.washington, text: input)
            #expect(selection.number == nil && selection.record == nil, "\(bad.debugDescription)")
        }
    }
}
