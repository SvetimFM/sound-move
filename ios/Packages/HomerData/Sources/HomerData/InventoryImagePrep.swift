import CoreGraphics
import Foundation
import HomerContracts
import ImageIO
import UniformTypeIdentifiers

/// Turns a capture's already-decrypted plaintext bytes into one `InventoryFromCaptureImage` for
/// the `inventory_from_capture` request (docs/briefs/phase-1c-inventory-review.md deliverable 1):
/// JPEG, at most 1568px on the long edge, **with orientation baked into the pixels**. This is
/// deliberately the opposite choice from `CaptureImagePipeline.process`, which keeps only an
/// orientation *tag* and leaves the pixels themselves unrotated - that is correct for what the
/// household record stores (a tag survives a second decode later, on this or any other device),
/// but wrong for what the gateway receives: "the gateway strips all metadata, orientation
/// included" (this phase's brief), so a tag-only image would arrive the wrong way up with
/// nothing left to say otherwise. `kCGImageSourceCreateThumbnailWithTransform: true` below is
/// what bakes the rotation into the resampled pixels instead of just re-attaching the tag.
///
/// Pure and synchronous, like `CaptureImagePipeline` - no I/O beyond decoding the bytes it is
/// given. Callers run it off the main actor.
public enum InventoryImagePrep {
    /// `InventoryFromCaptureImage.widthPx`/`heightPx`'s own schema maximum.
    public static let maxDimensionPixels = 1568

    public enum Error: Swift.Error, Equatable, Sendable {
        case unreadableImage
        case downsampleFailed
        case encodeFailed
    }

    /// `index` must be this image's position (0-based) among every image this request sends -
    /// the caller's responsibility, since this type has no view of the other images going in the
    /// same request.
    public static func prepare(plaintext: Data, index: Int) throws -> InventoryFromCaptureImage {
        let resampled = try resampleAndEncodeBase64JPEG(plaintext: plaintext)
        return InventoryFromCaptureImage(
            index: index, mediaType: .imageJpeg, data: resampled.base64, widthPx: resampled.widthPx, heightPx: resampled.heightPx,
        )
    }

    /// Core 1 (docs/briefs/core-1-guided-walkthrough.md W2 "Keyframes": "Reuse `InventoryImagePrep`
    /// (JPEG <= 1568px, orientation baked in, metadata stripped)"): the same downsample/
    /// orientation-bake/compress pipeline `prepare(plaintext:index:)` uses for a photo, for a
    /// walkthrough keyframe instead - which has no request-relative `index` yet (that's assigned
    /// only once `WalkthroughSessionEngine.beginStep` actually sends a step) and isn't wrapped in
    /// the photo flow's own `InventoryFromCaptureImage` contract type, since `walkthrough_step`'s
    /// own `WalkthroughFrame` mirror (`WalkthroughStep.Frame` in HomerDomain) has a different,
    /// smaller shape (just `index`/`mediaType`/`data`/`respondingToGuidanceId`).
    public static func prepareWalkthroughFrameBase64(plaintext: Data) throws -> String {
        try resampleAndEncodeBase64JPEG(plaintext: plaintext).base64
    }

    /// The shared resample-and-encode step both public entry points above build on.
    static func resampleAndEncodeBase64JPEG(plaintext: Data) throws -> (base64: String, widthPx: Int, heightPx: Int) {
        guard let source = CGImageSourceCreateWithData(plaintext as CFData, nil) else {
            throw Error.unreadableImage
        }

        // Unlike `CaptureImagePipeline`, this requests the transform so the orientation tag (if
        // any) is baked into the resampled pixels rather than kept as metadata - see this type's
        // own doc comment for why. `kCGImageSourceCreateThumbnailFromImageAlways` still forces a
        // real resample rather than handing back a possibly-oversized embedded thumbnail.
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
        return (base64: jpegData.base64EncodedString(), widthPx: thumbnail.width, heightPx: thumbnail.height)
    }

    /// Fix round 1 item 9: the JPEG quality `encodeJPEG` asks for. Unset (the previous behavior)
    /// left `CGImageDestination` at its own default, effectively lossless - fine for a smooth
    /// photo, but a high-frequency/noisy 1568px image at that quality can land close to or over
    /// the gateway's 4 MiB per-image cap (services/gateway/src/app.ts's
    /// `DEFAULT_MAX_INVENTORY_IMAGE_BYTES`), since quantizing high-frequency detail is exactly
    /// what a lossy quality setting below 1.0 buys back. 0.8 is still visually clean (there is no
    /// quality bar here beyond "the model can recognize the items in it") and gives real, reliable
    /// headroom under the cap.
    static let jpegCompressionQuality: CGFloat = 0.8

    /// Always JPEG (schemas/ai/InventoryFromCaptureImage.schema.json: "the provider's vision
    /// input does not take HEIC"), with **no metadata at all** - not even the orientation tag,
    /// since the pixels are already rotated and the gateway would strip it regardless. The only
    /// property passed is the lossy compression quality itself; everything else about the
    /// properties dictionary staying otherwise empty (rather than omitting it) is deliberate: it
    /// guarantees the encoder has nothing else to write, the same defense `CaptureImagePipeline`
    /// applies to its own, different metadata policy.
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

/// Fix round 1 item 5 (security hardening): `GatewayClient.inventoryFromCapture` takes this
/// type, not a plain `InventoryFromCaptureInput`, and the only way to produce one is
/// `InventoryImagePrep.prepareInput` below - mirroring `RedactedDocumentText`'s own doc comment
/// ("the only way to produce one is `ClassERedaction.redact(_:)`, so a caller physically cannot
/// reach this protocol without having redacted first"). Before this type existed,
/// `InventoryFromCaptureInput`'s `images` could in principle be assembled by hand from any
/// base64 JPEG - skipping the resize/orientation-bake/compress this image actually needs before
/// it's fit to send - since nothing but convention required going through `prepare` first.
public struct PreparedInventoryInput: Sendable {
    public let value: InventoryFromCaptureInput

    fileprivate init(_ value: InventoryFromCaptureInput) {
        self.value = value
    }
}

extension InventoryImagePrep {
    /// The sole producer of `PreparedInventoryInput` - every image is prepared from its raw,
    /// still-encrypted-at-rest plaintext bytes (never from an already-built
    /// `InventoryFromCaptureImage`, which would reopen the gap `PreparedInventoryInput` closes),
    /// in the same order as `plaintextImages`.
    public static func prepareInput(roomKind: RoomKind, plaintextImages: [Data], roomPlanSummary: RoomPlanSummary?) throws -> PreparedInventoryInput {
        let images = try plaintextImages.enumerated().map { index, plaintext in try prepare(plaintext: plaintext, index: index) }
        return PreparedInventoryInput(InventoryFromCaptureInput(roomKind: roomKind, images: images, roomPlanSummary: roomPlanSummary))
    }
}
