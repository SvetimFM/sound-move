import CoreGraphics
import Foundation
import HomerContracts
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import HomerData

/// Asymmetric raw pixels, from top left in reading order. The expectations
/// come from the EXIF layout, independent of the Apple decoder. The same
/// method tests pixels drawn from the PDF, not just its quarter-turn field.
@Suite struct CameraOrientationTests {
    private static let colors: [[UInt8]] = [
        [220, 24, 20, 255], [16, 183, 24, 255], [18, 28, 215, 255], [220, 207, 22, 255],
    ]
    private static let labels: [Character] = ["R", "G", "B", "Y"]
    private static let orientations = ["RGBY", "GRYB", "YBGR", "BYRG", "RBGY", "BRYG", "YGBR", "GYRB"]
    private static let marker = "FakeCamera-DoNotShare"

    private func original(_ tag: Int) throws -> Data {
        let w = 240
        let h = 144
        var bytes = Data(capacity: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let index = (x >= w / 2 ? 1 : 0) + (y >= h / 2 ? 2 : 0)
                bytes.append(contentsOf: Self.colors[index])
            }
        }
        let provider = try #require(CGDataProvider(data: bytes as CFData))
        let image = try #require(
            CGImage(
                width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let file = NSMutableData()
        let encoder = try #require(CGImageDestinationCreateWithData(file, UTType.jpeg.identifier as CFString, 1, nil))
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: tag,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 1.25, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 1.75, kCGImagePropertyGPSLongitudeRef: "W",
            ],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: Self.marker],
        ]
        CGImageDestinationAddImage(encoder, image, properties as CFDictionary)
        try #require(CGImageDestinationFinalize(encoder))
        return file as Data
    }

    private func read(_ data: Data, source: Bool = false) throws -> Int {
        let encoded = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(encoded, 0, nil) as? [CFString: Any])
        #expect((properties[kCGImagePropertyGPSDictionary] != nil) == source)
        #expect((data.range(of: Data(Self.marker.utf8)) != nil) == source)
        return properties[kCGImagePropertyOrientation] as? Int ?? 1
    }

    private func marks(_ image: CGImage) throws -> String {
        var answer = ""
        for (x, y) in [(0.40, 0.40), (0.60, 0.40), (0.40, 0.60), (0.60, 0.60)] {
            let crop = try #require(
                image.cropping(
                    to: CGRect(
                        x: floor(x * Double(image.width)), y: floor(y * Double(image.height)),
                        width: 1, height: 1)))
            let sample = try #require(
                CGContext(
                    data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            sample.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            let pixel = try #require(sample.data?.assumingMemoryBound(to: UInt8.self))
            guard
                let index = Self.colors.firstIndex(where: { color in
                    (0...2).allSatisfy { abs(Int(color[$0]) - Int(pixel[$0])) <= 58 }
                })
            else {
                answer.append("?")
                continue
            }
            answer.append(Self.labels[index])
        }
        return answer
    }

    private func pdfImage(_ file: Data) throws -> CGImage {
        let source = try #require(CGDataProvider(data: file as CFData))
        let pdf = try #require(CGPDFDocument(source))
        try #require(pdf.numberOfPages == 1)
        let page = try #require(pdf.page(at: 1))
        let context = try #require(
            CGContext(
                data: nil, width: 306, height: 396, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: 0.5, y: 0.5)
        context.drawPDFPage(page)
        return try #require(context.makeImage())
    }

    @Test(arguments: 1...8)
    func cameraToStorageInspectionRecognitionAndClaim(tag: Int) throws {
        let raw = try original(tag)
        #expect(try read(raw, source: true) == tag)
        let saved = try CaptureImagePipeline.process(raw).imageData
        _ = try read(saved)
        let expected = Self.orientations[tag - 1]
        for source in [raw, saved] {
            let inspection = try InspectionPhoto(source).image
            #expect(try marks(inspection) == expected)
            #expect((inspection.height > inspection.width) == (tag > 4))
            let claim = try ClaimPacket.decodedImage(source)
            #expect(try marks(claim) == expected)
            let scan = try InventoryImagePrep.prepare(plaintext: source, index: 0)
            let frame = try InventoryImagePrep.prepareWalkthroughFrameBase64(plaintext: source)
            for text in [scan.data, frame] {
                let data = try #require(Data(base64Encoded: text))
                #expect(try read(data) == 1)
                let encoded = try #require(CGImageSourceCreateWithData(data as CFData, nil))
                let pixels = try #require(CGImageSourceCreateImageAtIndex(encoded, 0, nil))
                #expect(try marks(pixels) == expected)
                #expect((pixels.height > pixels.width) == (tag > 4))
            }
        }
    }

    @MainActor @Test(arguments: 1...8)
    func B2705ScannedCornersSurviveListAndPDFWithoutTitleOrSourceMetadata(tag: Int) async throws {
        let jpeg = try original(1)
        let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let pixels = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let orientation = try #require(CGImagePropertyOrientation(rawValue: UInt32(tag)))
        let batch = DocumentCameraBatch(count: 1) { _ in .init(pixels, orientation: orientation) }

        let list = try await batch.inventory()
        let expected = Self.orientations[tag - 1]
        #expect(try marks(list.image) == expected)
        #expect((list.image.height > list.image.width) == (tag > 4))

        let pages = try await batch.paperwork(remaining: 1)
        let copy = try #require(pages.first)
        #expect(try read(copy.image) == 1)
        var scan = PaperScan()
        try scan.appendBatch(pages)
        let pdf = try await scan.pdf()
        #expect(pdf.range(of: Data(Self.marker.utf8)) == nil)
        #expect(try marks(pdfImage(pdf)) == expected)
    }

    @Test(arguments: 1...8)
    func paperCopyHasNoPrivateMetadataAndRotatesTheVisiblePage(tag: Int) async throws {
        let raw = try original(tag)
        let page = try await PaperScan.prepare(raw)
        #expect(try read(page.image) == 1)
        var scan = PaperScan()
        try scan.add(page)
        var expected = Array(Self.orientations[tag - 1])
        for _ in 0..<4 {
            let file = try await scan.pdf()
            #expect(file.range(of: Data(Self.marker.utf8)) == nil)
            let image = try pdfImage(file)
            #expect(try marks(image) == String(expected))
            scan.rotate(page.id)
            expected = [expected[2], expected[0], expected[3], expected[1]]
        }
        #expect(scan.pages.first?.quarterTurns == 0)
    }
}
