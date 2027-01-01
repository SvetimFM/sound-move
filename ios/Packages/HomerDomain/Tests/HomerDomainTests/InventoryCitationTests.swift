import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct InventoryCitationTests {
    struct Example: Decodable {
        let pages: [String]
        let rows: [QuoteInventoryItem]
        let expected: [Bool]
        let ocr: [String]?
        let visible: [Bool]?
    }
    @Test func compareEveryProposedCountWithItsWholeLineInBothLayers() throws {
        let cases = try VectorFixtures.decode([Example].self, fromVector: "inventory-citations.json")
        #expect(cases.count >= 199)
        for (i, sample) in cases.enumerated() {
            let quote = makeQuote(totalCents: nil, inventory: sample.rows)
            let source = SpanNormalization.joinPages(sample.pages)
            func readings(_ text: [Int: String]?) -> [Bool] {
                QuoteSpanVerification.checkSpans(quote, sourceText: source, ocrPageText: text)
                    .filter { $0.factPath.hasPrefix("inventory[") }.map(\.verified)
            }
            #expect(readings(nil) == sample.expected, "Text \(i)")
            let ocr = Dictionary(
                uniqueKeysWithValues: (sample.ocr ?? sample.pages).enumerated().map { ($0.offset + 1, $0.element) })
            let visible = sample.visible ?? sample.expected
            #expect(readings(ocr) == visible, "Rendered \(i)")
            let choice = CommitPolicy.decideQuoteExtraction(
                documentId: UUID(), extraction: quote, sourceText: source, ocrPageText: ocr)
            let expected = zip(sample.rows, visible).filter { $0.1 }.map(\.0)
            #expect(choice.event.extraction.inventory == expected, "Committed \(i)")
            #expect(readings([:]).allSatisfy { !$0 }, "No OCR \(i)")
        }
    }
    @Test func repeatedPageIDsAndOversizedResultsCannotYieldAComparison() {
        let text = "3 - Lamps"
        let page = SpanNormalization.PageSlice(page: 1, text: text)
        let item = QuoteInventoryItem(description: "Lamps", quantity: 3, span: span(text))
        #expect(InventoryCitation.checked([item], pages: [page, page]) == [false])
        #expect(InventoryCitation.checked(Array(repeating: item, count: 501), pages: [page]).allSatisfy { !$0 })
    }
}
