import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct ReceiptSummaryTests {
    private struct Rows: Decodable {
        struct TestCase: Decodable {
            let title: String
            let before: [String: String?]
            let after: [String: String?]
            let reason: String?
        }
        let base: [String: String?]
        let cases: [TestCase]
    }
    private func terms(_ row: [String: String?]) throws -> MoveTerms {
        func field(_ key: String) -> String? { row[key] ?? nil }
        let role = VendorRole(rawValue: try #require(field("role")))
        return .init(
            vendor: try #require(field("vendor")), role: role, carrier: field("carrier"),
            identifier: field("identifier"), quoteType: .binding,
            total: nil, deposit: nil, pickup: nil, delivery: nil, valuation: .fullValue, cancellationOn: nil,
            terms: nil, written: true, surveyed: true, cashOnly: false, blankFields: false)
    }

    @Test func onePolicyForCarryingAPaymentAcrossWrittenVersions() throws {
        let rows = try VectorFixtures.decode(Rows.self, fromVector: "receipt-links.json")
        #expect(rows.cases.count >= 58)
        for row in rows.cases {
            let before = rows.base.merging(row.before) { _, latest in latest }
            let after = before.merging(row.after) { _, latest in latest }
            let a = try terms(before)
            let b = try terms(after)
            let reason: BillingTrail.Difference? =
                switch row.reason {
                case "missing": .missing
                case "role": .role
                case "number": .number
                case "carrier": .carrier
                case "name": .name
                case nil: nil
                default: throw MoveInputError.invalid
                }
            #expect(BillingTrail.compare(a, b) == reason, "\(row.title)")
            #expect(BillingTrail.compare(b, a) == reason, "\(row.title) in reverse")
        }
    }
}
