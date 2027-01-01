import CoreGraphics
import Foundation
import HomerContracts
import ImageIO
import UniformTypeIdentifiers

/// Turns a raw photo (from the camera or the photo library) into what the household record
/// actually stores: downsampled to at most 2048px on the long edge, re-encoded with *only* its
/// orientation tag in its metadata - no GPS, no other EXIF/TIFF data (a photo's location is a
/// home address) - and preferring HEIC, falling back to JPEG wherever HEIC encoding is not
/// available (docs/briefs/phase-1c-capture-and-encrypted-blobs.md).
///
/// Pure and synchronous: no I/O beyond decoding the bytes it is given. Callers (`AppEnvironment`)
/// run it off the main actor; it never touches the Keychain, a file or the network.
public enum CaptureImagePipeline {
    public static let maxDimensionPixels = 2048

    public struct ProcessedImage: Sendable {
        public let imageData: Data
        public let mediaType: CaptureAddedMediaType
        public let widthPx: Int
        public let heightPx: Int
    }

    public enum Error: Swift.Error, Equatable, Sendable {
        case unreadableImage
        case downsampleFailed
        case encodeFailed
    }

    public static func process(_ data: Data) throws -> ProcessedImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw Error.unreadableImage
        }
        return try process(source)
    }

    static func process(_ source: CGImageSource, preferHEIC: Bool = true) throws -> ProcessedImage {
        let orientation = orientationTag(from: source)

        // The two options Apple's downsampling guidance recommends: always resample (don't just
        // hand back a possibly-oversized embedded thumbnail) and cap the long edge. Deliberately
        // *not* requesting `kCGImageSourceCreateThumbnailWithTransform`: baking the transform in
        // would normalize pixels to "up" and drop the orientation tag entirely, whereas the goal
        // here is the opposite - strip everything else and keep only that one tag, re-attached
        // explicitly below.
        let options =
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDimensionPixels,
            ] as [CFString: Any]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              ReadableThumbnail.accepts(thumbnail, limit: maxDimensionPixels) else {
            throw Error.downsampleFailed
        }

        let (imageData, mediaType) = try encode(thumbnail, orientation: orientation, preferHEIC: preferHEIC)
        return ProcessedImage(imageData: imageData, mediaType: mediaType, widthPx: thumbnail.width, heightPx: thumbnail.height)
    }

    private static func orientationTag(from source: CGImageSource) -> UInt32 {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let raw = properties[kCGImagePropertyOrientation] as? UInt32
        else {
            return 1  // CGImagePropertyOrientation.up - the default when no tag is present.
        }
        return raw
    }

    /// Encodes `image` with HEIC when this system can, JPEG otherwise ("HEIC when available
    /// (JPEG fallback)"), and with *only* `kCGImagePropertyOrientation` as metadata either way:
    /// no GPS dictionary, no TIFF/EXIF dictionary, nothing else is ever passed to the encoder, so
    /// there is nothing else for it to write.
    private static func encode(_ image: CGImage, orientation: UInt32, preferHEIC: Bool) throws -> (Data, CaptureAddedMediaType) {
        let properties: [CFString: Any] = [kCGImagePropertyOrientation: orientation]
        if preferHEIC, let heic = try? encode(image, typeIdentifier: UTType.heic.identifier, properties: properties) {
            return (heic, .heic)
        }
        let jpeg = try encode(image, typeIdentifier: UTType.jpeg.identifier, properties: properties)
        return (jpeg, .jpeg)
    }

    private static func encode(_ image: CGImage, typeIdentifier: String, properties: [CFString: Any]) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, typeIdentifier as CFString, 1, nil) else {
            throw Error.encodeFailed
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw Error.encodeFailed
        }
        return data as Data
    }
}
