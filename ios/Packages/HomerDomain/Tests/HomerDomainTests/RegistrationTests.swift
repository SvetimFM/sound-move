import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct RegistrationTests {
    private struct Vectors: Decodable {
        struct Example: Decodable {
            let title: String
            let edit: [String: String?]
            let accepted: Bool
            let compared: Bool?
        }
        let base: [String: String?]
        let cases: [Example]
        let phones: [String: [String]]
    }

    @Test func independentOfferAndCarrierRecords() throws {
        let vectors = try VectorFixtures.decode(Vectors.self, fromVector: "registration.json")
        #expect(vectors.cases.count >= 100)
        for example in vectors.cases {
            let data = vectors.base.merging(example.edit) { _, b in b }
            func field(_ k: String) -> String? { data[k] ?? nil }
            let role = VendorRole(rawValue: try #require(field("role")))
            let subject = MoverCheckRecordedSubject(rawValue: try #require(field("subject")))
            let route: MoveRoute =
                switch field("route") {
                case "interstate": .interstate
                case "washington": .washington
                case "state": .otherState
                default: .unknown
                }
            let terms = MoveTerms(
                vendor: try #require(field("vendor")), role: role, carrier: field("carrier"),
                identifier: field("identifier"),
                quoteType: .binding, total: nil, deposit: nil, pickup: nil, delivery: nil, valuation: .fullValue,
                cancellationOn: nil, terms: nil,
                written: true, surveyed: true, cashOnly: false, blankFields: false)
            let c = RegistrationComparison(
                terms, subject: subject, route: route, name: field("registeredName"), number: field("registration"),
                carrierPaper: field("paper"))
            #expect((c.issue == nil) == example.accepted, "\(example.title)")
            #expect(c.carrierNumberMatched == example.compared, "\(example.title)")
        }
        for (kind, phones) in vectors.phones {
            for phone in phones {
                #expect(
                    CompanyInquiry.comparePhone(phone, "2065550123").rawValue == kind,
                    "Phone case \(phone.debugDescription)")
            }
        }
    }

    @Test func copiedPermitNeedsTheRightColumnsAndTerm() {
        let line = "207 | Household Goods Carriers | Active | 000765 | HG12345 | Permanent"
        #expect(WashingtonPermitRow(line)?.permit == "HG12345")
        for invalid in [
            line.replacingOccurrences(of: "HG12345", with: "HG00000"),
            line.replacingOccurrences(of: "HG12345", with: "THG12345"),
            line.replacingOccurrences(of: "000765 | HG12345", with: "HG12345 | "),
            line.replacingOccurrences(of: "Permanent", with: "Temporary"), line + "\n" + line, line + "|",
        ] {
            #expect(WashingtonPermitRow(invalid) == nil)
        }
    }
}
