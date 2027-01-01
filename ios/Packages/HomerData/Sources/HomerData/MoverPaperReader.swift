import Foundation
import HomerContracts

/// Turns a chosen PDF or picture into text on this phone, with the same
/// extraction a saved quote uses. Nothing is stored and nothing is sent.
public enum MoverPaperReader {
    @concurrent public static func pdf(_ bytes: Data) async throws -> DocumentText {
        guard !DocumentInbox.exceedsMaxFileSize(byteCount: bytes.count) else { throw DocumentTextExtractor.ExtractionError.tooLong }
        return try await DocumentTextExtractor.extractDocumentText(fromPDFData: bytes)
    }

    @concurrent public static func photo(_ bytes: Data) async throws -> DocumentText {
        var scan = PaperScan()
        try await scan.add(PaperScan.prepare(bytes))
        return try await pdf(scan.pdf())
    }
}
