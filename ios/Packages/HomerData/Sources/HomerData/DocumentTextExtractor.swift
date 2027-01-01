import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import PDFKit
import Vision

/// Turns an imported PDF into the gateway's `DocumentText` (docs/briefs/
/// phase-1b-ios-quote-flow.md deliverable 3): the PDFKit text layer per page, falling back to
/// Vision OCR for a page with almost no text, joined with page markers
/// (`SpanNormalization.joinPages`) and kept within the schema's limits. **Never calls the
/// gateway or redacts anything itself** - that is `ClassERedaction.redactClassE`, applied by the
/// caller as late as possible, right before a network call (`redactedForGateway` below), never
/// here, so every other local use of the extracted text (persisting it, re-verifying spans
/// against it) still sees the real content.
extension DocumentTextExtractor {
    /// A page whose PDFKit text layer has fewer than this many characters (after trimming) is
    /// treated as image-only and goes through Vision OCR instead (docs/briefs/
    /// phase-1b-ios-quote-flow.md: "under about 20 characters").
    public static let minimumTextLayerLength = 20

    /// `DocumentText.text`'s schema ceiling (schemas/ai/DocumentText.schema.json).
    public static let maxCharacters = 200_000
    /// `DocumentText.pageCount`'s schema ceiling.
    public static let maxPageCount = 1000

    public enum ExtractionError: Error, Equatable, Sendable {
        case unreadablePDF
        case emptyDocument
        /// Fix round 1 item B9 ("quotes over the gateway's extract limit get a clear 'too long'
        /// state"): the extracted text exceeds `DocumentText`'s schema ceiling. This used to be
        /// handled by silently dropping trailing pages (or truncating a single huge page) and
        /// returning a partial result with no signal that anything was lost - which meant facts
        /// from the dropped pages would be re-verified against a `sourceText` that no longer
        /// contains them, with no visible explanation for the user. A caller catches this and
        /// shows an explicit "too long to process" state instead.
        case tooLong

        case lockedPDF

        /// A closed set of user-facing reasons. Never persist a provider
        /// exception, a PDF name or any text that came from the document.
        public var importReason: DocumentQuarantineCardBuilder.Reason {
            switch self {
            case .unreadablePDF: .unreadable
            case .emptyDocument: .emptyDocument
            case .tooLong: .tooLarge
            case .lockedPDF: .lockedPDF
            }
        }

        public var isPermanent: Bool { !importReason.canRetry }
    }

    /// Check the structure before handing a shared copy to a PDF viewer.
    /// A locked copy never opens a password prompt in the inbox.
    public static func previewIssue(_ data: Data) -> ExtractionError? {
        guard !DocumentInbox.exceedsMaxFileSize(byteCount: data.count) else { return .tooLong }
        guard let document = PDFDocument(data: data) else { return .unreadablePDF }
        return structureIssue(document)
    }

    private static func structureIssue(_ document: PDFDocument) -> ExtractionError? {
        guard !document.isLocked else { return .lockedPDF }
        guard document.pageCount > 0 else { return .emptyDocument }
        guard document.pageCount <= maxPageCount else { return .tooLong }
        return nil
    }

    /// Extracts `document`'s pages into one `DocumentText`, OCRing any page whose text layer is
    /// too sparse to be real, and stripping any line in the source that merely *looks* like a
    /// page marker - a real quote PDF is a handful of
    /// pages, so this only ever matters for a pathological input.
    public static func extractDocumentText(from document: PDFDocument) async throws -> DocumentText {
        if let problem = structureIssue(document) { throw problem }

        let pageCount = document.pageCount
        var pageTexts: [String] = []
        pageTexts.reserveCapacity(pageCount)
        for index in 0..<pageCount {
            try Task.checkCancellation()
            guard let page = document.page(at: index) else {
                pageTexts.append("")
                continue
            }
            pageTexts.append(try await extractPageText(page))
        }

        return try fitToLimits(pageTexts: pageTexts)
    }

    /// `PDFDocument(data:)` returns `nil` for anything unreadable; callers decrypt the blob
    /// first, so this only ever sees plaintext PDF bytes.
    public static func extractDocumentText(fromPDFData data: Data) async throws -> DocumentText {
        guard let document = PDFDocument(data: data) else { throw ExtractionError.unreadablePDF }
        return try await extractDocumentText(from: document)
    }

    // MARK: - Per-page extraction

    private static func extractPageText(_ page: PDFPage) async throws -> String {
        let layerText = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawText: String
        if layerText.count >= minimumTextLayerLength {
            rawText = layerText
        } else {
            rawText = try await recognizeText(on: page)
        }
        return stripMarkerShapedLines(normalizeLineEndingsAndBOM(rawText))
    }

    /// Fix round 1 item B10 ("page-marker parity"): normalizes `\r\n` and lone `\r` to `\n`, and
    /// drops U+FEFF (byte-order mark), in every page *before* `stripMarkerShapedLines` runs - a
    /// PDF's text layer (or OCR output) can use either line-ending convention or carry a leading
    /// BOM, and either one could otherwise hide a real "[[page N]]"-shaped line from the marker
    /// stripper (a line ending in a stray "\r", or a BOM sitting in front of the very first
    /// bracket, means the line's trimmed content no longer matches the marker shape exactly) or
    /// let one slip through unstripped.
    static func normalizeLineEndingsAndBOM(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
    }

    /// Strips any line that is, on its own, exactly a page-marker shape (`[[page N]]`) - see
    /// `SpanNormalization.isPageMarkerLine`.
    static func stripMarkerShapedLines(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !SpanNormalization.isPageMarkerLine(String($0)) }
            .joined(separator: "\n")
    }

    // MARK: - Vision OCR fallback

    /// The low-level OCR calls process a specific set of pages. QuoteDocumentReview
    /// bounds the full-document pass required for prices and inventory counts.
    /// However long real Vision recognition over one rasterized page normally takes, it must
    /// never be allowed to hang the whole import indefinitely - a bound, not a tuned performance
    /// target. A page that times out is simply missing from the result, same as one Vision
    /// fails on outright (see this function's own doc comment).
    static let perPageOCRTimeout: Duration = .seconds(20)

    public static func ocrPageText(pages: Set<Int>, in document: PDFDocument) async -> [Int: String] {
        var result: [Int: String] = [:]
        for page in pages.sorted() {
            guard page >= 1, let pdfPage = document.page(at: page - 1) else { continue }
            guard let cgImage = rasterize(pdfPage, scale: 2) else { continue }
            guard let recognized = try? await withTimeout(perPageOCRTimeout, { try await recognizeText(in: cgImage) }) else { continue }
            result[page] = recognized
        }
        return result
    }

    /// `Data`-based overload of the above, safe to call from inside `Task.detached` - a
    /// `PDFDocument` itself is not `Sendable` (so it can never cross a `Task.detached` boundary
    /// directly), but raw `Data` is. Vision OCR runs real, synchronous, blocking work
    /// (`VNImageRequestHandler.perform`) on whatever thread calls it; every caller in this
    /// codebase runs it inside `Task.detached` for exactly that reason - calling it directly from
    /// a `@MainActor` context (as the app's real UI code always is) would block the main thread
    /// for the duration, and on the simulator, Vision's own first-time setup can itself need the
    /// main run loop, which would deadlock rather than merely stall.
    public static func ocrPageText(pages: Set<Int>, inPDFData data: Data) async -> [Int: String] {
        guard let document = PDFDocument(data: data), !document.isLocked else { return [:] }
        return await ocrPageText(pages: pages, in: document)
    }

    /// Rasterizes `page` into an image and runs `VNRecognizeTextRequest` on it. Renders directly
    /// into a `CGContext` (`PDFPage.draw(with:to:)`) rather than going through `PDFPage.thumbnail`
    /// (`UIImage` on iOS, `NSImage` on macOS - this package's test target also builds for macOS),
    /// so the whole pipeline stays on `CoreGraphics`/`Vision` types only.
    private static func recognizeText(on page: PDFPage) async throws -> String {
        guard let cgImage = rasterize(page, scale: 2) else { return "" }
        return try await recognizeText(in: cgImage)
    }

    /// Fix round 1 item B8 ("caps and quarantine"): the long side of a rasterized page never
    /// exceeds this many pixels - OCR accuracy past this is marginal, while a hostile or just
    /// unusually large/high-`mediaBox` PDF page scaled by a fixed factor could otherwise demand
    /// an enormous `CGContext` allocation.
    public static let maxRasterLongSidePixels = 4096

    /// Fix round 2 item 3 ("OCR on the CropBox"): both the fallback OCR (`recognizeText(on:)`) and
    /// the OCR confirmation pass (`ocrPageText`) share this one rasterizer, so fixing it here fixes
    /// both call sites at once. `.cropBox`, never `.mediaBox` - the crop box is what a PDF viewer
    /// (and a person) actually sees; the media box can be larger and include content that was
    /// deliberately cropped out of view. Rasterizing (and bounding) by `.mediaBox` would let text
    /// positioned outside the visible page - off-crop content a user never sees at all - still
    /// come back from Vision and (for the OCR-confirmation path in `QuoteSpanVerification`)
    /// wrongly *confirm* a span the user could never have verified by looking at their own
    /// document.
    static func rasterize(_ page: PDFPage, scale: CGFloat) -> CGImage? {
        let bounds = page.bounds(for: .cropBox)
        guard scale.isFinite, scale > 0, bounds.width.isFinite, bounds.height.isFinite,
            bounds.origin.x.isFinite, bounds.origin.y.isFinite, bounds.width > 0, bounds.height > 0
        else { return nil }
        let requestedWidth = bounds.width * scale
        let requestedHeight = bounds.height * scale
        let longSide = max(requestedWidth, requestedHeight)
        guard longSide.isFinite && longSide > 0 else { return nil }
        let cappedScale = longSide > CGFloat(maxRasterLongSidePixels) ? scale * (CGFloat(maxRasterLongSidePixels) / longSide) : scale
        let width = Int(bounds.width * cappedScale)
        let height = Int(bounds.height * cappedScale)
        guard (1...maxRasterLongSidePixels).contains(width), (1...maxRasterLongSidePixels).contains(height) else { return nil }
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
            )
        else { return nil }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: cappedScale, y: cappedScale)
        context.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
        page.draw(with: .cropBox, to: context)
        return context.makeImage()
    }

    /// Recognizes text in a standalone image, bounded by `timeout` (fix round 2 item 5: "the OCR
    /// timeout really bounds Vision" - defaults to `perPageOCRTimeout`, the same bound every real
    /// caller already uses). A conservative, long-established API (`VNRecognizeTextRequest`)
    /// rather than iOS 26's newer `RecognizeDocumentsRequest` - the brief allows either
    /// ("RecognizeDocumentsRequest on iOS 26, or VNRecognizeTextRequest"); this one also runs on
    /// macOS, which is what lets this whole pipeline be unit-tested with `swift test` rather than
    /// only ever exercised in the simulator.
    ///
    /// One unstructured continuation, resumed exactly once - from either Vision's own completion
    /// or a `DispatchQueue.asyncAfter` timer, whichever gets there first - guarded by
    /// `SingleResume` so it can *never* resume twice (a second `resume` on the same
    /// `CheckedContinuation` is a fatal runtime trap, not a recoverable error). This bounds Vision
    /// itself, rather than relying on an outer `withTimeout` wrapper the way `ocrPageText` also
    /// does above it - see `withTimeout`'s own doc comment for why a `TaskGroup`-based bound alone
    /// is not sufficient for a call this synchronous and uncancellable.
    static func recognizeText(in cgImage: CGImage, timeout: Duration = perPageOCRTimeout) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let resumer = SingleResume(continuation)
            // `VNImageRequestHandler.perform` is a genuinely synchronous, blocking call - it does
            // not return until recognition finishes. Dispatched onto a GCD global queue, not run
            // directly on whichever Swift concurrency executor reached this continuation: Swift's
            // cooperative thread pool has a *fixed*, small number of threads, and blocking one of
            // them for the duration (observed in practice, multiple sequential pages per import -
            // `ocrPageText`) can starve every other task sharing that pool, including unrelated
            // ones. A GCD global queue has its own, separate thread management and cannot starve
            // the cooperative pool this way.
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest { request, error in
                    if let error {
                        resumer.resume(with: .failure(error))
                        return
                    }
                    let observations = request.results as? [VNRecognizedTextObservation] ?? []
                    let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                    resumer.resume(with: .success(lines.joined(separator: "\n")))
                }
                request.recognitionLevel = .accurate
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    resumer.resume(with: .failure(error))
                }
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + timeout.timeIntervalApproximation) {
                resumer.resume(with: .failure(OCRTimeoutError()))
            }
        }
    }

    // MARK: - Redaction, applied only right before a network call

    /// Class E (ephemeral secrets - gate, door, lockbox and alarm codes) must never reach the
    /// gateway (docs/briefs/phase-1b-ios-quote-flow.md: "Redact class E on device before
    /// anything leaves the device"; docs/architecture/ai-layer.md: the app's on-device redaction
    /// is the control, the gateway's own copy defense in depth only). Returns `RedactedDocumentText`
    /// (fix round 1 item A3), not a plain `DocumentText`, so `GatewayClientProtocol` can require
    /// it and no caller can forget this step - never applied to the copy kept for local use
    /// (persisting it, re-verifying spans), so a user's own PDFView still shows their real
    /// document.
    public static func redactedForGateway(_ documentText: DocumentText) -> RedactedDocumentText {
        ClassERedaction.redact(documentText)
    }

    // MARK: - Fitting the schema's limits

    /// Fix round 1 item B9: throws `.tooLong` rather than silently dropping trailing pages or
    /// truncating a huge one - a caller shows a clear "too long" state instead of continuing
    /// with data the user never asked to have cut, and (just as important) a `sourceText` that
    /// no longer matches what the gateway was actually told. `pageCount` also stays within
    /// `maxPageCount` - a document with more pages than that is just as much a "too long" case.
    static func fitToLimits(pageTexts: [String]) throws -> DocumentText {
        guard pageTexts.count <= maxPageCount else { throw ExtractionError.tooLong }
        let joined = SpanNormalization.joinPages(pageTexts)
        guard joined.count <= maxCharacters else { throw ExtractionError.tooLong }
        return DocumentText(text: joined, pageCount: pageTexts.count)
    }
}
