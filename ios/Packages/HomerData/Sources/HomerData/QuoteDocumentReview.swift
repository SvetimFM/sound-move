import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import PDFKit

/// The on-device second pass. Neither the server's report nor the selectable
/// text layer can vouch for what appeared on another rendered page.
public enum QuoteDocumentReview {
    static let scanBudget: Duration = .seconds(45)

    public static func check(
        documentID: UUID, extraction: QuoteExtraction, source: DocumentText,
        pdf: Data, permit: OnlinePermit
    ) async throws -> CommitPolicy.QuoteExtractionDecision {
        try await check(
            documentID: documentID, extraction: extraction, source: source, pdf: pdf, permit: permit,
            recognize: localRecognizer)
    }

    typealias Recognizer = @Sendable (Int, CGImage, Duration) async throws -> String
    static let localRecognizer: Recognizer = { _, image, timeout in
        try await DocumentTextExtractor.recognizeText(in: image, timeout: timeout)
    }

    /// Rendering and recognition are shared with purely local review.
    /// Only the caller doing online work supplies an online permit.
    static func observe(
        _ pdf: Data, pageCount: Int, order: [Int], check: () throws -> Void,
        recognize: @escaping Recognizer
    ) async throws -> [Int: String] {
        try Task.checkCancellation()
        try check()
        guard !order.isEmpty, !DocumentInbox.exceedsMaxFileSize(byteCount: pdf.count),
            let file = PDFDocument(data: pdf), file.pageCount == pageCount
        else { return [:] }
        return try await scan(order, check: check) { index -> (Int, CGImage)? in
            autoreleasepool {
                file.page(at: index - 1).flatMap { DocumentTextExtractor.rasterize($0, scale: 2) }.map { (index, $0) }
            }
        } read: { image, timeout in
            try await recognize(image.0, image.1, timeout)
        }
    }

    /// Tests substitute recognition only. They still draw the document,
    /// supply a live permit and use the same bounded work and decision.
    static func check(
        documentID: UUID, extraction: QuoteExtraction, source: DocumentText, pdf: Data, permit: OnlinePermit,
        recognize: @escaping Recognizer
    ) async throws -> CommitPolicy.QuoteExtractionDecision {
        let work = Task.detached(priority: .userInitiated) {
            try permit.check()
            try permit.requireQuote(documentID, digest: DocumentBlobStore.sha256Hex(pdf))
            let checks = QuoteSpanVerification.checkSpans(extraction, sourceText: source.text)
            let order = QuotePageReview.order(checks, pageCount: source.pageCount)
            try permit.check()
            var ocr: [Int: String] = [:]
            if !order.isEmpty, SpanNormalization.validatePageSequence(source.text, pageCount: source.pageCount) == nil {
                ocr = try await observe(
                    pdf, pageCount: source.pageCount, order: order, check: { try permit.check() }, recognize: recognize)
            }
            try permit.check()
            let decision = CommitPolicy.decideQuoteExtraction(
                documentId: documentID, extraction: extraction, sourceText: source.text, ocrPageText: ocr)
            try permit.check()
            return decision
        }
        return try await withTaskCancellationHandler {
            let result = try await work.value
            try permit.check()
            return result
        } onCancel: {
            work.cancel()
        }
    }

    /// One raster at a time. A late observation cannot turn a partial
    /// pass into a completed one, or keep starting new work after revocation.
    /// Budget is for recognition. A synchronous draw can return late, in
    /// which case that image is dropped without starting recognition.
    static func scan<Page: Sendable>(
        _ pages: [Int], budget: Duration = scanBudget,
        check: () throws -> Void, render: (Int) -> Page?,
        read: @escaping @Sendable (Page, Duration) async throws -> String
    ) async throws -> [Int: String] {
        try Task.checkCancellation()
        try check()
        guard budget > .zero, pages.count <= QuotePageReview.pageLimit,
            pages.allSatisfy({ (1...DocumentTextExtractor.maxPageCount).contains($0) }),
            Set(pages).count == pages.count
        else { return [:] }
        let clock = ContinuousClock()
        let end = clock.now.advanced(by: min(budget, scanBudget))
        var remaining = QuotePageReview.textLimit
        var text: [Int: String] = [:]
        for index in pages {
            try Task.checkCancellation()
            try check()
            guard clock.now < end, remaining > 0 else { break }
            guard let image = render(index) else { continue }
            try check()
            let timeout = min(DocumentTextExtractor.perPageOCRTimeout, clock.now.duration(to: end))
            guard timeout > .zero else { break }
            let value: String
            do {
                value = try await DocumentTextExtractor.withTimeout(timeout) {
                    try await read(image, timeout)
                }
            } catch is DocumentTextExtractor.OCRTimeoutError {
                // Avoid queuing another page behind a recognition request
                // which may still be running inside Vision.
                break
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                continue
            }
            try Task.checkCancellation()
            try check()
            guard clock.now <= end else { break }
            let length = value.utf16.count
            guard length <= remaining else { break }
            text[index] = value
            remaining -= length
        }
        try Task.checkCancellation()
        try check()
        return text
    }
}
