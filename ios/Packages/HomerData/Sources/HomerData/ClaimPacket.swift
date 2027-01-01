import CoreGraphics
import Foundation
import HomerDomain
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// All plaintext stays in memory until the resident chooses a share destination.
/// Re-open and verify each included source. Copy page pixels, never the underlying
/// PDF object tree, which may carry adjacent pages, hidden text, forms or actions.
public enum ClaimPacket {
    private static let pageSize = TextPDFRenderer.defaultPageSize
    private static let maxBytes = 40_000_000

    @concurrent public static func prepare(_ copy: ClaimCopy, household: UUID, captures: CaptureBlobStore,
                                           documents: DocumentBlobStore) async throws -> Data {
        try render(copy, photo: { try? captures.decryptedImageData(householdId: household, captureId: $0) },
                   document: { try? documents.decryptedData(householdId: household, documentId: $0) })
    }

    @concurrent public static func preview(_ page: ClaimPage, household: UUID, documents: DocumentBlobStore) async throws -> Data {
        try Task.checkCancellation()
        let data = try? documents.decryptedData(householdId: household, documentId: page.paper.id)
        let source = try open(page.paper, bytes: data)
        return try paperExhibit(page, source: source)
    }

    /// Easy to exercise with synthetic files. Even a correct digest of another
    /// file under the same ID cannot authorize a replacement during review.
    public static func render(_ copy: ClaimCopy, photo: (UUID) -> Data?, document: (UUID) -> Data?) throws -> Data {
        let pdf = try body(copy.pdfText, photos: copy.photos, load: photo)
        guard copy.pages.count <= ClaimSelection.maxPages else { throw ClaimReviewError.tooLong }
        var active: (ClaimPaper, PDFDocument)?
        var size = 0
        for page in copy.pages {
            try Task.checkCancellation()
            if active?.0 != page.paper {
                active = (page.paper, try open(page.paper, bytes: document(page.paper.id)))
            }
            guard let source = active?.1 else { throw ClaimReviewError.unreadable }
            let bytes = try autoreleasepool { try paperExhibit(page, source: source) }
            size += bytes.count
            guard size <= maxBytes else { throw ClaimReviewError.tooLong }
            try append(bytes, to: pdf)
        }
        try Task.checkCancellation()
        guard let bytes = pdf.dataRepresentation(), !bytes.isEmpty else { throw ClaimReviewError.unreadable }
        guard bytes.count <= maxBytes else { throw ClaimReviewError.tooLong }
        return bytes
    }

    /// Uses the very same conversion as the final copy. No original page content
    /// can be navigated from this single-page preview.
    static func preview(_ page: ClaimPage, bytes: Data) throws -> Data {
        try paperExhibit(page, source: open(page.paper, bytes: bytes))
    }

    static func open(_ paper: ClaimPaper, bytes: Data?) throws -> PDFDocument {
        guard let bytes, !bytes.isEmpty else { throw ClaimReviewError.unreadable }
        guard !DocumentInbox.exceedsMaxFileSize(byteCount: bytes.count),
              DocumentBlobStore.sha256Hex(bytes) == paper.sourceSHA256.lowercased() else { throw ClaimReviewError.changed }
        guard let file = PDFDocument(data: bytes), !file.isLocked, file.pageCount == paper.pageCount,
              file.allowsCopying else { throw ClaimReviewError.invalidPage }
        return file
    }

    private static func paperExhibit(_ selection: ClaimPage, source: PDFDocument) throws -> Data {
        let image = try pageImage(selection, source: source)
        return try exhibit(title: "Document page · visual copy", caption: selection.caption, image: image)
    }

    static func pageImage(_ selection: ClaimPage, source: PDFDocument) throws -> CGImage {
        guard selection.number > 0, selection.number <= source.pageCount,
              let page = source.page(at: selection.number - 1) else { throw ClaimReviewError.invalidPage }
        var text = page.string ?? ""
        for annotation in page.annotations {
            if let note = annotation.contents { text += "\n" + note }
            if let value = annotation.widgetStringValue { text += "\n" + value }
            guard text.utf8.count <= 400_000 else { throw ClaimReviewError.tooLong }
        }
        guard text.utf8.count <= 400_000 else { throw ClaimReviewError.tooLong }
        text = text.precomposedStringWithCompatibilityMapping
        guard ClassERedaction.redactClassE(text) == text else { throw ClaimReviewError.privateContent }
        // Page drawing respects rotation and clips to the selected box.
        // Use an opaque bitmap with a bounded pixel count for odd or very large media.
        let rect = page.bounds(for: .cropBox).standardized
        guard rect.width.isFinite, rect.height.isFinite, rect.minX.isFinite, rect.minY.isFinite,
              (1...20_000).contains(rect.width), (1...20_000).contains(rect.height) else {
            throw ClaimReviewError.invalidPage
        }
        let quarterTurn = abs(page.rotation % 180) == 90
        let width = quarterTurn ? rect.height : rect.width
        let height = quarterTurn ? rect.width : rect.height
        let scale = min(2000 / max(width, height), 4)
        let w = Int(ceil(width * scale)), h = Int(ceil(height * scale))
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                  bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw ClaimReviewError.invalidPage }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h)))
        context.scaleBy(x: scale, y: scale)
        page.displaysAnnotations = true
        page.draw(with: .cropBox, to: context)
        guard let image = context.makeImage() else { throw ClaimReviewError.invalidPage }
        return image
    }

    /// Backwards-compatible photo-only presentation for existing callers.
    public static func render(text: String, selected: [ProofPhoto], load: (UUID) -> Data?) throws -> Data {
        do {
            guard let data = try body(text, photos: selected, load: load).dataRepresentation() else {
                throw MoveInputError.invalid
            }
            return data
        } catch is ClaimReviewError { throw MoveInputError.reference }
    }

    private static func body(_ text: String, photos: [ProofPhoto], load: (UUID) -> Data?) throws -> PDFDocument {
        guard !text.isEmpty, text.utf8.count <= 60_000, photos.count <= ClaimSelection.maxPhotos,
              Set(photos.map(\.id)).count == photos.count else { throw MoveInputError.invalid }
        let rendered = TextPDFRenderer.render(title: "", bodyText: ClassERedaction.redactClassE(text))
        guard let pdf = PDFDocument(data: rendered), pdf.pageCount > 0 else { throw MoveInputError.invalid }
        for proof in photos {
            try Task.checkCancellation()
            guard let bytes = load(proof.id) else { throw ClaimReviewError.unreadable }
            guard DocumentBlobStore.sha256Hex(bytes) == proof.capture.sha256.lowercased() else { throw ClaimReviewError.changed }
            let page = try autoreleasepool {
                let image = try decodedImage(bytes)
                return try exhibit(title: "Photo exhibit", caption: proof.caption, image: image)
            }
            try append(page, to: pdf)
        }
        return pdf
    }

    private static func append(_ bytes: Data, to pdf: PDFDocument) throws {
        guard let one = PDFDocument(data: bytes), one.pageCount == 1, let page = one.page(at: 0) else {
            throw ClaimReviewError.invalidPage
        }
        pdf.insert(page, at: pdf.pageCount)
    }

    static func decodedImage(_ bytes: Data, limit: Int = 2000) throws -> CGImage {
        try ReadableThumbnail.decodedImage(bytes, limit: limit)
    }

    private static func exhibit(title: String, caption: String, image: CGImage) throws -> Data {
        let label = TextPDFRenderer.render(title: title, bodyText: caption)
        guard let header = PDFDocument(data: label), header.pageCount == 1, let page = header.page(at: 0) else {
            throw ClaimReviewError.invalidPage
        }
        var rect = CGRect(origin: .zero, size: pageSize)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &rect, nil) else {
            throw ClaimReviewError.invalidPage
        }
        context.beginPDFPage(nil)
        context.saveGState()
        page.draw(with: .mediaBox, to: context)
        context.restoreGState()
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let scale = min((pageSize.width - 80) / width, 596 / height)
        let target = CGSize(width: width * scale, height: height * scale)
        context.draw(image, in: CGRect(x: (pageSize.width - target.width) / 2,
            y: 40 + (596 - target.height) / 2, width: target.width, height: target.height))
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}
