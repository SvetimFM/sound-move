#if DEBUG
import Foundation
import HomerContracts
import HomerData
import HomerDomain
import Testing
@testable import HomerGateway

@Test func rehearsalChecksTheWeightTotalAndCreditWithoutAnAutomaticFix() async throws {
    let pages = FakeGatewayClient.figurePages
    let text = SpanNormalization.joinPages(pages)
    let input = ClassERedaction.redact(DocumentText(text: text, pageCount: pages.count))
    let response = try await FakeGatewayClient(delay: .zero).extractQuote(input)
    let quote = response.output
    #expect(quote.total?.span == quote.estimatedWeightLb?.span)
    #expect(quote.estimatedVolumeCuFt?.span == quote.estimatedWeightLb?.span)
    #expect(quote.lineItems.map(\.amount.amountCents) == [500000, 30000, 15000])
    for rendered in [[:], [1: pages[0]] as [Int: String]] {
        let decision = CommitPolicy.decideQuoteExtraction(
            documentId: UUID(), extraction: quote, sourceText: text, ocrPageText: rendered)
        let visible = decision.event.extraction
        #expect(visible.total == nil && visible.estimatedVolumeCuFt == nil)
        #expect(decision.reviewItems.contains { $0.factPath == "total" })
        #expect(
            decision.reviewItems.contains {
                $0.displayValue == "Credit: packing: $300.00" && $0.factPath.hasPrefix("lineItems[")
            })
        if rendered.isEmpty {
            #expect(visible.lineItems.isEmpty && visible.deposit == nil && visible.estimatedWeightLb == nil)
        } else {
            #expect(visible.estimatedWeightLb?.value == 4850)
            #expect(visible.deposit?.value.amountCents == 0)
            #expect(visible.lineItems.map(\.amount.amountCents) == [500000, 15000])
        }
    }
}
@Test func aRevisionOutsideTheSelectableTextCannotBeClearedByTheGatewayReport() async throws {
    let source = try await DocumentTextExtractor.extractDocumentText(fromPDFData: TwoPageQuote.pdf())
    let input = ClassERedaction.redact(source)
    #expect(input.text.contains(TwoPageQuote.total) && !input.text.contains("5,850"))
    let response = try await FakeGatewayClient(delay: .zero).extractQuote(input)
    #expect(response.output == TwoPageQuote.proposal)
    #expect(response.verification.spans.first { $0.factPath == "total" }?.verified == true)
    for next in [nil, TwoPageQuote.note, TwoPageQuote.note + "\n" + TwoPageQuote.changed] {
        var ocr = [1: TwoPageQuote.pages[0]]
        ocr[2] = next
        let decision = CommitPolicy.decideQuoteExtraction(
            documentId: UUID(), extraction: response.output, sourceText: source.text, ocrPageText: ocr)
        #expect((decision.event.extraction.total != nil) == (next == TwoPageQuote.note))
        #expect(decision.event.extraction.vendor.name?.value == TwoPageQuote.company)
    }
}
@Test func aFilteredReplyCannotOverruleTheOriginalOrTheUncitedImage() async throws {
    let proposal = FakeGatewayClient.extractQuoteResponse.output
    let a = try #require(proposal.pickupWindow?.span?.quote)
    let b = try #require(proposal.deliveryWindow?.span?.quote)
    let first = "Practice Cedar Movers"
    let rows = [a, b].joined(separator: "\n")
    let withdrawal = "Pickup postponed at 1234 Example Street"
    let original = DocumentText(text: SpanNormalization.joinPages([first, rows, withdrawal]), pageCount: 3)
    let cleaned = ClassERedaction.redact(original)
    #expect(!cleaned.text.contains("postponed") && !cleaned.text.contains("1234 Example"))
    let stub = try await FakeGatewayClient(delay: .zero).extractQuote(cleaned)
    // A favorable report based only on the actual upload. This test
    // supplies no OCR or private correction to the fake gateway.
    let reply = ExtractQuoteResponse(
        output: stub.output, verification: QuoteVerification.buildReport(stub.output, sourceText: cleaned.text),
        attempts: stub.attempts)
    let roles = Set(reply.verification.spans.filter { $0.verified && $0.factPath.hasSuffix("Window") }.map(\.factPath))
    #expect(roles == ["pickupWindow", "deliveryWindow"])
    for (source, last) in [(original.text, "Terms"), (cleaned.text, withdrawal), (original.text, withdrawal)] {
        let decision = CommitPolicy.decideQuoteExtraction(
            documentId: UUID(), extraction: reply.output,
            sourceText: source, ocrPageText: [1: first, 2: rows, 3: last])
        #expect(decision.event.extraction.pickupWindow == nil)
        #expect(decision.event.extraction.deliveryWindow == proposal.deliveryWindow)
        #expect(decision.event.extraction.vendor.name?.value == first)
        #expect(decision.reviewItems.contains { $0.factPath == "pickupWindow" && !$0.verified })
        #expect(!decision.reviewItems.contains { $0.quote?.contains("Example Street") == true })
    }
}
#endif
