import CoreGraphics
import Foundation
import HomerDomain
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// A temporary copy of paper at the truck. Unlike an inventory photo, a
/// document can belong to a move with no rooms. No source metadata or path
/// is copied, and no document event is created until the user saves.
public struct PaperScan: Sendable {
    public static let maximum = 8
    static let inputLimit = 40_000_000
    static let edge = 2500
    public struct Page: Identifiable, Sendable {
        public let id = UUID()
        public let image: Data
        public fileprivate(set) var quarterTurns: Int = 0
        fileprivate init(image: Data) { self.image = image }
    }
    public private(set) var pages: [Page] = []
    public init() {}

    public enum Failure: Error, Equatable, LocalizedError {
        case tooMany, unreadable, tooLarge, empty
        public var errorDescription: String? {
            switch self {
            case .tooMany: "This copy can hold up to eight pages. Save these pages before making another copy."
            case .unreadable: "Couldn’t read this page. Take a clear, well-lit photo or select another image."
            case .tooLarge: "This copy is too large. Try fewer pages or a smaller image."
            case .empty: "Add a page before continuing."
            }
        }
    }

    public static func pageCount(_ bytes: Data) throws -> Int {
        guard !DocumentSizeLimit.exceedsPDF(bytes.count),
              let file = PDFDocument(data: bytes), !file.isLocked, (1...Self.maximum).contains(file.pageCount)
        else { throw Failure.unreadable }
        return file.pageCount
    }

    @concurrent public static func prepare(_ bytes: Data) async throws -> Page {
        try Task.checkCancellation()
        guard bytes.count <= inputLimit else { throw Failure.tooLarge }
        guard let image = try? ReadableThumbnail.decodedImage(bytes, limit: edge) else { throw Failure.unreadable }
        return try encode(image)
    }

    @concurrent static func prepare(_ picture: DocumentCameraPicture) async throws -> Page {
        try Task.checkCancellation()
        return try autoreleasepool { try encode(picture.upright()) }
    }

    private static func encode(_ image: CGImage) throws -> Page {
        try Task.checkCancellation()
        guard ReadableThumbnail.accepts(image, limit: edge) else { throw Failure.unreadable }
        let data = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Failure.unreadable
        }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(output), data.length > 0 else { throw Failure.unreadable }
        try Task.checkCancellation()
        return Page(image: data as Data)
    }

    public mutating func add(_ page: Page) throws {
        guard pages.count < Self.maximum else { throw Failure.tooMany }
        guard !pages.contains(where: { $0.id == page.id }) else { return }
        guard pages.reduce(page.image.count, { $0 + $1.image.count }) <= 32_000_000 else { throw Failure.tooLarge }
        pages.append(page)
    }
    /// Publish a complete scan in one edit. Previously checked pages stay
    /// untouched even if the final new page is a duplicate or too large.
    public mutating func appendBatch(_ batch: [Page]) throws {
        guard !batch.isEmpty else { throw Failure.empty }
        guard batch.count <= Self.maximum - pages.count else { throw Failure.tooMany }
        var candidate = self
        for page in batch {
            guard !candidate.pages.contains(where: { $0.id == page.id }) else { throw Failure.unreadable }
            try candidate.add(page)
        }
        self = candidate
    }

    public mutating func rotate(_ id: UUID) {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[index].quarterTurns = (pages[index].quarterTurns + 1) % 4
    }
    public mutating func remove(_ id: UUID) { pages.removeAll { $0.id == id } }
    public mutating func moveEarlier(_ id: UUID) {
        guard let i = pages.firstIndex(where: { $0.id == id }), i > 0 else { return }
        pages.swapAt(i, i - 1)
    }

    /// Render the actual PDF bytes that the resident is about to keep.
    /// This internal path is only for a PDF just produced by this editor.
    @concurrent static func preview(_ bytes: Data, number: Int, total: Int) async throws -> CGImage {
        try Task.checkCancellation()
        guard (1...maximum).contains(total), (1...total).contains(number),
              !DocumentSizeLimit.exceedsPDF(bytes.count),
              let source = CGDataProvider(data: bytes as CFData),
              let document = CGPDFDocument(source), document.numberOfPages == total,
              let page = document.page(at: number),
              let canvas = CGContext(data: nil, width: 1224, height: 1584, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failure.unreadable }
        canvas.scaleBy(x: 2, y: 2)
        canvas.setFillColor(CGColor(gray: 1, alpha: 1))
        canvas.fill(CGRect(x: 0, y: 0, width: 612, height: 792))
        canvas.drawPDFPage(page)
        try Task.checkCancellation()
        guard let picture = canvas.makeImage(), ReadableThumbnail.accepts(picture, limit: 1584) else {
            throw Failure.unreadable
        }
        return picture
    }

    @concurrent public func pdf() async throws -> Data {
        guard !pages.isEmpty else { throw Failure.empty }
        let storage = NSMutableData()
        var bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: storage),
              let context = CGContext(consumer: consumer, mediaBox: &bounds, nil) else { throw Failure.unreadable }
        for page in pages {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let provider = CGDataProvider(data: page.image as CFData),
                      let image = CGImage(jpegDataProviderSource: provider, decode: nil,
                                          shouldInterpolate: true, intent: .defaultIntent)
                else { throw Failure.unreadable }
                context.beginPDFPage(nil)
                context.saveGState()
                let width = CGFloat(image.width), height = CGFloat(image.height)
                let sideways = page.quarterTurns % 2 == 1
                let scale = min((bounds.width - 24) / (sideways ? height : width),
                                (bounds.height - 24) / (sideways ? width : height))
                context.translateBy(x: bounds.midX, y: bounds.midY)
                context.rotate(by: -CGFloat(page.quarterTurns) * .pi / 2)
                context.scaleBy(x: scale, y: scale)
                context.draw(image, in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
                context.restoreGState()
                context.endPDFPage()
            }
        }
        context.closePDF()
        guard !DocumentSizeLimit.exceedsPDF(storage.length) else { throw Failure.tooLarge }
        guard let source = PDFDocument(data: storage as Data), source.pageCount == pages.count else { throw Failure.unreadable }
        try Task.checkCancellation()
        return storage as Data
    }
}
