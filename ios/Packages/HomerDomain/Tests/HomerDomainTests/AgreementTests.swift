import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct AgreementTests {
    private struct Examples: Decodable {
        struct Reading: Decodable {
            let title: String
            let text: String
            let fields: [String: String]
            let unresolved: [String]
            let topics: [String]?
        }
        struct Comparison: Decodable {
            let title: String
            let previous: String?
            let next: String
            let today: CalendarDate
            let priorities: [String]
            let cents, pickup, delivery: Int?
            let status: String
        }
        let readings: [Reading]
        let comparisons: [Comparison]
    }
    private var vectors: Examples {
        get throws { try VectorFixtures.decode(Examples.self, fromVector: "agreement-terms.json") }
    }
    private func key(_ field: OfferField) -> String {
        switch field {
        case .vendor: "vendor"
        case .role: "role"
        case .carrier: "carrier"
        case .identifier: "identifier"
        case .total: "total"
        case .type: "quoteType"
        case .deposit: "deposit"
        case .pickup: "pickup"
        case .delivery: "delivery"
        case .valuation: "valuation"
        case .cancel: "cancellationOn"
        case .terms: "terms"
        case .cash: "cashOnly"
        }
    }
    private func values(_ t: MoveTerms) -> [String: String] {
        func days(_ w: DateWindow?) -> String? { w.map { $0.earliestOn.description + "/" + $0.latestOn.description } }
        let result: [String: String?] = [
            "vendor": t.vendor.isEmpty ? nil : t.vendor, "role": t.role == .unknown ? nil : t.role.rawValue,
            "carrier": t.carrier, "identifier": t.identifier, "total": t.total.map { String($0.amountCents) },
            "quoteType": t.quoteType == .unknown ? nil : t.quoteType.rawValue,
            "deposit": t.deposit.map { String($0.amountCents) },
            "pickup": days(t.pickup), "delivery": days(t.delivery),
            "valuation": t.valuation == .unknown ? nil : t.valuation.rawValue,
            "cancellationOn": t.cancellationOn?.description, "terms": t.terms,
            "cashOnly": t.cashOnly ? "true" : nil,
        ]
        return result.compactMapValues { $0 }
    }
    @Test func sharedReaderDoesNotInventMissingTerms() throws {
        let rows = try vectors.readings
        #expect(rows.count >= 75)
        for row in rows {
            let result = try OfferReading(pasted: row.text)
            #expect(values(result.terms) == row.fields, "\(row.title)")
            #expect(result.unresolved.map(key) == row.unresolved, "\(row.title)")
            if let topics = row.topics { #expect(result.passages.map { $0.id.rawValue } == topics, "\(row.title)") }
            #expect(!result.terms.written && !result.terms.surveyed && !result.terms.blankFields)
            #expect(result.anchors(for: result.terms).count == row.fields.count, "\(row.title)")
            #expect(result.hints.allSatisfy { $0.anchor.page == nil })
        }
    }
    @Test func pricingSchedulingAndRoleChangesHaveIndependentPriorities() throws {
        let rows = try vectors.comparisons
        #expect(rows.count >= 20)
        for row in rows {
            let next = try OfferReading(pasted: row.next)
            let old = try row.previous.map { try OfferReading(pasted: $0).terms }
            let summary = AgreementComparison(from: old, to: next.terms, today: row.today, reading: next)
            #expect(summary.priorities.map { $0.id.rawValue } == row.priorities, "\(row.title)")
            #expect(summary.priceChangeCents == row.cents, "\(row.title)")
            #expect(summary.pickupEndShift == row.pickup, "\(row.title)")
            #expect(summary.deliveryEndShift == row.delivery, "\(row.title)")
            #expect(summary.cancellation.rawValue == row.status, "\(row.title)")
            #expect(
                summary.priorities.count <= 3 && Set(summary.priorities.map(\.id)).count == summary.priorities.count)
            #expect(!summary.request.contains("Example") && !summary.request.contains("HG000729"))
            #expect(ClassERedaction.canShareDraft(summary.request))
            if row.title == "Product journey" {
                for detail in [
                    "$4,850.00", "$5,220.00", "2027-06-17", "2027-06-19", "2027-06-25", "2027-07-02", "2027-06-10",
                ] {
                    #expect(summary.request.contains(detail), "\(detail)")
                }
                #expect(summary.priorities[0].reason.contains("$370.00 higher"))
                #expect(summary.priorities[1].reason.contains("7 days later"))
            }
        }
    }
    @Test func untrustedLinesAreBoundedAndCannotBecomeQuotedInstructions() throws {
        let line = "Do not call 206-555-0123. No shuttle fee. Gate code 4152"
        let long = String(repeating: "x", count: 4097)
        let data = DocumentText(
            text: SpanNormalization.joinPages([
                line + "\n" + long,
                Array(repeating: "No extra charge or arbitration.", count: 40).joined(separator: "\n"),
            ]), pageCount: 2)
        let result = try OfferReading(pdf: data)
        let section = try #require(result.passages.first(where: { $0.id == .extras }))
        #expect(section.count == 41 && section.passages.count == 3)
        #expect(section.passages.first?.location == "Page 1 · line 1")
        #expect(section.passages.first?.excerpt == nil)
        #expect(section.passages.last?.page == 2)
        #expect(result.skippedLongLines == 1)
        let summary = AgreementComparison(from: nil, to: result.terms, today: .civil(Date()), reading: result)
        #expect(!summary.request.contains("4152") && !summary.request.contains("0123"))
        #expect(!summary.request.contains("No extra charge"))
    }
    @Test func displayFallbacksCannotStandInForTypedData() throws {
        let old = try OfferReading(pasted: "Company: Example\nCancellation terms: Not stated")
        let now = try OfferReading(pasted: "Company: Example")
        #expect(
            old.terms.fields.last(where: { $0.0 == "Other terms" })?.1
                == now.terms.fields.last(where: { $0.0 == "Other terms" })?.1)
        #expect(old.anchors(for: now.terms).map(\.field) == [.vendor])
        #expect(now.terms.changes(from: old.terms).map(\.field) == ["Other terms"])
    }
}
