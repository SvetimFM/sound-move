import CoreGraphics
import Foundation
import HomerDomain
import ImageIO

/// A deferred ImageIO provider can supply a CGImage with the right
/// dimensions but no pixels. Confirm that a bounded thumbnail draws.
/// The copy blend mode also checks fully transparent images.
enum ReadableThumbnail {
    static func decodedImage(_ bytes: Data, limit: Int = 2000) throws -> CGImage {
        guard !bytes.isEmpty, bytes.count <= 40_000_000,
              let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...80_000).contains(width), (1...80_000).contains(height),
              width * height <= 120_000_000,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: limit
              ] as CFDictionary), ReadableThumbnail.accepts(image, limit: limit)
        else { throw ClaimReviewError.unreadable }
        return image
    }

    static func accepts(_ image: CGImage, limit: Int) -> Bool {
        guard limit > 0, image.width > 0, image.width <= limit,
              image.height > 0, image.height <= limit,
              let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let buffer = context.data
        else { return false }
        context.setBlendMode(.copy)
        context.interpolationQuality = .none
        func writes(over value: UInt32) -> Bool {
            buffer.storeBytes(of: value, as: UInt32.self)
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            context.flush()
            return buffer.load(as: UInt32.self) != value
        }
        // A pixel might equal one sentinel. It cannot equal both.
        return writes(over: 0) || writes(over: .max)
    }
}
