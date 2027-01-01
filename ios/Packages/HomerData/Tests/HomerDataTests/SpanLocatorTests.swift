import CoreGraphics
import CoreText
import Foundation
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

/// A minimal single-page, real PDF with a real text layer, built the same way
/// `DocumentTextExtractorTests`'s `TestPDFBuilder` does (CoreGraphics/CoreText directly, so this
/// builds and runs under `swift test` on macOS too).
private func makeSinglePagePDF(text: String) -> Data {
    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data as CFMutableData) else { fatalError("failed to create data consumer") }
    var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { fatalError("failed to create PDF context") }

    context.beginPDFPage(nil)
    let font = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
    let attributed = NSAttributedString(string: text, attributes: [.font: font])
    let framesetter = CTFramesetterCreateWithAttributedString(attributed)
    let textRect = mediaBox.insetBy(dx: 40, dy: 40)
    let path = CGPath(rect: textRect, transform: nil)
    let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: attributed.length), path, nil)
    CTFrameDraw(frame, context)
    context.endPDFPage()
    context.closePDF()
    return data as Data
}

@Test func findSelectionMatchesTheRawQuoteWhenItIsAlreadyExact() throws {
    let pdfData = makeSinglePagePDF(text: "Total: $2,450.00 due at signing.")
    let document = try #require(PDFDocument(data: pdfData))
    let page = try #require(document.page(at: 0))

    let selection = SpanLocator.findSelection(for: "Total: $2,450.00", onPage: page, in: document)
    #expect(selection != nil)
}

/// Fix round 1 item 13's own scenario ("ASCII variants: curly -> straight quotes, dashes ->
/// hyphen"): the PDF's actual stored text is plain ASCII (common - many PDF generators store a
/// straight apostrophe/hyphen even where the rendered glyph looks curly), but the model's
/// span.quote came back with real curly-Unicode punctuation (an LLM transcribing what it
/// semantically reads as a curly quote/em dash) - the raw quote alone can never `findString` a
/// match against the PDF's straight-ASCII text.
@Test func findSelectionFallsBackToTheAsciiPunctuationVariant() throws {
    let pdfData = makeSinglePagePDF(text: "This is the mover's final offer-binding.")
    let document = try #require(PDFDocument(data: pdfData))
    let page = try #require(document.page(at: 0))
    let curlyQuote = "This is the mover\u{2019}s final offer\u{2014}binding."

    // Raw findString alone would fail: the query has curly quote/em dash, the PDF has straight.
    let rawMatches = document.findString(curlyQuote, withOptions: [.caseInsensitive])
    #expect(rawMatches.isEmpty)

    let selection = SpanLocator.findSelection(for: curlyQuote, onPage: page, in: document)
    #expect(selection != nil)
}

@Test func findSelectionReturnsNilWhenNoVariantMatchesAnywhereOnThePage() throws {
    let pdfData = makeSinglePagePDF(text: "Totally unrelated page content.")
    let document = try #require(PDFDocument(data: pdfData))
    let page = try #require(document.page(at: 0))

    let selection = SpanLocator.findSelection(for: "Something that was never on this page", onPage: page, in: document)
    #expect(selection == nil)
}

// MARK: - SpanNormalization.asciiPunctuationVariant

@Test func asciiPunctuationVariantConvertsCurlyQuotesAndDashesButKeepsWhitespace() {
    let input = "it\u{2019}s a \u{201C}great\u{201D} deal\u{2014}really.\nSecond line."
    let converted = SpanNormalization.asciiPunctuationVariant(input)
    #expect(converted == "it's a \"great\" deal-really.\nSecond line.")
}
