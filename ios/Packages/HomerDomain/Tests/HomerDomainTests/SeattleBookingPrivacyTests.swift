import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct SeattleBookingPrivacyTests {
    struct Vectors: Decodable {
        struct Row: Decodable { let input: String; let keep: Bool }
        let cases: [Row]
    }

    @Test func followsTheSameFilteringContractAsTheGateway() throws {
        let rows = try VectorFixtures.decode(Vectors.self, fromVector: "reservation-privacy.json").cases
        #expect(rows.count >= 110)
        for row in rows {
            #expect(DocumentPrivacy.bookingLine(row.input) == (row.keep ? row.input : nil), "Unexpected decision for \(row.input)")
        }
    }

    private let original = DocumentText(text: SpanNormalization.joinPages([
        "Vendor: U-Haul\nReservation number: TEST188674\n\nPickup city: Seattle\nPickup address: 905 Pine St\nCoverage: Safemove declined",
        "Customer details\nEmail: test@example.test\nGate code 3321\nTotal: $80.25",
        "Delivery: ４５４１２ Pine St\nRandom\nService: truck",
    ]), pageCount: 3)

    @Test func preservesAnExplicitWindowAndOmitsAPhoneOnAnotherRow() throws {
        let rows = "Service window: 2028-02-28 - 2028-02-29\nCompany: Sample 206‑555‑0140\nReturn window: 2028-03-01 to 2028-03-05"
        let text = DocumentText(text: SpanNormalization.joinPages([rows]), pageCount: 1)
        let local = try ReservationReading(pdf: text)
        #expect(local.terms.vendor.isEmpty)
        #expect(local.terms.startWindow?.latestOn == CalendarDate(year: 2028, month: 2, day: 29))
        #expect(local.terms.endWindow?.earliestOn == CalendarDate(year: 2028, month: 3, day: 1))
        let sent = try ReservationDocument(text)
        #expect(sent.lines.map(\.id.line) == [1, 3])
        #expect(!sent.documentText.text.contains("0140"))
    }

    @Test func retainsLocalPageAndLineMappingWhenTheUserExcludesAWholePage() throws {
        let proposal = try ReservationDocument(original)
        #expect(proposal.lines.map(\.id.line) == [1, 4, 6, 4, 3])
        #expect(proposal.lines.map(\.id.page) == [1, 1, 1, 2, 3])
        let chosen = try proposal.selecting([proposal.lines[2].id, proposal.lines[4].id])
        #expect(chosen.documentText.pageCount == 3)
        #expect(chosen.documentText.text == SpanNormalization.joinPages(["Coverage: Safemove declined", "", "Service: truck"]))
        #expect(chosen.lines.map(\.id.line) == [6, 3])
        #expect(throws: ReservationDocumentError.noLines) { try proposal.selecting([]) }
        #expect(throws: ReservationDocumentError.stale) { try chosen.selecting([proposal.lines[1].id]) }
        #expect(try ReservationDocument(proposal.documentText).documentText == proposal.documentText)
    }

    @Test func rejectsMissingPageUntrustedControlsAndOverlongInput() {
        func pdf(_ text: String) -> DocumentText { .init(text: SpanNormalization.joinPages([text]), pageCount: 1) }
        #expect(throws: ReservationDocumentError.unreadable) { try ReservationDocument(.init(text: "Vendor: missing", pageCount: 1)) }
        #expect(throws: ReservationDocumentError.noLines) { try ReservationDocument(pdf("Gate\n2468\nVendor: \u{202E}Secret\nPickup: 110 Pine St")) }
        #expect(throws: ReservationDocumentError.noLines) { try ReservationDocument(pdf("Service: " + String(repeating: "X", count: 320))) }
        #expect(throws: ReservationDocumentError.tooLong) { try ReservationDocument(pdf(String(repeating: "Total: $20\n", count: 401))) }
        let line = "Vendor: " + String(repeating: "x", count: 180) + "\n"
        #expect(throws: ReservationDocumentError.tooLong) { try ReservationDocument(pdf(String(repeating: line, count: 300))) }
    }

    @Test func recognizingAQuoteDoesNotRequireSendingAddressLines() {
        let redacted = ClassERedaction.redact(original)
        for value in [redacted.text, redacted.minimizedForClassification().text] {
            #expect(!value.contains("Pine"))
            #expect(!value.contains("3321"))
            #expect(value.contains("Pickup city: Seattle"))
            #expect(value.contains("Total: $80.25"))
        }
        #expect(!ClassERedaction.redact(.init(text: "Lockbox code: ９７２２", pageCount: 1)).text.contains("９７２２"))
        #expect(original.text.contains("905 Pine St"))
    }
}
