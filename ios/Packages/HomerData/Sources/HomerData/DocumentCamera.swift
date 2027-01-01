import CoreGraphics
import Foundation
import ImageIO
import Synchronization

/// VisionKit owns the document title and the full set of originals. It can
/// supply a single image to the app at a time. Do not retain UI images or
/// a scanner controller in a move, a PDF preview or a recognized row.
public struct DocumentCameraPicture: Sendable {
    let image: CGImage
    let orientation: CGImagePropertyOrientation

    public init(_ image: CGImage, orientation: CGImagePropertyOrientation) {
        self.image = image
        self.orientation = orientation
    }

    /// The image's pixels do not include UIImage's display orientation.
    /// Map the unit square in Quartz coordinates, then fit the paper edge.
    /// Only the new pixels survive this step, including for upright scans.
    func upright() throws -> CGImage {
        let w = image.width, h = image.height
        guard (1...80_000).contains(w), (1...80_000).contains(h), w * h <= 120_000_000 else {
            throw PaperScan.Failure.tooLarge
        }
        guard ReadableThumbnail.accepts(image, limit: 80_000) else { throw PaperScan.Failure.unreadable }
        let matrix: CGAffineTransform
        switch orientation {
        case .up: matrix = .identity
        case .upMirrored: matrix = .init(a: -1, b: 0, c: 0, d: 1, tx: 1, ty: 0)
        case .down: matrix = .init(a: -1, b: 0, c: 0, d: -1, tx: 1, ty: 1)
        case .downMirrored: matrix = .init(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 1)
        case .leftMirrored: matrix = .init(a: 0, b: -1, c: -1, d: 0, tx: 1, ty: 1)
        case .right: matrix = .init(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 1)
        case .rightMirrored: matrix = .init(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        case .left: matrix = .init(a: 0, b: 1, c: -1, d: 0, tx: 1, ty: 0)
        @unknown default: throw PaperScan.Failure.unreadable
        }
        let fit = min(1, Double(PaperScan.edge) / Double(max(w, h)))
        let width = max(1, Int((Double(matrix.a == 0 ? h : w) * fit).rounded()))
        let height = max(1, Int((Double(matrix.a == 0 ? w : h) * fit).rounded()))
        guard let canvas = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw PaperScan.Failure.unreadable }
        canvas.setFillColor(CGColor(gray: 1, alpha: 1))
        canvas.fill(CGRect(x: 0, y: 0, width: width, height: height))
        canvas.interpolationQuality = .high
        canvas.scaleBy(x: CGFloat(width), y: CGFloat(height))
        canvas.concatenate(matrix)
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let upright = canvas.makeImage(), ReadableThumbnail.accepts(upright, limit: PaperScan.edge) else {
            throw PaperScan.Failure.unreadable
        }
        return upright
    }
}

/// The camera is dismissed by the caller for all outcomes. An old dismissal,
/// error or extra finish callback must never start another import.
public final class DocumentCameraDelivery: Sendable {
    private let open = Mutex(true)
    public init() {}

    public func take() -> Bool {
        open.withLock { remaining in
            defer { remaining = false }
            return remaining
        }
    }

    public func stop() { open.withLock { $0 = false } }
}

public enum DocumentCameraIssue: Error, Equatable, LocalizedError, Sendable {
    case unavailable, denied, restricted, interrupted, onePage, missing, remaining(Int)

    public var errorDescription: String? {
        switch self {
        case .unavailable: "The document scanner isn’t available here. Use a regular photo or a downloaded picture."
        case .denied: "Camera access is off. You can allow access in Settings or choose a downloaded picture."
        case .restricted: "Camera access is restricted. Choose a downloaded picture."
        case .interrupted: "The scan stopped. Try again or choose a downloaded picture."
        case .onePage: "This list needs one page at a time. Scan just one printed column. No pages were added."
        case .missing: "Couldn’t open the scanned pages. No pages were added. Try again or use a photo."
        case .remaining(let slots):
            slots == 1
                ? "Only one page fits. No pages were added. Scan one page or finish this copy first."
                : "Only \(slots) more pages fit. No pages were added. Scan fewer or finish this copy first."
        }
    }
}

/// The source belongs to the UI actor. Only the bounded conversion of one
/// picture runs off the actor. The batch is delivered whole, in page order.
@MainActor public struct DocumentCameraBatch {
    private let count: Int
    private let source: @MainActor (Int) throws -> DocumentCameraPicture

    public init(count: Int, source: @escaping @MainActor (Int) throws -> DocumentCameraPicture) {
        self.count = count
        self.source = source
    }

    private func image(_ index: Int) throws -> DocumentCameraPicture {
        try Task.checkCancellation()
        guard index >= 0, index < count else { throw DocumentCameraIssue.missing }
        do { return try autoreleasepool { try source(index) } }
        catch is CancellationError { throw CancellationError() }
        catch { throw DocumentCameraIssue.missing }
    }

    public func inventory() async throws -> PrintedPage {
        try Task.checkCancellation()
        guard count > 0 else { throw DocumentCameraIssue.missing }
        guard count == 1 else { throw DocumentCameraIssue.onePage }
        return try await PrintedPage.fromScanner(image(0))
    }

    public func paperwork(remaining: Int) async throws -> [PaperScan.Page] {
        try Task.checkCancellation()
        guard count > 0 else { throw DocumentCameraIssue.missing }
        guard (1...PaperScan.maximum).contains(remaining) else { throw PaperScan.Failure.tooMany }
        guard count <= remaining else { throw DocumentCameraIssue.remaining(remaining) }
        var pending = PaperScan()
        for index in 0..<count {
            let page = try await PaperScan.prepare(image(index))
            try Task.checkCancellation()
            try pending.add(page)
        }
        return pending.pages
    }
}
