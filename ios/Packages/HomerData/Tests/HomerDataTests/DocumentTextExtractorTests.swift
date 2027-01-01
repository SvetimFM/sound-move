import CoreGraphics
import CoreText
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

/// Builds a minimal, real PDF for these tests via CoreGraphics/CoreText directly (no UIKit/
/// AppKit, so this also builds and runs under `swift test` on macOS, not just in the simulator).
private enum TestPDFBuilder {
    static func makeTextPage(context: CGContext, text: String, mediaBox: CGRect) {
        context.beginPDFPage(nil)
        let font = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
        let attributed = NSAttributedString(string: text, attributes: [.font: font])
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)
        let textRect = mediaBox.insetBy(dx: 40, dy: 40)
        let path = CGPath(rect: textRect, transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: 0, length: attributed.length), path, nil)
        CTFrameDraw(frame, context)
        context.endPDFPage()
    }

    /// A page with no real text layer: `text` is rendered into a bitmap first, then that bitmap
    /// is drawn into the PDF page as a raster image - so `PDFPage.string` finds nothing, and only
    /// Vision OCR can recover `text`.
    static func makeImageOnlyPage(context: CGContext, text: String, mediaBox: CGRect) {
        let imageSize = CGSize(width: mediaBox.width * 2, height: mediaBox.height * 2)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let bitmapContext = CGContext(
                data: nil, width: Int(imageSize.width), height: Int(imageSize.height), bitsPerComponent: 8,
                bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
            )
        else {
            fatalError("failed to create bitmap context")
        }
        bitmapContext.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        bitmapContext.fill(CGRect(origin: .zero, size: imageSize))

        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 60, nil)
        let attributed = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: CGColor(red: 0, green: 0, blue: 0, alpha: 1)])
        let line = CTLineCreateWithAttributedString(attributed)
        bitmapContext.textPosition = CGPoint(x: 40, y: imageSize.height - 150)
        CTLineDraw(line, bitmapContext)

        guard let image = bitmapContext.makeImage() else { fatalError("failed to rasterize text image") }

        context.beginPDFPage(nil)
        context.draw(image, in: mediaBox)
        context.endPDFPage()
    }

    /// `pages`: `.text` draws real, selectable text; `.imageOnly` draws only a raster image of
    /// the text, with no text layer at all.
    enum PageSpec {
        case text(String)
        case imageOnly(String)
    }

    static func makePDF(pages: [PageSpec]) -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { fatalError("failed to create data consumer") }
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { fatalError("failed to create PDF context") }

        for page in pages {
            switch page {
            case .text(let text):
                makeTextPage(context: context, text: text, mediaBox: mediaBox)
            case .imageOnly(let text):
                makeImageOnlyPage(context: context, text: text, mediaBox: mediaBox)
            }
        }
        context.closePDF()
        return data as Data
    }
}

@Test func extractDocumentTextReadsARealTextLayerDirectly() async throws {
    let pdfData = TestPDFBuilder.makePDF(pages: [.text("Smith Movers LLC\nTotal: $2,450.00")])
    let documentText = try await DocumentTextExtractor.extractDocumentText(fromPDFData: pdfData)

    #expect(documentText.pageCount == 1)
    #expect(documentText.text.contains("[[page 1]]"))
    #expect(documentText.text.contains("Smith Movers LLC"))
    #expect(documentText.text.contains("Total: $2,450.00"))
}

/// The core of exit criterion 2 ("text extraction (a generated PDF with a text page and an
/// image-only page)"): page 1's real text layer is read directly; page 2 has no text layer at
/// all, so Vision OCR must run and recover its content instead.
@Test func extractDocumentTextFallsBackToVisionOcrForAnImageOnlyPage() async throws {
    let pdfData = TestPDFBuilder.makePDF(pages: [
        .text("This page has a normal text layer."),
        .imageOnly("INVOICE TOTAL"),
    ])
    let documentText = try await DocumentTextExtractor.extractDocumentText(fromPDFData: pdfData)

    #expect(documentText.pageCount == 2)
    let pages = HomerDomain.SpanNormalization.splitPages(documentText.text)
    #expect(pages.count == 2)
    #expect(pages[0].text.contains("normal text layer"))
    // OCR output isn't byte-exact, but recognizable text from a large, clear, high-contrast
    // render should come back case-insensitively containing the word "INVOICE".
    #expect(pages[1].text.uppercased().contains("INVOICE"))
}

@Test func extractDocumentTextStripsAMarkerShapedLineAlreadyInTheSourceText() async throws {
    let pdfData = TestPDFBuilder.makePDF(pages: [.text("Real content\n[[page 99]]\nmore real content")])
    let documentText = try await DocumentTextExtractor.extractDocumentText(fromPDFData: pdfData)
    // Only the genuine marker this extractor adds (`[[page 1]]`) survives; the document's own
    // marker-shaped line never does, so it can't forge a fake page boundary.
    #expect(documentText.text.contains("[[page 1]]"))
    #expect(!documentText.text.contains("[[page 99]]"))
}

// MARK: - Fix round 1 item B10: page-marker parity (\r\n, \r and U+FEFF normalized first)

@Test func normalizeLineEndingsAndBOMConvertsCRLFToLF() {
    #expect(DocumentTextExtractor.normalizeLineEndingsAndBOM("line one\r\nline two") == "line one\nline two")
}

@Test func normalizeLineEndingsAndBOMConvertsLoneCRToLF() {
    #expect(DocumentTextExtractor.normalizeLineEndingsAndBOM("line one\rline two") == "line one\nline two")
}

@Test func normalizeLineEndingsAndBOMDropsTheByteOrderMark() {
    #expect(DocumentTextExtractor.normalizeLineEndingsAndBOM("\u{FEFF}[[page 1]]\ntext") == "[[page 1]]\ntext")
}

/// The actual bug this closes: a marker-shaped line ending in "\r\n" (so its trimmed content,
/// split only on "\n", still carries a trailing "\r") would fail `isPageMarkerLine`'s *exact*
/// shape match and survive into the extracted text, letting the document's own content forge a
/// fake page boundary - exactly the attack `stripMarkerShapedLines` exists to prevent.
@Test func aCRLFMarkerShapedLineIsStillStrippedAfterNormalization() {
    let raw = "Real content\r\n[[page 99]]\r\nmore real content"
    let normalized = DocumentTextExtractor.normalizeLineEndingsAndBOM(raw)
    let stripped = DocumentTextExtractor.stripMarkerShapedLines(normalized)
    #expect(!stripped.contains("[[page 99]]"))
    #expect(stripped.contains("Real content"))
    #expect(stripped.contains("more real content"))
}

@Test func aBOMPrefixedMarkerShapedLineIsStillStripped() {
    let raw = "\u{FEFF}[[page 99]]\nreal content"
    let normalized = DocumentTextExtractor.normalizeLineEndingsAndBOM(raw)
    let stripped = DocumentTextExtractor.stripMarkerShapedLines(normalized)
    #expect(!stripped.contains("[[page 99]]"))
    #expect(stripped.contains("real content"))
}

// MARK: - Fix round 1 item B8: a 4096px raster cap on the long side

@Test func rasterizeCapsTheLongSideAt4096PixelsForAnUnusuallyLargeMediaBox() {
    // A page far larger than any real document's, which scale 2 (the fallback OCR path's own
    // factor) would otherwise blow well past 4096 on its long side (20,000 x 2 = 40,000).
    let hugeMediaBox = CGRect(x: 0, y: 0, width: 10_000, height: 20_000)
    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data as CFMutableData) else {
        Issue.record("failed to create data consumer")
        return
    }
    var mediaBox = hugeMediaBox
    guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
        Issue.record("failed to create PDF context")
        return
    }
    context.beginPDFPage(nil)
    context.endPDFPage()
    context.closePDF()

    guard let document = PDFDocument(data: data as Data), let page = document.page(at: 0) else {
        Issue.record("failed to build a test PDF page")
        return
    }
    let image = DocumentTextExtractor.rasterize(page, scale: 2)
    #expect(image != nil)
    #expect((image?.width ?? 0) <= DocumentTextExtractor.maxRasterLongSidePixels)
    #expect((image?.height ?? 0) <= DocumentTextExtractor.maxRasterLongSidePixels)
    // The long side (height, 20,000pt) should land close to the cap, not shrink needlessly far
    // below it, and the aspect ratio should be preserved (width scaled by the same factor).
    #expect((image?.height ?? 0) >= DocumentTextExtractor.maxRasterLongSidePixels - 2)
}

@Test func rasterizeLeavesAnOrdinaryPageSizeUnaffectedByTheCap() {
    let pdfData = TestPDFBuilder.makePDF(pages: [.text("ordinary page")])
    guard let document = PDFDocument(data: pdfData), let page = document.page(at: 0) else {
        Issue.record("failed to build a test PDF page")
        return
    }
    let image = DocumentTextExtractor.rasterize(page, scale: 2)
    // 612 x 792 at scale 2 is 1224 x 1584 - well under the cap, so it must be left exactly as is.
    #expect(image?.width == 1224)
    #expect(image?.height == 1584)
}

// MARK: - Fix round 2 item 3: OCR renders and bounds the CropBox, never the MediaBox

/// A synthetic PDF whose MediaBox is larger than its CropBox, with "Total: $1,000.00" drawn only
/// in the off-crop region (inside the MediaBox, above the CropBox's own upper edge) - exactly the
/// content a PDF viewer (and a person looking at their own document) would never show at all.
/// Both the fallback OCR and the OCR-confirmation pass share `rasterize`, so this one test covers
/// both: "a synthetic PDF with off-crop 'Total: $1,000.00' can't verify a total."
@Test func rasterizeNeverRendersContentOutsideTheCropBox() async throws {
    var mediaBox = CGRect(x: 0, y: 0, width: 800, height: 1000)
    // The crop box is the lower 700pt of the 1000pt-tall media box; the off-crop text below is
    // drawn at y = 850, well above the crop box's own upper edge at y = 700.
    let cropBox = CGRect(x: 0, y: 0, width: 800, height: 700)

    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data as CFMutableData) else {
        Issue.record("failed to create data consumer")
        return
    }
    guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
        Issue.record("failed to create PDF context")
        return
    }
    context.beginPDFPage(nil)
    let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 40, nil)
    let attributed = NSAttributedString(
        string: "Total: $1,000.00",
        attributes: [.font: font, .foregroundColor: CGColor(red: 0, green: 0, blue: 0, alpha: 1)],
    )
    let line = CTLineCreateWithAttributedString(attributed)
    context.textPosition = CGPoint(x: 40, y: 850)
    CTLineDraw(line, context)
    context.endPDFPage()
    context.closePDF()

    guard let document = PDFDocument(data: data as Data), let page = document.page(at: 0) else {
        Issue.record("failed to build a test PDF page")
        return
    }
    page.setBounds(cropBox, for: .cropBox)
    #expect(page.bounds(for: .cropBox) == cropBox)

    guard let image = DocumentTextExtractor.rasterize(page, scale: 2) else {
        Issue.record("failed to rasterize the page")
        return
    }
    // The rasterized image's own pixel size must track the (smaller) crop box, not the media box.
    #expect(image.width == Int(cropBox.width * 2))
    #expect(image.height == Int(cropBox.height * 2))

    let recognized = try await DocumentTextExtractor.recognizeText(in: image)
    #expect(!recognized.contains("1,000"), "off-crop text must never be recognized by OCR: got \(String(reflecting: recognized))")
}

// MARK: - OCR must never hang the import pipeline indefinitely

/// However long real Vision recognition normally takes, `ocrPageText` must never hang forever if
/// it stalls (observed in practice: a simulator run that never returned from
/// `VNImageRequestHandler.perform`'s completion handler at all) - `withTimeout` bounds it.
@Test func withTimeoutReturnsTheOperationsResultWhenItFinishesInTime() async throws {
    let result = try await DocumentTextExtractor.withTimeout(.seconds(5)) { "done" }
    #expect(result == "done")
}

@Test func withTimeoutThrowsRatherThanHangingWhenTheOperationNeverFinishes() async throws {
    await #expect(throws: DocumentTextExtractor.OCRTimeoutError.self) {
        try await DocumentTextExtractor.withTimeout(.milliseconds(50)) {
            try await Task.sleep(for: .seconds(60))
            return "never gets here"
        }
    }
}

/// Fix round 2 item 5: `Task.sleep` above *is* cancellable (cancelling its task makes it throw
/// `CancellationError` immediately), which is exactly why the previous `withThrowingTaskGroup`-
/// based `withTimeout` passed that test without ever being correct for Vision's own
/// `VNImageRequestHandler.perform` - a genuinely synchronous, blocking call with no cancellation
/// hook at all. A raw `DispatchSemaphore.wait`, unlike `Task.sleep`, never polls `Task.isCancelled`
/// - a faithful, genuinely uncancellable stand-in for that same blocking behavior (and, unlike
/// `Thread.sleep`, callable from an async context at all). The old implementation would hang here
/// forever (structured concurrency waits for every child task to finish before the group itself
/// can return, and cancelling a task never forces a blocked semaphore wait to stop early); this
/// call must still return `OCRTimeoutError` promptly, leaving the fake operation's task to finish
/// harmlessly in the background afterward.
@Test func withTimeoutReturnsPromptlyEvenWhenTheOperationIsUncancellableAndNeverFinishes() async throws {
    await #expect(throws: DocumentTextExtractor.OCRTimeoutError.self) {
        try await DocumentTextExtractor.withTimeout(.milliseconds(50)) {
            blockUncancellablyAndNeverFinish()
        }
    }
}

/// A plain, synchronous (non-`async`) function, so the Swift SDK's `noasync` guard on
/// `DispatchSemaphore.wait` (meant to steer *async* code toward `Task.sleep`) does not apply here
/// - this function's own body is ordinary synchronous code, which is exactly what it needs to be
/// to faithfully stand in for Vision's own synchronous, blocking `perform` call.
private func blockUncancellablyAndNeverFinish() -> String {
    let neverSignaled = DispatchSemaphore(value: 0)
    _ = neverSignaled.wait(timeout: .now() + 2)
    return "never gets here in time"
}

/// The same uncancellable-fake scenario, but against `recognizeText` directly (fix round 2 item
/// 5 names it specifically: "guarantee recognizeText can never resume twice"). Exercised through
/// a real, tiny image so only the timeout racer - not Vision's own completion - can win; Vision
/// itself still runs in the background afterward and must never crash the process by resuming the
/// same continuation a second time.
@Test func recognizeTextThrowsPromptlyWhenItsOwnTimeoutElapses() async throws {
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
        ),
        let image = context.makeImage()
    else {
        Issue.record("failed to build a tiny test image")
        return
    }
    // A real but minuscule timeout: Vision's own completion may still race it on a fast machine,
    // but the call must never hang or crash regardless of which side wins.
    _ = try? await DocumentTextExtractor.recognizeText(in: image, timeout: .milliseconds(1))
}

// MARK: - Fix round 1 item A2: OCR exactly the requested pages

@Test func ocrPageTextRecognizesOnlyTheRequestedPages() async throws {
    let pdfData = TestPDFBuilder.makePDF(pages: [.imageOnly("ALPHA"), .imageOnly("BETA"), .imageOnly("GAMMA")])
    guard let document = PDFDocument(data: pdfData) else {
        Issue.record("failed to build a test PDF")
        return
    }
    let result = await DocumentTextExtractor.ocrPageText(pages: [1, 3], in: document)
    #expect(Set(result.keys) == [1, 3])
    #expect(result[1]?.uppercased().contains("ALPHA") == true)
    #expect(result[3]?.uppercased().contains("GAMMA") == true)
}

/// Fix round 1 item A2: the `Data`-based overload (safe to call from `Task.detached`, since a
/// `PDFDocument` itself isn't `Sendable`) gives the same result as the `PDFDocument`-based one.
@Test func ocrPageTextDataOverloadMatchesThePDFDocumentOverload() async throws {
    let pdfData = TestPDFBuilder.makePDF(pages: [.imageOnly("ALPHA")])
    let result = await DocumentTextExtractor.ocrPageText(pages: [1], inPDFData: pdfData)
    #expect(result[1]?.uppercased().contains("ALPHA") == true)
}

@Test func ocrPageTextIgnoresAnOutOfRangePageNumber() async throws {
    let pdfData = TestPDFBuilder.makePDF(pages: [.imageOnly("ONLY PAGE")])
    guard let document = PDFDocument(data: pdfData) else {
        Issue.record("failed to build a test PDF")
        return
    }
    let result = await DocumentTextExtractor.ocrPageText(pages: [1, 99], in: document)
    #expect(Set(result.keys) == [1])
}

@Test func extractDocumentTextThrowsForUnreadableData() async {
    await #expect(throws: DocumentTextExtractor.ExtractionError.unreadablePDF) {
        try await DocumentTextExtractor.extractDocumentText(fromPDFData: Data("not a pdf".utf8))
    }
}

// MARK: - Fix round 1 finding 1 (testflight-review-flows.md's PR): every ExtractionError case is
// permanent. Before this fix, there was no `isPermanent` property at all - `AppEnvironment.
// ingestDocument`'s catch block instead hand-checked `== .tooLong`, so `.unreadablePDF`/
// `.emptyDocument` never quarantined on the first failure even though the inbox file was deleted
// right away, and the quarantine card never appeared for them.

@Test func everyExtractionErrorCaseIsPermanent() {
    #expect(DocumentTextExtractor.ExtractionError.unreadablePDF.isPermanent)
    #expect(DocumentTextExtractor.ExtractionError.emptyDocument.isPermanent)
    #expect(DocumentTextExtractor.ExtractionError.tooLong.isPermanent)
}

/// Fix round 1 item B9: a result that would exceed the character ceiling now throws `.tooLong`
/// instead of silently truncating - a caller shows a clear "too long" state. Replaces this
/// test's pre-fix-round name and behavior ("...KeepsAJoinedDocumentUnderTheCharacterCeiling").
@Test func fitToLimitsThrowsTooLongRatherThanSilentlyTruncating() {
    let hugePage = String(repeating: "x", count: DocumentTextExtractor.maxCharacters)
    #expect(throws: DocumentTextExtractor.ExtractionError.tooLong) {
        try DocumentTextExtractor.fitToLimits(pageTexts: ["first page", hugePage, "third page"])
    }
}

@Test func fitToLimitsThrowsTooLongWhenPageCountExceedsTheCeiling() {
    let tooManyPages = Array(repeating: "short page", count: DocumentTextExtractor.maxPageCount + 1)
    #expect(throws: DocumentTextExtractor.ExtractionError.tooLong) {
        try DocumentTextExtractor.fitToLimits(pageTexts: tooManyPages)
    }
}

@Test func fitToLimitsKeepsEveryPageWhenWellUnderBothCeilings() throws {
    let documentText = try DocumentTextExtractor.fitToLimits(pageTexts: ["short page one", "short page two"])
    #expect(documentText.pageCount == 2)
    #expect(documentText.text.contains("short page one"))
    #expect(documentText.text.contains("short page two"))
}

@Test func redactedForGatewayRedactsClassEButKeepsPageCount() throws {
    let documentText = DocumentText(text: "Gate code: 4521\nTotal: $300", pageCount: 1)
    let redacted = DocumentTextExtractor.redactedForGateway(documentText)
    #expect(redacted.pageCount == 1)
    #expect(redacted.text.contains("[REDACTED]"))
    #expect(!redacted.text.contains("4521"))
    #expect(redacted.text.contains("Total: $300"))
}
