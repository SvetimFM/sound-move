import CoreGraphics
import Foundation
import HomerContracts
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import HomerData

/// `PackingGuidanceImagePrep` shares its underlying CGImageSource/CGImageDestination calls
/// exactly with `InventoryImagePrep` (same options, same orientation-bake, same JPEG quality) -
/// see `InventoryImagePrepTests.swift` for the exhaustive 8-orientation and noisy-image-byte-cap
/// coverage of that machinery itself. This file covers what's actually different for
/// packing_guidance: no `index` field, and `PreparedPackingGuidanceInput`'s own optional-photo
/// construction.
private func makeTestImage(width: Int, height: Int) -> CGImage {
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
    )!
    context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

private func encodeWithMetadata(_ image: CGImage, orientation: UInt32 = 1) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
    let properties: [CFString: Any] = [
        kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 37.7749, kCGImagePropertyGPSLatitudeRef: "N"],
        kCGImagePropertyOrientation: orientation,
    ]
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

private func properties(of data: Data) -> [CFString: Any]? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
}

@Test func packingGuidancePrepareProducesJPEGWithNoMetadataAtAll() throws {
    let input = encodeWithMetadata(makeTestImage(width: 300, height: 200))
    let image = try PackingGuidanceImagePrep.prepare(plaintext: input)

    #expect(image.mediaType == .imageJpeg)
    let bytes = try #require(Data(base64Encoded: image.data))
    let outputProperties = properties(of: bytes)
    #expect(outputProperties?[kCGImagePropertyGPSDictionary] == nil)
}

@Test func packingGuidancePrepareBakesARotatedOrientationIntoThePixels() throws {
    let input = encodeWithMetadata(makeTestImage(width: 300, height: 200), orientation: 6)
    let image = try PackingGuidanceImagePrep.prepare(plaintext: input)
    // Orientation 6 is one of the 90-degree rotations, which always swaps width/height once
    // actually applied to the pixels - the same proof InventoryImagePrepTests uses.
    #expect(image.widthPx == 200)
    #expect(image.heightPx == 300)
}

@Test func packingGuidancePrepareCapsTheLongEdgeAtTheSchemasMaximum() throws {
    let input = encodeWithMetadata(makeTestImage(width: 4000, height: 3000))
    let image = try PackingGuidanceImagePrep.prepare(plaintext: input)
    #expect(image.widthPx <= PackingGuidanceImagePrep.maxDimensionPixels)
    #expect(image.heightPx <= PackingGuidanceImagePrep.maxDimensionPixels)
    #expect(max(image.widthPx, image.heightPx) == PackingGuidanceImagePrep.maxDimensionPixels)
}

@Test func packingGuidancePrepareProducesAValidResult() throws {
    let input = encodeWithMetadata(makeTestImage(width: 100, height: 100))
    let image = try PackingGuidanceImagePrep.prepare(plaintext: input)
    try image.validate()
}

@Test func packingGuidancePrepareThrowsForUnreadableData() {
    #expect(throws: PackingGuidanceImagePrep.Error.downsampleFailed) {
        try PackingGuidanceImagePrep.prepare(plaintext: Data("not an image".utf8))
    }
}

private func sampleItem(photo: PackingGuidanceImage? = nil) -> PackingGuidanceItem {
    PackingGuidanceItem(
        label: "Framed mirror", category: .decor, quantity: 1, quantityIsEstimate: false, fragile: true, disassemblyNotes: nil,
        dimensionRange: nil, volume: nil, weight: nil, photo: photo,
    )
}

@Test func packingGuidancePrepareInputLeavesThePhotoNilWhenNonePassed() throws {
    let prepared = try PackingGuidanceImagePrep.prepareInput(
        item: sampleItem(), roomKind: .living, whoPacks: .household, moveDateWindow: nil, plaintextPhoto: nil,
    )
    #expect(prepared.value.item.photo == nil)
}

@Test func packingGuidancePrepareInputBuildsAPreparedPhotoWhenGiven() throws {
    let input = encodeWithMetadata(makeTestImage(width: 100, height: 100))
    let prepared = try PackingGuidanceImagePrep.prepareInput(
        item: sampleItem(), roomKind: .living, whoPacks: .household, moveDateWindow: nil, plaintextPhoto: input,
    )
    #expect(prepared.value.item.photo?.mediaType == .imageJpeg)
    try prepared.value.validate()
}

@Test func packingGuidancePrepareInputPreservesEveryOtherItemFieldUnchanged() throws {
    let original = PackingGuidanceItem(
        label: "Bookshelf", category: .furniture, quantity: 1, quantityIsEstimate: false, fragile: false,
        disassemblyNotes: "Shelves detach.", dimensionRange: nil, volume: nil, weight: nil, photo: nil,
    )
    let prepared = try PackingGuidanceImagePrep.prepareInput(
        item: original, roomKind: .office, whoPacks: .mover, moveDateWindow: nil, plaintextPhoto: nil,
    )
    #expect(prepared.value.item.label == original.label)
    #expect(prepared.value.item.category == original.category)
    #expect(prepared.value.item.disassemblyNotes == original.disassemblyNotes)
    #expect(prepared.value.roomKind == .office)
    #expect(prepared.value.whoPacks == .mover)
}
