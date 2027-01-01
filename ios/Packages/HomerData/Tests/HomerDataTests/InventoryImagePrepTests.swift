import CoreGraphics
import Foundation
import HomerContracts
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import HomerData

/// A small solid-color test image, matching `CaptureImagePipelineTests`' own helper.
private func makeTestImage(width: Int, height: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

/// A stand-in for what `CaptureBlobStore.decryptedImageData` actually hands back: a photo with
/// GPS, other EXIF and an orientation tag attached (mirroring `CaptureImagePipelineTests`'
/// `encodeWithLocationMetadata`, since this phase's input is exactly that capture pipeline's
/// *output* - which keeps only orientation, never GPS/EXIF - but this test proves
/// `InventoryImagePrep` doesn't depend on that upstream guarantee either).
private func encodeWithMetadata(_ image: CGImage, orientation: UInt32) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    let properties: [CFString: Any] = [
        kCGImagePropertyGPSDictionary: [
            kCGImagePropertyGPSLatitude: 37.7749,
            kCGImagePropertyGPSLatitudeRef: "N",
        ],
        kCGImagePropertyOrientation: orientation,
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "Homer Test Rig"],
    ]
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

private func properties(of data: Data) -> [CFString: Any]? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
}

// --- JPEG output, no metadata ------------------------------------------------------------------

@Test func prepareAlwaysProducesJPEGWithNoMetadataAtAll() throws {
    let input = encodeWithMetadata(makeTestImage(width: 300, height: 200), orientation: 1)
    let image = try InventoryImagePrep.prepare(plaintext: input, index: 0)

    #expect(image.mediaType == .imageJpeg)
    let bytes = try #require(Data(base64Encoded: image.data))
    guard let source = CGImageSourceCreateWithData(bytes as CFData, nil) else {
        Issue.record("output did not decode as an image at all")
        return
    }
    #expect((CGImageSourceGetType(source) as String?) == UTType.jpeg.identifier)

    let outputProperties = properties(of: bytes)
    #expect(outputProperties?[kCGImagePropertyGPSDictionary] == nil)
    let outputTIFF = outputProperties?[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
    #expect(outputTIFF?[kCGImagePropertyTIFFMake] == nil)
    // Unlike `CaptureImagePipeline`, orientation is not kept either - there is nothing left for
    // the gateway to strip, because the pixels are already rotated (see the test below).
    let outputOrientation = (outputProperties?[kCGImagePropertyOrientation] as? UInt32) ?? 1
    #expect(outputOrientation == 1)
}

// --- orientation baked into the pixels ----------------------------------------------------------

/// Orientation 1 ("up") is a no-op: the output dimensions equal the raw buffer's own.
@Test func prepareKeepsDimensionsForUprightOrientation() throws {
    let input = encodeWithMetadata(makeTestImage(width: 300, height: 200), orientation: 1)
    let image = try InventoryImagePrep.prepare(plaintext: input, index: 0)
    #expect(image.widthPx == 300)
    #expect(image.heightPx == 200)
}

/// Orientation 6 ("right") is one of the four 90°/270° orientations, which always swap width and
/// height once actually applied to the pixels - this is what "orientation baked into the pixels"
/// means in practice, and the one thing a metadata-only tag (what `CaptureImagePipeline` keeps)
/// would never do to the raw raster's own reported dimensions.
@Test func prepareSwapsDimensionsForARotatedOrientationProvingThePixelsWereActuallyRotated() throws {
    let input = encodeWithMetadata(makeTestImage(width: 300, height: 200), orientation: 6)
    let image = try InventoryImagePrep.prepare(plaintext: input, index: 0)
    #expect(image.widthPx == 200)
    #expect(image.heightPx == 300)
}

// --- size bounds ---------------------------------------------------------------------------------

@Test func prepareCapsTheLongEdgeAtTheSchemasMaximumAndPreservesAspectRatio() throws {
    let input = encodeWithMetadata(makeTestImage(width: 4000, height: 3000), orientation: 1)
    let image = try InventoryImagePrep.prepare(plaintext: input, index: 0)
    #expect(image.widthPx <= InventoryImagePrep.maxDimensionPixels)
    #expect(image.heightPx <= InventoryImagePrep.maxDimensionPixels)
    #expect(max(image.widthPx, image.heightPx) == InventoryImagePrep.maxDimensionPixels)
    #expect(image.widthPx * 3 == image.heightPx * 4)  // 4000:3000 == 4:3
}

@Test func prepareDoesNotUpscaleASmallImage() throws {
    let input = encodeWithMetadata(makeTestImage(width: 50, height: 40), orientation: 1)
    let image = try InventoryImagePrep.prepare(plaintext: input, index: 0)
    #expect(image.widthPx <= 50)
    #expect(image.heightPx <= 40)
}

// --- index passthrough, validity -----------------------------------------------------------------

@Test func prepareStampsTheGivenIndexAndProducesAValidResult() throws {
    let input = encodeWithMetadata(makeTestImage(width: 100, height: 100), orientation: 1)
    let image = try InventoryImagePrep.prepare(plaintext: input, index: 3)
    #expect(image.index == 3)
    try image.validate()  // base64 pattern, size bounds, index range - already exercised directly above
}

@Test func prepareThrowsForUnreadableData() {
    #expect(throws: InventoryImagePrep.Error.downsampleFailed) {
        try InventoryImagePrep.prepare(plaintext: Data("not an image".utf8), index: 0)
    }
}

// --- Core 1: the walkthrough's own base64-only entry point --------------------------------------

/// `prepareWalkthroughFrameBase64` shares its resample/encode step with `prepare` - this proves
/// the two agree on the actual bytes (not just that the shared helper compiles), by decoding the
/// output and comparing against what `prepare` itself produces for the same input.
@Test func prepareWalkthroughFrameBase64MatchesPrepareOnTheSameInput() throws {
    let input = encodeWithMetadata(makeTestImage(width: 300, height: 200), orientation: 6)
    let fromPrepare = try InventoryImagePrep.prepare(plaintext: input, index: 0)
    let walkthroughBase64 = try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: input)

    #expect(walkthroughBase64 == fromPrepare.data)
}

@Test func prepareWalkthroughFrameBase64ThrowsForUnreadableData() {
    #expect(throws: InventoryImagePrep.Error.downsampleFailed) {
        try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: Data("not an image".utf8))
    }
}

// --- fix round 1 item 9: JPEG quality vs. the gateway's per-image byte cap -----------------------

/// Independent per-pixel random noise, at exactly the schema's own max dimension on both edges -
/// the worst case for JPEG compression (no spatial redundancy at all for the DCT/quantization
/// step to exploit), unlike every other fixture in this file, which uses a flat solid color.
private func makeNoisyImage(width: Int, height: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue,
    )!
    let bytesPerRow = context.bytesPerRow
    let buffer = context.data!.assumingMemoryBound(to: UInt8.self)
    var generator = SystemRandomNumberGenerator()
    for y in 0..<height {
        for x in 0..<width {
            let offset = y * bytesPerRow + x * 4
            buffer[offset] = UInt8.random(in: 0...255, using: &generator)
            buffer[offset + 1] = UInt8.random(in: 0...255, using: &generator)
            buffer[offset + 2] = UInt8.random(in: 0...255, using: &generator)
            buffer[offset + 3] = 255
        }
    }
    return context.makeImage()!
}

/// A lossless (PNG) encoding of the noisy image, standing in for "whatever the camera's original
/// actually was" - `prepare`'s own input, before its JPEG re-encode - so none of the noise is
/// lost before the step actually under test.
private func encodeLosslessPNG(_ image: CGImage) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

/// Fix round 1 item 9: without a lossy compression quality set, `CGImageDestination` defaults to
/// effectively lossless, which on a high-frequency, noisy image can land close to or over the
/// gateway's 4 MiB per-image cap (services/gateway/src/app.ts's own
/// `DEFAULT_MAX_INVENTORY_IMAGE_BYTES`) - there is close to nothing for JPEG to throw away at
/// quality ~1.0 when every pixel is already uncorrelated noise. `jpegCompressionQuality` (0.8)
/// forces real quantization even on this worst case, with real margin under the cap.
@Test func prepareUsesPointEightCompressionQuality() {
    // Pins the exact fix: this constant does not exist at all before fix round 1 item 9 (plain
    // `[:]` was passed, with no compression-quality key), so this is a compile-time regression
    // on top of the functional test below.
    #expect(InventoryImagePrep.jpegCompressionQuality == 0.8)
}

@Test func prepareEncodesAHighFrequencyNoisyImageWellUnderTheGatewaysPerImageByteCap() throws {
    let noisy = makeNoisyImage(width: InventoryImagePrep.maxDimensionPixels, height: InventoryImagePrep.maxDimensionPixels)
    let input = encodeLosslessPNG(noisy)

    let image = try InventoryImagePrep.prepare(plaintext: input, index: 0)
    let bytes = try #require(Data(base64Encoded: image.data))

    // services/gateway/src/app.ts's DEFAULT_MAX_INVENTORY_IMAGE_BYTES - duplicated as a literal
    // here since this package can't import TypeScript; schemas/README.md's own cross-language
    // contract is JSON Schema, not this operational byte cap.
    let gatewayPerImageByteCap = 4 * 1024 * 1024
    #expect(bytes.count < gatewayPerImageByteCap)
    // Real margin, not a near-miss - proves quality 0.8 is actually doing something here, not
    // just barely squeaking under by luck (at this image's worst-case entropy, quality ~1.0
    // measured well over the cap before this fix).
    #expect(bytes.count < gatewayPerImageByteCap * 3 / 4)
}

// --- fix round 1 item 10: all 8 EXIF orientations, position-verified ----------------------------

private enum Corner: CustomStringConvertible {
    case topLeft, topRight, bottomLeft, bottomRight
    var description: String {
        switch self {
        case .topLeft: return "topLeft"
        case .topRight: return "topRight"
        case .bottomLeft: return "bottomLeft"
        case .bottomRight: return "bottomRight"
        }
    }
}

private func opposite(_ corner: Corner) -> Corner {
    switch corner {
    case .topLeft: return .bottomRight
    case .topRight: return .bottomLeft
    case .bottomLeft: return .topRight
    case .bottomRight: return .topLeft
    }
}

/// A top-left-origin (row 0 = visual top), Y-down bitmap context - the opposite of
/// `CGContext`'s own default Y-up drawing space - so `fill`/pixel reads here agree with ordinary
/// image conventions (and with how `kCGImageSourceCreateThumbnailWithTransform` itself interprets
/// EXIF orientation) instead of Quartz's. Needed for this file's position-sensitive assertions;
/// every other fixture here uses a flat solid color, which never needed this.
private func topLeftOriginContext(width: Int, height: Int) -> CGContext {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    return context
}

private let markColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
private let fieldColor = CGColor(red: 0, green: 0, blue: 1, alpha: 1)

/// A `width` x `height` raw image - as if fresh off a sensor, before any orientation correction -
/// with its own top-left quadrant painted red and everywhere else blue: asymmetric under every
/// one of the 8 EXIF orientation transforms (each sends "top-left" to a different one of the 4
/// possible corners, combined with whether width/height end up swapped), so where the red
/// quadrant lands in `prepare`'s output identifies exactly which transform was actually applied.
private func markedQuadrantImage(width: Int, height: Int) -> CGImage {
    let context = topLeftOriginContext(width: width, height: height)
    context.setFillColor(fieldColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(markColor)
    context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
    return context.makeImage()!
}

/// The pixel at the center of `corner`'s quadrant of `image`. Deliberately a *plain* (default
/// Y-up, not top-left-origin-flipped) context: `CGContext.draw(_:in:)` already orients a CGImage
/// so its own row 0 lands at the top of a plain context's buffer - confirmed directly, by
/// filling a flipped context's top-left quadrant, drawing the result into a second context both
/// ways, and comparing. Drawing into an *already*-flipped context like `topLeftOriginContext`
/// (right for `fill`, which has no such built-in correction) flips a drawn image a second time,
/// undoing the correction `markedQuadrantImage` relies on - exactly the bug this comment is
/// here to stop someone from reintroducing.
private func color(at corner: Corner, in image: CGImage) -> (r: UInt8, g: UInt8, b: UInt8) {
    let width = image.width
    let height = image.height
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let data = context.data!.assumingMemoryBound(to: UInt8.self)
    let bytesPerRow = context.bytesPerRow
    let (x, y): (Int, Int)
    switch corner {
    case .topLeft: (x, y) = (width / 4, height / 4)
    case .topRight: (x, y) = (3 * width / 4, height / 4)
    case .bottomLeft: (x, y) = (width / 4, 3 * height / 4)
    case .bottomRight: (x, y) = (3 * width / 4, 3 * height / 4)
    }
    let offset = y * bytesPerRow + x * 4
    return (data[offset], data[offset + 1], data[offset + 2])
}

private func isRed(_ color: (r: UInt8, g: UInt8, b: UInt8)) -> Bool { color.r > 200 && color.b < 50 }
private func isBlue(_ color: (r: UInt8, g: UInt8, b: UInt8)) -> Bool { color.b > 200 && color.r < 50 }

/// Where this orientation value puts the raw image's own top-left quadrant once baked - the
/// standard EXIF orientation semantics (1=normal, 2=flip H, 3=rotate 180, 4=flip V, 5=transpose,
/// 6=rotate 90 CW, 7=transverse, 8=rotate 270 CW), worked out for a wide (width > height) raw
/// buffer: orientations {1,5} land top-left, {2,6} top-right, {3,7} bottom-right, {4,8}
/// bottom-left, and {5,6,7,8} (the transpose family) are exactly the ones that swap width/height.
private let orientationExpectation: [UInt32: (corner: Corner, dimensionsSwapped: Bool)] = [
    1: (.topLeft, false), 2: (.topRight, false), 3: (.bottomRight, false), 4: (.bottomLeft, false),
    5: (.topLeft, true), 6: (.topRight, true), 7: (.bottomRight, true), 8: (.bottomLeft, true),
]

@Test(arguments: [UInt32(1), 2, 3, 4, 5, 6, 7, 8])
func prepareBakesEveryExifOrientationSoTheMarkedQuadrantLandsWhereThatOrientationPutsIt(orientation: UInt32) throws {
    let raw = markedQuadrantImage(width: 300, height: 200)
    let input = encodeWithMetadata(raw, orientation: orientation)

    let image = try InventoryImagePrep.prepare(plaintext: input, index: 0)
    let bytes = try #require(Data(base64Encoded: image.data))
    let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
    let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))

    let expected = try #require(orientationExpectation[orientation])
    #expect(decoded.width == (expected.dimensionsSwapped ? 200 : 300), "orientation \(orientation)")
    #expect(decoded.height == (expected.dimensionsSwapped ? 300 : 200), "orientation \(orientation)")
    #expect(isRed(color(at: expected.corner, in: decoded)), "orientation \(orientation): expected red at \(expected.corner)")
    #expect(isBlue(color(at: opposite(expected.corner), in: decoded)), "orientation \(orientation): expected blue at \(opposite(expected.corner))")
}
