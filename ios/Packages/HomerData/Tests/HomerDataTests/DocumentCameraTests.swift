import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import HomerData

@MainActor @Suite struct DocumentCameraTests {
    private func picture(_ width: Int = 320, _ height: Int = 240) throws -> DocumentCameraPicture {
        let drawing = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        drawing.clear(CGRect(x: 0, y: 0, width: width, height: height))
        return .init(try #require(drawing.makeImage()), orientation: .up)
    }

    @Test func B2701OnlyOneCallbackWinsEvenWhenTheViewGoesAway() async {
        let cancelled = DocumentCameraDelivery()
        cancelled.stop()
        #expect(!cancelled.take())
        let gate = DocumentCameraDelivery()
        let wins = await withTaskGroup(of: Int.self) { group in
            for _ in 0..<32 { group.addTask { gate.take() ? 1 : 0 } }
            var wins = 0
            for await n in group { wins += n }
            return wins
        }
        #expect(wins == 1)
        gate.stop()
        #expect(!gate.take())
    }

    @Test func B2702AndB2704RejectTheWholeBatchBeforeRequestingPixels() async throws {
        for count in [-1, 0, 2, 8, 9, Int.max] {
            var accessed = 0
            let batch = DocumentCameraBatch(count: count) { _ in
                accessed += 1
                throw DocumentCameraIssue.interrupted
            }
            let issue: DocumentCameraIssue = count <= 0 ? .missing : .onePage
            await #expect(throws: issue) { try await batch.inventory() }
            let full: DocumentCameraIssue = count <= 0 ? .missing : .remaining(1)
            await #expect(throws: full) { try await batch.paperwork(remaining: 1) }
            if count > 0 {
                await #expect(throws: PaperScan.Failure.tooMany) { try await batch.paperwork(remaining: 0) }
                await #expect(throws: PaperScan.Failure.tooMany) { try await batch.paperwork(remaining: 9) }
            }
            #expect(accessed == 0)
        }
    }

    @Test func B2704OrderedCapacityAndB2707AllOrNone() async throws {
        var calls = [Int]()
        let batch = DocumentCameraBatch(count: 8) { index in
            calls.append(index)
            return try picture(180 + index * 10, 120)
        }
        let pages = try await batch.paperwork(remaining: 8)
        #expect(calls == Array(0..<8))
        #expect(pages.count == 8)
        #expect(Set(pages.map(\.id)).count == 8)
        for (i, page) in pages.enumerated() {
            let image = try ClaimPacket.decodedImage(page.image)
            #expect(image.width == 180 + i * 10)
        }
        var scan = PaperScan()
        try scan.add(pages[0])
        scan.rotate(pages[0].id)
        #expect(throws: PaperScan.Failure.empty) { try scan.appendBatch([]) }
        #expect(throws: PaperScan.Failure.tooMany) { try scan.appendBatch(pages) }
        #expect(throws: PaperScan.Failure.unreadable) { try scan.appendBatch([pages[1], pages[0]]) }
        #expect(throws: PaperScan.Failure.unreadable) { try scan.appendBatch([pages[1], pages[1]]) }
        #expect(scan.pages.count == 1 && scan.pages[0].quarterTurns == 1)
        try scan.appendBatch(Array(pages.dropFirst()))
        #expect(scan.pages.map(\.id) == pages.map(\.id))
        #expect(scan.pages[0].quarterTurns == 1)
    }

    @Test func B2705BoundThePageAndReplaceTransparencyWithWhite() async throws {
        let batch = DocumentCameraBatch(count: 1) { _ in try picture(3000, 1200) }
        let page = try await batch.inventory()
        #expect(page.image.width == 2500 && page.image.height == 1000)
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { raw in
            let surface = try #require(CGContext(
                data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            surface.draw(page.image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        #expect(pixel.allSatisfy { $0 > 245 })
    }

    @Test func B2706BoundedLibraryInputAndNoPathsInErrors() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("PRIVATE-address-never-print.jpg")
        for data in [Data(), Data("not an image".utf8)] {
            try data.write(to: file)
            await #expect(throws: PaperScan.Failure.unreadable) { try await PaperScan.fromPicker(file) }
        }
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: UInt64(PaperScan.inputLimit + 1))
        try handle.close()
        await #expect(throws: PaperScan.Failure.tooLarge) { try await PaperScan.fromPicker(file) }
        try FileManager.default.removeItem(at: file)
        let source = try await PaperScan.prepare(picture(648, 864)).image
        try source.write(to: file)
        let prepared = try await PaperScan.fromPicker(file)
        let image = try ClaimPacket.decodedImage(prepared.image)
        #expect(image.height == 864 && image.width == 648)
        #expect(try Data(contentsOf: file) == source)
        #expect(!PaperScan.Failure.unreadable.localizedDescription.contains("PRIVATE"))
    }

    @Test func B2707NoLaterPageReadAfterFailureOrCancellation() async throws {
        var visited = [Int]()
        let interrupted = DocumentCameraBatch(count: 5) { index in
            visited.append(index)
            if index == 2 { throw CocoaError(.fileReadUnknown) }
            return try picture()
        }
        await #expect(throws: DocumentCameraIssue.missing) { try await interrupted.paperwork(remaining: 8) }
        #expect(visited == [0, 1, 2])
        visited = []
        let cancelled = DocumentCameraBatch(count: 3) { index in
            visited.append(index)
            withUnsafeCurrentTask { $0?.cancel() }
            return try picture()
        }
        let operation = Task { try await cancelled.paperwork(remaining: 3) }
        await #expect(throws: CancellationError.self) { try await operation.value }
        #expect(visited == [0])
    }
}
