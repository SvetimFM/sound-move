import Foundation
import HomerContracts
import HomerDomain

/// Uses the same page numbering, OCR guardrails and marker stripping as quote verification.
public enum LocalAgreementReview {
    /// Only text, for locating a prior source and testing the label
    /// parser. A price or date in a user-facing form also needs the page pass.
    static func read(_ data: Data) async throws -> OfferReading {
        try OfferReading(pdf: await source(data))
    }

    static func readReservation(_ data: Data) async throws -> ReservationReading {
        try ReservationReading(pdf: await source(data))
    }

    @concurrent public static func read(_ data: Data, expectedSHA256: String) async throws -> OfferReading {
        try await read(data, expectedSHA256: expectedSHA256, recognize: QuoteDocumentReview.localRecognizer)
    }

    @concurrent static func read(
        _ data: Data, expectedSHA256: String, recognize: @escaping QuoteDocumentReview.Recognizer
    ) async throws -> OfferReading {
        try Task.checkCancellation()
        guard !DocumentInbox.exceedsMaxFileSize(byteCount: data.count) else {
            throw DocumentTextExtractor.ExtractionError.tooLong
        }
        guard DocumentBlobStore.sha256Hex(data) == expectedSHA256 else { throw MoveInputError.reference }
        let text = try await source(data)
        let evidence = try await scan(data, source: text, recognize: recognize)
        let result = try OfferReading(pdf: text, rendered: evidence)
        try Task.checkCancellation()
        return result
    }

    /// Opting out of online tools never precludes this check. The source
    /// is the exact PDF already authenticated for this reading. The image
    /// pass cannot create a candidate on its own.
    static func scan(_ data: Data, source: DocumentText, recognize: @escaping QuoteDocumentReview.Recognizer)
        async throws -> AgreementPageScan
    {
        try Task.checkCancellation()
        var visible: [Int: String] = [:]
        if AgreementPageScan.needsReview(source) {
            visible = try await QuoteDocumentReview.observe(
                data, pageCount: source.pageCount,
                order: Array(1...source.pageCount), check: { try Task.checkCancellation() }, recognize: recognize)
        }
        try Task.checkCancellation()
        return .init(source: source, recognized: visible)
    }

    /// A paper comparison belongs to the exact linked original. There
    /// is no request, network permission or extra stored document here.
    public static func inventory(_ data: Data, draft: OfferScopeDraft) async throws -> OfferListReview {
        try Task.checkCancellation()
        guard let original = draft.originalList, original.byteCount == data.count,
            !DocumentInbox.exceedsMaxFileSize(byteCount: data.count),
            DocumentBlobStore.sha256Hex(data) == original.digest
        else { throw MoveInputError.reference }
        let text = try await source(data)
        let review = try OfferListReview(pdf: text, original: original, draft: draft)
        try Task.checkCancellation()
        return review
    }

    public static func source(_ data: Data) async throws -> DocumentText {
        guard !DocumentInbox.exceedsMaxFileSize(byteCount: data.count) else {
            throw DocumentTextExtractor.ExtractionError.tooLong
        }
        try Task.checkCancellation()
        let text = try await DocumentTextExtractor.extractDocumentText(fromPDFData: data)
        try Task.checkCancellation()
        return text
    }
}
