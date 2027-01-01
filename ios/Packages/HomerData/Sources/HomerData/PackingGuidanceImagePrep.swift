import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import ImageIO
import UniformTypeIdentifiers

/// Turns a photo's already-decrypted plaintext bytes into one `PackingGuidanceImage` for the
/// packing_guidance request (docs/briefs/core-2-3-packing.md Core 3: "optionally one photo
/// prepared like inventory photos"). Identical treatment to `InventoryImagePrep.prepare` - JPEG,
/// at most 1568px on the long edge, orientation baked into the pixels, no metadata - just for a
/// single photo with no `index` field (packing_guidance sends at most one, unlike
/// inventory_from_capture's up to ten). See `InventoryImagePrep`'s own doc comment for why the
/// orientation is baked into the pixels rather than kept as a tag.
public enum PackingGuidanceImagePrep {
    public static let maxDimensionPixels = InventoryImagePrep.maxDimensionPixels

    public enum Error: Swift.Error, Equatable, Sendable {
        case unreadableImage
        case downsampleFailed
        case encodeFailed
    }

    public static func prepare(plaintext: Data) throws -> PackingGuidanceImage {
        guard let source = CGImageSourceCreateWithData(plaintext as CFData, nil) else {
            throw Error.unreadableImage
        }

        let options =
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDimensionPixels,
            ] as [CFString: Any]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              ReadableThumbnail.accepts(thumbnail, limit: maxDimensionPixels) else {
            throw Error.downsampleFailed
        }

        let jpegData = try encodeJPEG(thumbnail)
        let base64 = jpegData.base64EncodedString()
        return PackingGuidanceImage(mediaType: .imageJpeg, data: base64, widthPx: thumbnail.width, heightPx: thumbnail.height)
    }

    /// Same quality choice as `InventoryImagePrep.jpegCompressionQuality`, for the same reason:
    /// visually clean, with headroom under the gateway's per-photo byte cap.
    private static let jpegCompressionQuality: CGFloat = 0.8

    private static func encodeJPEG(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Error.encodeFailed
        }
        let properties = [kCGImageDestinationLossyCompressionQuality: jpegCompressionQuality] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else {
            throw Error.encodeFailed
        }
        return data as Data
    }
}

/// Mirrors `PreparedInventoryInput`'s own doc comment: `GatewayClient.packingGuidance` takes this
/// type, not a plain `PackingGuidanceInput`, and the only way to produce one is
/// `PackingGuidanceImagePrep.prepareInput` below - so a caller physically cannot skip the
/// resize/orientation-bake/compress step for a photo by assembling the input by hand.
public struct PreparedPackingGuidanceInput: Sendable {
    public let value: PackingGuidanceInput

    /// Only a reviewed, text-only request can be tied to a live permission.
    /// The older photo preparation helper remains unbound.
    let reviewID: UUID?
    public init(_ request: PackingAdviceRequest) {
        value = request.value
        reviewID = request.id
    }
    fileprivate init(_ value: PackingGuidanceInput) {
        reviewID = nil
        self.value = value
    }
}

extension PackingGuidanceImagePrep {
    /// The sole producer of `PreparedPackingGuidanceInput`. `plaintextPhoto` is the still-
    /// encrypted-at-rest capture's decrypted bytes, or `nil` when this item has no photo attached
    /// - `item.photo` is built from whichever applies, never assembled from an already-built
    /// `PackingGuidanceImage`.
    public static func prepareInput(
        item: PackingGuidanceItem, roomKind: RoomKind, whoPacks: PackingGuidanceInputWhoPacks,
        moveDateWindow: DateWindow?, plaintextPhoto: Data?,
    ) throws -> PreparedPackingGuidanceInput {
        let photo = try plaintextPhoto.map { try prepare(plaintext: $0) }
        let preparedItem = PackingGuidanceItem(
            label: item.label, category: item.category, quantity: item.quantity, quantityIsEstimate: item.quantityIsEstimate, fragile: item.fragile,
            disassemblyNotes: item.disassemblyNotes, dimensionRange: item.dimensionRange, volume: item.volume,
            weight: item.weight, photo: photo,
        )
        let input = PackingGuidanceInput(item: preparedItem, roomKind: roomKind, whoPacks: whoPacks, moveDateWindow: moveDateWindow)
        return PreparedPackingGuidanceInput(input)
    }
}
