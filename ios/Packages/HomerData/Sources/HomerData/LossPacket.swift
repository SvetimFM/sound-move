import CoreGraphics
import CoreText
import Foundation
import HomerDomain
import PDFKit

/// Prepared in memory. Each property entry is measured as a unit, so a
/// line amount cannot be stranded on the next page. Only the selected
/// page pixels are painted, without the original PDF objects or photo URL.
public enum LossPacket {
    private enum Page {
        case text([Block])
        case photo(ProofPhoto)
        case paper(ClaimPage, Int)
    }
    private struct Block {
        let rows: [CTLine]
        let divider: Bool
        var height: CGFloat { CGFloat(rows.count) * 18 + (divider ? 17 : 12) }
    }
    private static let limit = 40_000_000

    @concurrent public static func prepare(_ copy: LossCopy, captures: CaptureBlobStore, documents: DocumentBlobStore)
        async throws -> Data
    {
        guard let owner = copy.householdID else { throw ClaimReviewError.stale }
        return try render(
            copy,
            photo: { id in
                guard let photo = copy.photos.first(where: { $0.id == id })?.capture, photo.householdId == owner else {
                    return nil
                }
                return try? captures.reviewedImage(photo)
            },
            document: { id in
                guard let paper = copy.pages.first(where: { $0.paper.id == id })?.paper else { return nil }
                return try? documents.verifiedDecryptedData(
                    householdId: owner, documentId: id, expectedSHA256: paper.sourceSHA256)
            })
    }
    /// Recheck sources immediately before handing off an already reviewed
    /// PDF. Never regenerate a potentially different packet at handoff.
    @concurrent public static func verify(_ copy: LossCopy, captures: CaptureBlobStore, documents: DocumentBlobStore)
        async throws
    {
        guard let owner = copy.householdID else { throw ClaimReviewError.stale }
        for proof in copy.photos {
            try Task.checkCancellation()
            guard proof.capture.householdId == owner, try captures.reviewedImage(proof.capture) != nil else {
                throw ClaimReviewError.unreadable
            }
        }
        var seen = Set<UUID>()
        for p in copy.pages where seen.insert(p.paper.id).inserted {
            try Task.checkCancellation()
            guard
                try documents.verifiedDecryptedData(
                    householdId: owner, documentId: p.paper.id, expectedSHA256: p.paper.sourceSHA256) != nil
            else { throw ClaimReviewError.unreadable }
        }
        try Task.checkCancellation()
    }
    @concurrent public static func letter(_ copy: LossCopy) async throws -> Data {
        guard copy.pages.isEmpty, copy.photos.isEmpty else { throw ClaimReviewError.stale }
        return try render(copy, photo: { _ in nil }, document: { _ in nil })
    }

    /// A single selected page shown in the picker. The final packet uses
    /// this same visual conversion. The user's original remains separate.
    @concurrent public static func page(
        _ selection: ClaimPage, owner: UUID, documents: DocumentBlobStore, spanish: Bool
    ) async throws -> Data {
        try Task.checkCancellation()
        let data = try? documents.verifiedDecryptedData(
            householdId: owner, documentId: selection.paper.id, expectedSHA256: selection.paper.sourceSHA256)
        let source = try ClaimPacket.open(selection.paper, bytes: data)
        let words = LossWords(spanish: spanish)
        return try LetterPaper.document([selection], checkSize: check) { sheet, pick, _ in
            let caption = words[.pageName] + " \(pick.number) / \(pick.paper.pageCount)"
            try image(
                ClaimPacket.pageImage(pick, source: source), on: sheet, title: words[.paperName], caption: caption)
        }
    }
    static func check(_ size: Int) throws {
        guard size <= limit else { throw ClaimReviewError.tooLong }
    }
    public static func render(_ copy: LossCopy, photo: (UUID) -> Data?, document: (UUID) -> Data?) throws -> Data {
        try Task.checkCancellation()
        let words = LossWords(spanish: copy.spanish)
        guard !copy.text.isEmpty, copy.text.utf16.count <= 200_000, ClassERedaction.redactClassE(copy.text) == copy.text
        else {
            throw ClaimReviewError.privateContent
        }
        guard copy.photos.count <= LossSelection.photoLimit, copy.pages.count <= LossSelection.pageLimit,
            copy.photos.count + copy.pages.count <= LossSelection.totalLimit
        else { throw ClaimReviewError.tooLong }
        var pages = try paginate(copy)
        pages += copy.photos.map(Page.photo)
        var index = 0
        var previous: UUID?
        for p in copy.pages {
            if p.paper.id != previous {
                index += 1
                previous = p.paper.id
            }
            pages.append(.paper(p, index))
        }
        var current: (ClaimPaper, PDFDocument)?
        let bytes = try LetterPaper.document(pages, checkSize: check) { sheet, page, number in
            try autoreleasepool {
                switch page {
                case .text(let blocks):
                    draw(blocks, on: sheet)
                case .photo(let proof):
                    guard let owner = copy.householdID, proof.capture.householdId == owner,
                        let data = photo(proof.id)
                    else { throw ClaimReviewError.unreadable }
                    guard data.count == proof.capture.byteCount,
                        DocumentBlobStore.sha256Hex(data) == proof.capture.sha256.lowercased()
                    else { throw ClaimReviewError.changed }
                    let decoded = try ClaimPacket.decodedImage(data)
                    try image(decoded, on: sheet, title: words[.photo], caption: proof.caption)
                case .paper(let selection, let ordinal):
                    if current?.0 != selection.paper {
                        current = (
                            selection.paper, try ClaimPacket.open(selection.paper, bytes: document(selection.paper.id))
                        )
                    }
                    guard let source = current?.1 else { throw ClaimReviewError.unreadable }
                    let caption = words[.pageName] + " \(selection.number) / \(selection.paper.pageCount)"
                    try image(
                        ClaimPacket.pageImage(selection, source: source), on: sheet,
                        title: words[.paperName] + " \(ordinal)", caption: caption)
                }
                sheet.rule(731)
                if copy.practice { sheet.label(words[.practice], 48, 751, 10, bold: true) }
                sheet.label(words[.pageName] + " \(number) / \(pages.count)", 564, 751, 10, right: true)
            }
        }
        try Task.checkCancellation()
        guard let pdf = PDFDocument(data: bytes), pdf.pageCount == pages.count else {
            throw ClaimReviewError.unreadable
        }
        return bytes
    }
    private static func paginate(_ copy: LossCopy) throws -> [Page] {
        let parts = copy.text.components(separatedBy: "\n\n")
        guard parts.count >= 6 else { throw ClaimReviewError.unreadable }
        var output = [Page]()
        var blocks = [Block]()
        var used: CGFloat = 0
        // Keep the total and request for a receipt together. The greeting
        // and shipment identifiers always fit on the first page.
        let grouped = Array(parts.dropLast(2)) + [parts.suffix(2).joined(separator: "\n")]
        let limit: CGFloat = 668
        for (index, part) in grouped.enumerated() {
            try Task.checkCancellation()
            let isTotal = index == grouped.count - 1
            var rows = [CTLine]()
            for (i, row) in part.components(separatedBy: "\n").enumerated() {
                let bold = index == 0 || (index >= 3 && i == 0)
                let lines = try LetterPaper.wrap(row, width: 510, size: bold ? 12.5 : 11.5, bold: bold)
                for line in lines { try verify(line) }
                rows += lines
            }
            let block = Block(rows: rows, divider: isTotal || index >= 3)
            guard block.height <= limit else { throw ClaimReviewError.tooLong }
            if used + block.height > limit {
                output.append(.text(blocks))
                blocks = []
                used = 0
            }
            blocks.append(block)
            used += block.height
        }
        if !blocks.isEmpty { output.append(.text(blocks)) }
        return output
    }

    // A missing glyph, even for a single character, can change the
    // meaning of a name or an amount. Keep the UTF-8 text option intact.
    private static func verify(_ line: CTLine) throws {
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun], !runs.isEmpty else { throw ClaimReviewError.unreadable }
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            if count == 0 { continue }
            var glyphs = [CGGlyph](repeating: 0, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            if glyphs.contains(0) { throw ClaimReviewError.unreadable }
        }
    }
    private static func draw(_ blocks: [Block], on sheet: LetterPaper) {
        var y: CGFloat = 48
        for block in blocks {
            if block.divider {
                sheet.rule(y)
                y += 5
            }
            y += 13
            for row in block.rows {
                sheet.line(row, 49, y)
                y += 18
            }
            y -= 1
        }
    }
    private static func image(_ source: CGImage, on sheet: LetterPaper, title: String, caption: String) throws {
        sheet.label(title, 48, 57, 16, bold: true, green: true)
        sheet.label(caption, 48, 78, 11.5)
        sheet.rule(91, strong: true)
        let w = source.width
        let h = source.height
        guard w > 0, h > 0, w <= 2000, h <= 2000, let rgb = CGColorSpace(name: CGColorSpace.sRGB),
            let cg = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: rgb,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw ClaimReviewError.unreadable }
        let rect = CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h))
        cg.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        cg.fill(rect)
        cg.draw(source, in: rect)
        guard let pixels = cg.makeImage() else { throw ClaimReviewError.unreadable }
        let scale = min(516 / rect.width, 610 / rect.height)
        let size = CGSize(width: rect.width * scale, height: rect.height * scale)
        let target = CGRect(
            x: (612 - size.width) * 0.5, y: 76 + (610 - size.height) * 0.5, width: size.width, height: size.height)
        sheet.cg.draw(pixels, in: target)
    }
}
