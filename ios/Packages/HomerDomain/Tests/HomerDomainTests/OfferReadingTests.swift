import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct OfferReadingTests {
    private func read(_ pages: String...) throws -> OfferReading {
        try OfferReading(pdf: DocumentText(text: SpanNormalization.joinPages(pages), pageCount: pages.count))
    }

    @Test func keepsFieldsBoundToLabeledLinesAndNeverAssumesAContract() throws {
        let result = try read("""
        Company: Cascade Example
        Role: broker
        Transporting Carrier: Example Transport LLC
        USDOT #: 38125
        TOTAL ESTIMATED CHARGES: $4,200.21
        Estimate Type: binding not to exceed
        Deposit: USD 0
        ""","""
        Pickup Window: 03/10/2027 – 03/12/2027
        Delivery: 2027-03-14
        Cancel by: 3/1/2027
        Valuation: Full Value Protection
        Cancellation terms: Call by noon
        Payment method: cash only
        """)
        #expect(result.unresolved.isEmpty)
        #expect(result.hints.count == 13)
        let terms = result.terms
        #expect(terms.role == .broker)
        #expect(terms.identifier == "USDOT 38125")
        #expect(terms.carrier == "Example Transport LLC")
        #expect(terms.total?.amountCents == 420021)
        #expect(terms.deposit?.amountCents == 0)
        #expect(terms.quoteType == .bindingNotToExceed)
        #expect(terms.pickup?.latestOn.description == "2027-03-12")
        #expect(terms.delivery?.earliestOn.description == "2027-03-14")
        #expect(terms.cancellationOn?.description == "2027-03-01")
        #expect(terms.valuation == .fullValue)
        #expect(terms.cashOnly)
        #expect(!terms.surveyed && !terms.written && !terms.blankFields)
        #expect(result.hints.first { $0.anchor.field == .pickup }?.anchor.location == "Page 2 · line 1")
        #expect(result.hints.first { $0.anchor.field == .pickup }?.excerpt == "Pickup Window: 03/10/2027 – 03/12/2027")
        #expect(result.anchors(for: terms).count == result.hints.count)
        let revised = try read("Total: $4,100\nPickup: 03/10/2028 to 03/12/2028")
        #expect(!result.anchors(for: revised.terms).contains { $0.field == .total || $0.field == .pickup })
        #expect(revised.terms.changes(from: terms).contains { $0.field == "Pickup" })
    }

    @Test func duplicateConflictAndUncertainTotalNeverChooseLowest() throws {
        let test = try read("Company: Sample Movers\nTotal: $400\nSubtotal: $120", "Total: $1,000.00\nCompany: Sample Movers")
        #expect(test.terms.total == nil)
        #expect(test.terms.vendor == "Sample Movers")
        #expect(test.unresolved == [.total])
        #expect(test.hints.filter { $0.anchor.field == .total }.count == 2)
        #expect(test.hints.filter(\.used).count == 1)
        #expect(try read("Total: $20.30", "Total: 20.30 USD").terms.total?.amountCents == 2030)
        #expect(try read("Total: $100", "Total: pending").terms.total == nil)
        let repeats = Array(repeating: "Total: $400", count: 6).joined(separator: "\n")
        #expect(try read(repeats).terms.total == nil)
        #expect(try read("USDOT: 123\nMC Number: 456").terms.identifier == nil)
    }

    @Test func noGuessingOnDifficultInputs() throws {
        for value in ["$12 per hour", "$250–$600", "20%", "250", "1.2e5", "€15", "CAD 10", "($1.00)", "$1.00 USD, plus tax", "see page 2", ""] {
            let result = try read("Total: \(value)\nDeposit: \(value)")
            #expect(result.terms.total == nil)
            #expect(result.terms.deposit == nil)
        }
        for value in ["2/29/2027", "07/01", "8/13/27", "2027-04-31", "2027-02-04 to 2027-02-02", "ten days", "2027-01-01 13:00"] {
            #expect(try read("Pickup: \(value)").terms.pickup == nil)
        }
        let ignored = try read("Balance due: $700\nTotal after 10%: $700\nMC: pending\nCompany: TBD\nValuation: See PDF")
        #expect(ignored.terms.total == nil)
        #expect(ignored.terms.vendor.isEmpty)
        #expect(ignored.terms.identifier == nil)
        #expect(ignored.terms.valuation == .unknown)
        #expect(throws: MoveInputError.invalid) { try OfferReading(pdf: .init(text: "[[page 2]]\nTotal: $10", pageCount: 1)) }
        #expect(throws: MoveInputError.required) { try OfferReading(pasted: "\n ") }
        #expect(throws: MoveInputError.invalid) { try OfferReading(pasted: String(repeating: "A", count: 200001)) }
    }

    @Test func handlesPastedTextAsUntrustedInput() throws {
        let result = try OfferReading(pasted: "Company: Example Inc.\r\n[[page 3]]\r\nDeposit: $500\r\nCancellation terms: Gate code 4029")
        #expect(result.terms.deposit?.amountCents == 50000)
        #expect(result.terms.terms == nil)
        #expect(result.hints.allSatisfy { !$0.excerpt.contains("4029") && $0.anchor.page == nil })
        #expect(result.unresolved.contains(.terms))
        #expect(try read("Company: Real\u{202E}Fake").terms.vendor.isEmpty)
    }
}
