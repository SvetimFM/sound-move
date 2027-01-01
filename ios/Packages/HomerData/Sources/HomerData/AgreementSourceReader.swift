import Foundation
import HomerDomain
import PDFKit

public enum AgreementSourceReader {
    /// Use only bytes authenticated by the local document store and matching
    /// the exact source under review. Re-extract even when the file is from
    /// this device. A different OCR result must not inherit an old locator.
    public static func line(_ source: AgreementSource, in data: Data) async throws -> String? {
        try Task.checkCancellation()
        guard !DocumentInbox.exceedsMaxFileSize(byteCount: data.count),
            DocumentBlobStore.sha256Hex(data) == source.digest
        else { throw MoveInputError.reference }
        let text = try await LocalAgreementReview.source(data)
        guard text.pageCount == source.pageCount else { throw MoveInputError.reference }
        let excerpt = try source.confirm(in: text)
        try Task.checkCancellation()
        return excerpt
    }

    /// Do not turn a number inside a different label or a repeated sentence
    /// into a citation. The complete trimmed line must appear exactly once
    /// on this page. A scan can keep the line read by OCR with no highlight.
    public static func uniqueSelection(_ text: String, page number: Int, in document: PDFDocument) -> PDFSelection? {
        guard number >= 1, number <= document.pageCount,
            let page = document.page(at: number - 1),
            let raw = page.string, raw.utf8.count <= 800_000,
            !text.isEmpty, text.utf8.count <= 4_096, !text.contains(where: \.isNewline)
        else { return nil }
        var result: NSRange?
        for line in raw.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.utf8.elementsEqual(text.utf8) else { continue }
            guard result == nil, let span = line.range(of: text, options: .literal) else { return nil }
            result = NSRange(span, in: raw)
        }
        guard let result, let selection = page.selection(for: result), selection.pages.count == 1,
            selection.pages.first === page, selection.string?.utf8.elementsEqual(text.utf8) == true
        else { return nil }
        return selection
    }
}
