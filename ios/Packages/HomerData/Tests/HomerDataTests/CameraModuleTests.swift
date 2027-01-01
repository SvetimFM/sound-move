import CoreGraphics
import Foundation
import HomerDomain
import Testing
@testable import HomerData

@MainActor @Suite struct CameraModuleTests {
    @Test func B2839ShareAndCameraUseTheSameLimit() {
        let cap = DocumentSizeLimit.maximumPDFBytes
        #expect(cap == 50 * 1024 * 1024)
        #expect(SharedQueue.maxPDFBytes == cap)
        #expect(DocumentInbox.maxFileSizeBytes == cap)
        for n in [0, 1, cap - 1, cap, cap + 1, Int.max] {
            #expect(DocumentSizeLimit.exceedsPDF(n) == (n > cap))
            #expect(DocumentSizeLimit.exceedsPDF(n) == DocumentInbox.exceedsMaxFileSize(byteCount: n))
        }
    }

    @Test func B2844ThroughB2846TheSamePageAtPickerAndMemoryBoundaries() async throws {
        let bytes = try #require(ScannerExamples.page())
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try bytes.write(to: path, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: path) }
        let photo = try await InspectionPhoto.forCounting(bytes)
        let picked = try await InspectionPhoto.forCounting(path)
        #expect(photo.image.width == picked.image.width && photo.image.height == picked.image.height)
        let grid = try InspectionPhoto.forGrid(bytes)
        #expect(max(grid.image.width, grid.image.height) <= 384)
        let page = try await PrintedPage.prepare(bytes)
        let picker = try await PrintedPage.fromPicker(path)
        #expect(page.image.width == picker.image.width && page.image.height == picker.image.height)
        let a = try await PaperScan.prepare(bytes)
        let b = try await PaperScan.fromPicker(path)
        #expect(a.image == b.image)
        let shared = try ReadableThumbnail.decodedImage(bytes, limit: 300)
        let evidence = try ClaimPacket.decodedImage(bytes, limit: 300)
        #expect(shared.width == evidence.width && shared.height == evidence.height)
        var copy = PaperScan()
        try copy.appendBatch([a, b])
        let pdf = try await copy.pdf()
        #expect(try PaperScan.pageCount(pdf) == 2)
        #expect(throws: ClaimReviewError.unreadable) {
            _ = try ReadableThumbnail.decodedImage(Data())
        }
    }
}
