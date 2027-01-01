import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct VisibleAgreementTests {
    @Test func aMissingImageLeavesDatesAndPricesOpenAndPreservesTheCompany() async throws {
        let text = "Company: Seattle Example\nTotal: $4,850\nDeposit: $0\nPickup: 06/17/2027"
        let pdf = TextPDFRenderer.render(title: "Moving", bodyText: text)
        let digest = DocumentBlobStore.sha256Hex(pdf)
        await #expect(throws: MoveInputError.reference) {
            try await LocalAgreementReview.read(pdf, expectedSHA256: String(repeating: "b", count: 64)) { _, _, _ in
                Issue.record("Mismatched original scheduled a scan.")
                return ""
            }
        }
        let reading = try await LocalAgreementReview.read(pdf, expectedSHA256: digest) { page, image, _ in
            #expect(page == 1 && image.width > 0)
            throw DocumentTextExtractor.ExtractionError.unreadablePDF
        }
        #expect(reading.terms.vendor == "Seattle Example")
        #expect(reading.terms.pickup == nil && reading.dateIssues.map(\.field) == [.pickup])
        #expect(reading.dateIssues.first?.check == .incomplete)
        #expect(reading.terms.total == nil && reading.terms.deposit == nil)
        #expect(reading.priceIssues.map(\.reason) == [.missingPage, .missingPage])
        let ok = try await LocalAgreementReview.read(pdf, expectedSHA256: digest) { _, _, _ in text }
        #expect(ok.terms.total?.amountCents == 485000 && ok.terms.deposit?.amountCents == 0)
        #expect(ok.anchors(for: ok.terms).count == 4)
        #expect(ok.terms.pickup?.earliestOn.description == "2027-06-17")
        #expect(reading.anchors(for: ok.terms).map(\.field) == [.vendor])
        let cancelled = Task {
            try await LocalAgreementReview.read(pdf, expectedSHA256: digest) { _, _, _ in throw CancellationError() }
        }
        await #expect(throws: CancellationError.self) { _ = try await cancelled.value }
    }
    @Test func aLocalObjectionSurvivesANarrowerModelSelection() async throws {
        let body = "Company: Example Crew\nTotal: $392\n3 movers for 4 hours"
        let data = TextPDFRenderer.render(title: "Confirmation", bodyText: body + "\nNew price $695 after inspection")
        let digest = DocumentBlobStore.sha256Hex(data)
        let review = try await BookingReview.prepare(data, expectedSHA256: digest) { _, _, _ in body }
        #expect(review.local.terms.total == nil)
        let rows = try #require(review.available?.lines)
        let selected = try review.selecting(
            Set(rows.filter { $0.text.contains("movers for") || $0.text.hasPrefix("Total:") }.map(\.id)))
        #expect(!selected.documentText.text.contains("695"))
        let reading = try await review.checked(selected.demoResponse(), sent: selected, runID: UUID())
        #expect(reading.terms.total == nil && reading.terms.workers == 3 && reading.terms.hours == 4)
        #expect(reading.anchors(for: reading.terms).allSatisfy { $0.field != .total })
        #expect(reading.priceIssues.first?.page == 1)
    }

    #if DEBUG
    @Test func theSecondDrawnPageCanWithdrawAFirstPagePriceInBothLocalReaders() async throws {
        let heading = "Conditions for your move"
        let pdf = try TwoPageQuote.pdf(heading: heading)
        let digest = DocumentBlobStore.sha256Hex(pdf)
        let first = TwoPageQuote.pages[0]
        let marker = "Transient private note on a scan"
        let text = try await LocalAgreementReview.source(pdf)
        #expect(text.pageCount == 2 && !text.text.contains("5,850"))
        #expect(try OfferReading(pdf: text).terms.total?.amountCents == 485000)
        let reader: QuoteDocumentReview.Recognizer = { page, image, timeout in
            #expect(image.width > 0 && image.height > 0 && timeout > .zero)
            return page == 1 ? first : "\(heading)\n\(TwoPageQuote.changed)\n\(marker)"
        }
        let offer = try await LocalAgreementReview.read(pdf, expectedSHA256: digest, recognize: reader)
        #expect(offer.terms.total == nil)
        #expect(offer.priceIssues.map(\.page) == [2])
        #expect(offer.priceIssues.map(\.line) == [nil])
        #expect(offer.priceIssues.map(\.reason) == [.visible])
        #expect(offer.hints.allSatisfy { !$0.excerpt.contains(marker) })
        #expect(offer.priceIssues.allSatisfy { !$0.explanation.contains(marker) })
        let rental = try await BookingReview.prepare(pdf, expectedSHA256: digest, recognize: reader)
        #expect(rental.local.terms.total == nil)
        let available = try #require(rental.available)
        let sent = try rental.selecting(Set(available.lines.map(\.id)))
        #expect(!sent.documentText.text.contains(marker) && !sent.documentText.text.contains("5,850"))
        let evaluated = try await rental.checked(sent.demoResponse(), sent: sent, runID: UUID())
        #expect(evaluated.terms.total == nil && evaluated.priceIssues.first?.page == 2)
        let matching = try await LocalAgreementReview.read(pdf, expectedSHA256: digest) { page, _, _ in
            page == 1 ? first : heading
        }
        #expect(matching.terms.total?.amountCents == 485000)
    }
    #endif
}
