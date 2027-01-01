import Foundation
import HomerContracts
import HomerDomain

/// In-memory review for one verified PDF. The raw text stays here. Only
/// ReservationDocument.selecting can produce the optional request.
public struct BookingReview: Sendable {
    private let source: DocumentText
    private let scan: AgreementPageScan
    public let local: ReservationReading
    public let available: ReservationDocument?
    public let sourceSHA256: String
    public let limitation: ReservationDocumentError?

    @concurrent public static func prepare(_ data: Data, expectedSHA256: String) async throws -> Self {
        try await prepare(data, expectedSHA256: expectedSHA256, recognize: QuoteDocumentReview.localRecognizer)
    }

    @concurrent static func prepare(
        _ data: Data, expectedSHA256: String, recognize: @escaping QuoteDocumentReview.Recognizer
    ) async throws -> Self {
        try Task.checkCancellation()
        guard !DocumentInbox.exceedsMaxFileSize(byteCount: data.count) else {
            throw DocumentTextExtractor.ExtractionError.tooLong
        }
        guard DocumentBlobStore.sha256Hex(data) == expectedSHA256 else { throw ReservationDocumentError.stale }
        let text = try await LocalAgreementReview.source(data)
        let scan = try await LocalAgreementReview.scan(data, source: text, recognize: recognize)
        let reading = try ReservationReading(pdf: text, rendered: scan)
        try Task.checkCancellation()
        do {
            let eligible = try ReservationDocument(text)
            return .init(
                source: text, scan: scan, local: reading, available: eligible, sourceSHA256: expectedSHA256,
                limitation: nil)
        } catch let error as ReservationDocumentError {
            return .init(
                source: text, scan: scan, local: reading, available: nil, sourceSHA256: expectedSHA256,
                limitation: error)
        }
    }

    public func selecting(_ ids: Set<ReservationDocument.Line.ID>) throws -> ReservationDocument {
        guard let available else { throw limitation ?? .noLines }
        return try available.selecting(ids)
    }

    @concurrent public func checked(
        _ response: ExtractRentalReservationResponse, sent: ReservationDocument, runID: UUID
    ) async throws -> ReservationReading {
        try Task.checkCancellation()
        let result = try ReservationReading(pdf: source, sent: sent, response: response, runID: runID, rendered: scan)
        try Task.checkCancellation()
        return result
    }
}
