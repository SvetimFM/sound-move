import CoreGraphics
import Foundation
import HomerDomain
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import HomerData

/// Builds a small solid-color test image in memory - the simulator has no camera, so this is the
/// "seed a test image yourself" the brief calls for (docs/briefs/
/// phase-1c-capture-and-encrypted-blobs.md Environment).
private func makeTestImage(width: Int, height: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

/// Encodes `image` as JPEG with GPS, orientation and a TIFF maker-note attached, standing in for
/// a photo straight off a camera - exactly what `CaptureImagePipeline` must strip down.
private func encodeWithLocationMetadata(_ image: CGImage, orientation: UInt32) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    let properties: [CFString: Any] = [
        kCGImagePropertyGPSDictionary: [
            kCGImagePropertyGPSLatitude: 37.7749,
            kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 122.4194,
            kCGImagePropertyGPSLongitudeRef: "W",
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

/// Encodes `image` as HEIC or JPEG carrying GPS, EXIF, IPTC, XMP and a MakerApple dictionary all at
/// once (Fix round 1 item 14) - a closer stand-in for a real photo straight off an iPhone than
/// the JPEG-plus-GPS-plus-TIFF fixture above, and HEIC's own metadata surface (an actual
/// `CGImageMetadata` packet, not just the simple top-level property dictionary) is worth proving
/// against directly rather than assuming JPEG coverage generalizes. IPTC and XMP both ride in
/// that same `CGImageMetadata` object (as `CGImageMetadataTag`s, in their own namespaces) rather
/// than the top-level properties dictionary: `CGImageDestinationAddImageAndMetadata` - needed to
/// attach either one - takes metadata for IPTC from there, not from `kCGImagePropertyIPTCDictionary`
/// in the properties dictionary, once a metadata object is also supplied.
private func encodeTestImageWithFullMetadata(_ image: CGImage, type: UTType) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
    let properties: [CFString: Any] = [
        kCGImagePropertyGPSDictionary: [
            kCGImagePropertyGPSLatitude: 40.7128,
            kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 74.0060,
            kCGImagePropertyGPSLongitudeRef: "W",
        ],
        kCGImagePropertyExifDictionary: [
            kCGImagePropertyExifLensMake: "Homer Test Optics",
            kCGImagePropertyExifLensModel: "Test Rig 1.0",
        ],
        kCGImagePropertyMakerAppleDictionary: ["3": 1, "8": "test-maker-note"],
        kCGImagePropertyOrientation: 1,
    ]

    let metadata = CGImageMetadataCreateMutable()
    if let xmpTag = CGImageMetadataTagCreate(
        kCGImageMetadataNamespaceXMPBasic, kCGImageMetadataPrefixXMPBasic,
        "CreatorTool" as CFString, .string, "Homer Test Rig" as CFTypeRef,
    ) {
        CGImageMetadataSetTagWithPath(metadata, nil, "xmp:CreatorTool" as CFString, xmpTag)
    }
    if let iptcTag = CGImageMetadataTagCreate(
        kCGImageMetadataNamespaceIPTCCore, kCGImageMetadataPrefixIPTCCore,
        "City" as CFString, .string, "Springfield" as CFTypeRef,
    ) {
        CGImageMetadataSetTagWithPath(metadata, nil, iptcCityPath as CFString, iptcTag)
    }

    CGImageDestinationAddImageAndMetadata(destination, image, metadata, properties as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

/// The real prefix behind `kCGImageMetadataPrefixIPTCCore` is "Iptc4xmpCore", not "iptcCore" -
/// built from the constant rather than hardcoded, so this never silently drifts from whatever
/// `CGImageMetadataTagCreate` actually registered it as.
private let iptcCityPath = "\(kCGImageMetadataPrefixIPTCCore as String):City"

/// Whether `data`'s `CGImageMetadata` still carries the tag at `path`.
private func hasMetadataTag(_ data: Data, path: String) -> Bool {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
    guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else { return false }
    return CGImageMetadataCopyTagWithPath(metadata, nil, path as CFString) != nil
}

/// Fix round 1 item 14: one HEIC input carrying every metadata category the brief names at once
/// - GPS, EXIF, IPTC, XMP and a MakerApple note - must come out stripped of all of them except
/// the orientation tag, the same guarantee `processRemovesGPSMetadata`/
/// `processRemovesOtherEXIFButKeepsOrientation` already prove one JPEG field at a time.
@Test func processStripsEveryMetadataCategoryFromAHEICInput() throws {
    let input = encodeTestImageWithFullMetadata(makeTestImage(width: 400, height: 300), type: .heic)

    // Sanity: the input really does carry all five before processing.
    let inputProperties = properties(of: input)
    #expect(inputProperties?[kCGImagePropertyGPSDictionary] != nil)
    #expect(inputProperties?[kCGImagePropertyExifDictionary] != nil)
    #expect(inputProperties?[kCGImagePropertyMakerAppleDictionary] != nil)
    #expect(hasMetadataTag(input, path: "xmp:CreatorTool"))
    #expect(hasMetadataTag(input, path: iptcCityPath))

    let processed = try CaptureImagePipeline.process(input)
    let outputProperties = properties(of: processed.imageData)

    #expect(outputProperties?[kCGImagePropertyGPSDictionary] == nil)
    #expect(outputProperties?[kCGImagePropertyMakerAppleDictionary] == nil)
    let outputExif = outputProperties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
    #expect(outputExif?[kCGImagePropertyExifLensMake] == nil)
    #expect(outputExif?[kCGImagePropertyExifLensModel] == nil)
    #expect(!hasMetadataTag(processed.imageData, path: "xmp:CreatorTool"))
    #expect(!hasMetadataTag(processed.imageData, path: iptcCityPath))

    // Orientation is the one tag deliberately kept, same as every other `process` output.
    #expect((outputProperties?[kCGImagePropertyOrientation] as? UInt32) == 1)
}

/// Independent of Homer's thumbnail code. Probe a full-size decode
/// of the known 400 x 300 fixture. Some hosts can read all five metadata
/// fields even though the OS codec cannot supply a single decoded pixel.
private func heicDecoderProducedPixels(_ input: Data) -> Bool {
    guard let source = CGImageSourceCreateWithData(input as CFData, nil),
          let frame = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let pixels = frame.dataProvider?.data else { return false }
    return CFDataGetLength(pixels) >= 400 * 300
}

private func confirmMetadataFixture(_ input: Data) throws {
    let props = try #require(properties(of: input))
    #expect(props[kCGImagePropertyGPSDictionary] != nil)
    #expect(props[kCGImagePropertyMakerAppleDictionary] != nil)
    let exif = try #require(props[kCGImagePropertyExifDictionary] as? [CFString: Any])
    #expect(exif[kCGImagePropertyExifLensMake] as? String == "Homer Test Optics")
    #expect(exif[kCGImagePropertyExifLensModel] as? String == "Test Rig 1.0")
    #expect(hasMetadataTag(input, path: "xmp:CreatorTool"))
    #expect(hasMetadataTag(input, path: iptcCityPath))
}

private func checkStoredAndOutboundCopies(_ input: Data) throws {
    let stored = try CaptureImagePipeline.process(input)
    #expect(stored.widthPx == 400 && stored.heightPx == 300)
    #expect((properties(of: stored.imageData)?[kCGImagePropertyOrientation] as? UInt32) == 1)
    func check(_ bytes: Data) throws {
        let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(decoded.width == 400 && decoded.height == 300)
        let ctx = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                       space: CGColorSpaceCreateDeviceRGB(),
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(decoded, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let pixel = try #require(ctx.data?.assumingMemoryBound(to: UInt8.self))
        #expect(pixel[0] < pixel[1] && pixel[1] < pixel[2] && pixel[3] == 255)
        let props = try #require(properties(of: bytes))
        #expect(props[kCGImagePropertyGPSDictionary] == nil)
        #expect(props[kCGImagePropertyMakerAppleDictionary] == nil)
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        #expect(exif?[kCGImagePropertyExifLensMake] == nil && exif?[kCGImagePropertyExifLensModel] == nil)
        #expect(!hasMetadataTag(bytes, path: "xmp:CreatorTool"))
        #expect(!hasMetadataTag(bytes, path: iptcCityPath))
        for marker in ["Homer Test Optics", "Test Rig 1.0", "test-maker-note", "Springfield",
                       "Homer Test Rig", "40,42.768N", "exif:GPSLongitude"] {
            #expect(bytes.range(of: Data(marker.utf8)) == nil)
        }
    }
    try check(stored.imageData)
    for original in [input, stored.imageData] {
        let still = try InventoryImagePrep.prepare(plaintext: original, index: 0)
        let frame = try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: original)
        let advice = try PackingGuidanceImagePrep.prepare(plaintext: original)
        for value in [still.data, frame, advice.data] {
            let jpeg = try #require(Data(base64Encoded: value))
            let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
            #expect(CGImageSourceGetType(source) as String? == UTType.jpeg.identifier)
            try check(jpeg)
        }
    }
}

@Test func B2633AndB2634FiveMetadataGroupsAndVisiblePixelsOnTheJPEGPath() throws {
    let input = encodeTestImageWithFullMetadata(makeTestImage(width: 400, height: 300), type: .jpeg)
    try confirmMetadataFixture(input)
    try checkStoredAndOutboundCopies(input)
}

@Test func B2635ThroughB2637IndependentHEICProducesCleanCopiesOrStopsBeforeUse() throws {
    let input = try #require(SyntheticHEIC.bytes)
    let source = try #require(CGImageSourceCreateWithData(input as CFData, nil))
    #expect(CGImageSourceGetType(source) as String? == UTType.heic.identifier)
    try confirmMetadataFixture(input)
    if heicDecoderProducedPixels(input) {
        try checkStoredAndOutboundCopies(input)
        _ = try ClaimPacket.decodedImage(input)
    } else {
        #expect(throws: CaptureImagePipeline.Error.downsampleFailed) { try CaptureImagePipeline.process(input) }
        #expect(throws: InventoryImagePrep.Error.downsampleFailed) {
            try InventoryImagePrep.prepare(plaintext: input, index: 0)
        }
        #expect(throws: InventoryImagePrep.Error.downsampleFailed) {
            try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: input)
        }
        #expect(throws: PackingGuidanceImagePrep.Error.downsampleFailed) {
            try PackingGuidanceImagePrep.prepare(plaintext: input)
        }
        #expect(throws: ClaimReviewError.unreadable) { try ClaimPacket.decodedImage(input) }
        #expect(ProcessInfo.processInfo.environment["HOMER_VERIFY_HEIC"] != "1",
                "Hardware verification requires a working HEIC decoder. Only rejection was tested.")
    }
}

@Test func B2638TemporaryPreviewsRequireRealPixelsAndLeaveTheOriginalAlone() async throws {
    let jpeg = encodeTestImageWithFullMetadata(makeTestImage(width: 400, height: 300), type: .jpeg)
    let heic = try #require(SyntheticHEIC.bytes)
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    for (input, name, canDraw) in [(jpeg, "printed.jpg", true), (heic, "printed.heic", heicDecoderProducedPixels(heic))] {
        let url = folder.appendingPathComponent(name)
        try input.write(to: url)
        if canDraw {
            let page = try await PrintedPage.fromPicker(url)
            let tally = try await InspectionPhoto.forCounting(url)
            #expect(page.image.width == 400 && page.image.height == 300)
            #expect(tally.image.width == 400 && tally.image.height == 300)
        } else {
            await #expect(throws: PrintedListIssue.image) { try await PrintedPage.fromPicker(url) }
            await #expect(throws: PhotoReviewError.unreadable) { try await InspectionPhoto.forCounting(url) }
        }
        #expect(try Data(contentsOf: url) == input)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [name])
        try FileManager.default.removeItem(at: url)
    }
}

@Test func B2639EvenTransparentWhiteAndBlackPicturesAreUsable() throws {
    let ctx = try #require(CGContext(data: nil, width: 6, height: 4, bitsPerComponent: 8, bytesPerRow: 24,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    for color in [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 1), CGColor(gray: 1, alpha: 1)] {
        ctx.setBlendMode(.copy)
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: 0, y: 0, width: 6, height: 4))
        let frame = try #require(ctx.makeImage())
        #expect(ReadableThumbnail.accepts(frame, limit: 6))
        #expect(!ReadableThumbnail.accepts(frame, limit: 5))
    }
}

@Test func B2640OnlyDrawableInputsBecomeDamageEvidenceOrAPaperExhibit() async throws {
    let jpeg = encodeTestImageWithFullMetadata(makeTestImage(width: 400, height: 300), type: .jpeg)
    let heic = try #require(SyntheticHEIC.bytes)
    var stack = PaperScan()
    let good = try await PaperScan.prepare(jpeg)
    try stack.add(good)
    let before = try await stack.pdf()
    #expect(try PaperScan.pageCount(before) == 1)
    let evidence = try await ConditionDraftPhoto.prepare(jpeg, source: .photoLibrary)
    #expect(evidence.display.image.width == 400 && evidence.display.image.height == 300)
    for invalid in [Data(), Data("not a photograph".utf8)] {
        await #expect(throws: PaperScan.Failure.unreadable) { try await PaperScan.prepare(invalid) }
        await #expect(throws: PhotoReviewError.unreadable) {
            try await ConditionDraftPhoto.prepare(invalid, source: .camera)
        }
    }
    if heicDecoderProducedPixels(heic) {
        _ = try await ConditionDraftPhoto.prepare(heic, source: .photoLibrary)
        let sheet = try await PaperScan.prepare(heic)
        try stack.add(sheet)
        let after = try await stack.pdf()
        #expect(try PaperScan.pageCount(after) == 2)
    } else {
        await #expect(throws: PaperScan.Failure.unreadable) { try await PaperScan.prepare(heic) }
        await #expect(throws: PhotoReviewError.unreadable) {
            try await ConditionDraftPhoto.prepare(heic, source: .photoLibrary)
        }
        #expect(stack.pages.map(\.id) == [good.id])
        #expect(stack.pages.first?.image == good.image)
    }
}

@Test func processRemovesGPSMetadata() throws {
    let input = encodeWithLocationMetadata(makeTestImage(width: 400, height: 300), orientation: 1)
    #expect(properties(of: input)?[kCGImagePropertyGPSDictionary] != nil)  // sanity: the input really has GPS

    let processed = try CaptureImagePipeline.process(input)
    #expect(properties(of: processed.imageData)?[kCGImagePropertyGPSDictionary] == nil)
}

@Test func processRemovesOtherEXIFButKeepsOrientation() throws {
    let input = encodeWithLocationMetadata(makeTestImage(width: 100, height: 100), orientation: 6)
    let processed = try CaptureImagePipeline.process(input)
    let outputProperties = properties(of: processed.imageData)

    // The orientation tag survives - it's what's deliberately kept.
    #expect((outputProperties?[kCGImagePropertyOrientation] as? UInt32) == 6)
    // The identifying field injected alongside it (a stand-in for a camera make/model or other
    // maker-note) does not. (ImageIO's JPEG encoder always writes a minimal TIFF dictionary that
    // mirrors the orientation tag plus baseline tiling info, regardless of what properties are
    // passed to it - that's intrinsic to the format, not anything this app chose to keep, and
    // isn't privacy-sensitive the way GPS or a maker's note would be.)
    let outputTIFF = outputProperties?[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
    #expect(outputTIFF?[kCGImagePropertyTIFFMake] == nil)
}

@Test func processBoundsDimensionsToTheLongEdge() throws {
    let input = encodeWithLocationMetadata(makeTestImage(width: 4000, height: 3000), orientation: 1)
    let processed = try CaptureImagePipeline.process(input)
    #expect(processed.widthPx <= CaptureImagePipeline.maxDimensionPixels)
    #expect(processed.heightPx <= CaptureImagePipeline.maxDimensionPixels)
    #expect(max(processed.widthPx, processed.heightPx) == CaptureImagePipeline.maxDimensionPixels)
    // Aspect ratio preserved (4000:3000 == 4:3).
    #expect(processed.widthPx * 3 == processed.heightPx * 4)
}

@Test func processDoesNotUpscaleASmallImage() throws {
    let input = encodeWithLocationMetadata(makeTestImage(width: 50, height: 40), orientation: 1)
    let processed = try CaptureImagePipeline.process(input)
    #expect(processed.widthPx <= 50)
    #expect(processed.heightPx <= 40)
}

@Test func processReportsDimensionsMatchingTheEncodedImage() throws {
    let input = encodeWithLocationMetadata(makeTestImage(width: 300, height: 200), orientation: 1)
    let processed = try CaptureImagePipeline.process(input)
    let outputProperties = properties(of: processed.imageData)
    #expect((outputProperties?[kCGImagePropertyPixelWidth] as? Int) == processed.widthPx)
    #expect((outputProperties?[kCGImagePropertyPixelHeight] as? Int) == processed.heightPx)
}

@Test func processThrowsForUnreadableData() {
    // `CGImageSourceCreateWithData` happily wraps arbitrary bytes into a source without fully
    // decoding them; it's the thumbnail step that actually fails for garbage input, so this is
    // `.downsampleFailed`, not `.unreadableImage` - either way, the point is that it throws a
    // clear, specific error rather than crashing or silently producing nonsense output.
    #expect(throws: CaptureImagePipeline.Error.downsampleFailed) {
        try CaptureImagePipeline.process(Data("not an image".utf8))
    }
}
