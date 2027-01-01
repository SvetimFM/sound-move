import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import ImageIO
import UniformTypeIdentifiers

public enum PhotoReviewError: LocalizedError, Equatable, Sendable {
    case stale, local, locked, unreadable, tooLarge, preparation

    public var errorDescription: String? {
        switch self {
        case .stale: "The report or photo changed. Close this comparison and review the current line."
        case .local: "A matching photo isn’t available on this device. Check the original phone or try after sync."
        case .locked: "This phone can’t open the household photos right now. Check your device and sync status."
        case .preparation: "Couldn’t prepare this picture. Choose a smaller image or remove the selection and record a note."
        case .unreadable: "Couldn’t open this photo. Try a downloaded JPEG or PNG copy, or record a note."
        case .tooLarge: "This photo is too large to review. Choose a smaller copy or save a note."
        }
    }
}

/// Always show and sample the same upright image. CGImage may keep a
/// reference to a decoder so bound both inputs and display pixels.
public struct InspectionPhoto: Sendable {
    public let image: CGImage
    static let limit = 1536
    static let inputLimit = 50 * 1024 * 1024

    init(_ bytes: Data) throws {
        try self.init(bytes, maximum: Self.limit)
    }

    private init(_ bytes: Data, maximum: Int) throws {
        let file = try Self.checkedSource(bytes)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maximum,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let upright = CGImageSourceCreateThumbnailAtIndex(file, 0, options as CFDictionary),
            ReadableThumbnail.accepts(upright, limit: maximum)
        else { throw PhotoReviewError.unreadable }
        image = upright
    }

    #if DEBUG && targetEnvironment(simulator)
    public static func rehearsalPreview(_ data: Data) throws -> Self { try Self(data) }
    #endif

    static func checkedSource(_ bytes: Data) throws -> CGImageSource {
        guard bytes.count <= Self.inputLimit else { throw PhotoReviewError.tooLarge }
        guard let file = CGImageSourceCreateWithData(bytes as CFData, nil),
            let type = CGImageSourceGetType(file) as String?,
            [UTType.jpeg.identifier, UTType.heic.identifier, UTType.heif.identifier, UTType.png.identifier].contains(type),
            CGImageSourceGetCount(file) > 0,
            let details = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any],
            let width = details[kCGImagePropertyPixelWidth] as? Int,
            let height = details[kCGImagePropertyPixelHeight] as? Int
        else { throw PhotoReviewError.unreadable }
        guard (1...32_768).contains(width), (1...32_768).contains(height),
            width * height <= 120_000_000
        else { throw PhotoReviewError.tooLarge }
        return file
    }

    static func forGrid(_ data: Data) throws -> Self {
        try Self(data, maximum: 384)
    }

    @concurrent public static func forCounting(_ bytes: Data) async throws -> Self {
        try await PhotoDesk.shared.run { try Self(bytes) }
    }

    /// Keep printed letters readable while retaining the same type,
    /// dimension, source byte and upright-orientation checks.
    static func printedInventory(_ bytes: Data) throws -> CGImage {
        try Self(bytes, maximum: 2500).image
    }

    public func display(_ focus: InspectionFocus) -> CGImage {
        guard focus.zoom != .whole, let rect = focus.crop(width: image.width, height: image.height) else {
            return image
        }
        return image.cropping(to: CGRect(x: rect.left, y: rect.top, width: rect.width, height: rect.height)) ?? image
    }

    /// Only the explicit request to look for areas needs this copy. The
    /// zoom view always renders from the full-color, upright source.
    func samples() throws -> InspectionSamples {
        let n = InspectionSamples.side
        var bytes = [UInt8](repeating: 0, count: n * n)
        try bytes.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
                )
            else { throw PhotoReviewError.unreadable }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        guard let value = InspectionSamples(width: image.width, height: image.height, luma: bytes)
        else { throw PhotoReviewError.unreadable }
        return value
    }
}
