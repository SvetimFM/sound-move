import CoreGraphics
import Foundation
import HomerDomain
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import HomerData

@Suite(.serialized) struct ScannerExamplesTests {
    private static let lines: PrintedPage.Reader = { source in
        guard source.width == 1350 && source.height == 800 else { throw PrintedListIssue.image }
        return ["2 Chairs", "4 Platos", "3 Lamps"].enumerated().map { index, text in
            PrintedPage.Detection(
                reading: .init(text, confidence: 0.95),
                bounds: CGRect(x: 0.04, y: 0.76 - 0.21 * CGFloat(index), width: 0.29, height: 0.1))
        }
    }

    @Test func B2665UseRealPixelsAndAnActualLabelWithNoHousehold() async throws {
        let page = try #require(ScannerExamples.page())
        let copy = try await PrintedPage.prepare(page)
        let read = try await copy.read(using: Self.lines)
        #expect(read.list.checked.isEmpty && read.strips.count == 3)
        for row in read.list.rows {
            let strip = try #require(read.strips[row.id])
            #expect(strip.width > 350 && strip.height >= 80)
            #expect(try Self.range(strip) == [true, true])
        }
        let label = try ScannerExamples.label(UUID())
        #expect(label.width == 576 && label.height == 864)
        let code = try #require(label.cropping(to: CGRect(x: 110, y: 446, width: 350, height: 330)))
        #expect(try Self.range(code) == [true, true])
        let result = try await ScannerExamples.check(
            pageReader: Self.lines,
            labelReader: { picture in
                guard picture.width == 576 && picture.height == 864 else { throw PrintedListIssue.image }
                return [BoxQRCode.encode(boxId: UUID())]
            })
        guard case .read(let paper) = result.paper else { Issue.record("Expected the three generated rows"); return }
        #expect(paper.complete && result.label == .different)
        #expect(result.jpeg == .opened)
    }

    private static func range(_ source: CGImage) throws -> [Bool] {
        var pixels = Array(repeating: UInt8(127), count: source.width * source.height)
        try pixels.withUnsafeMutableBytes { buffer in
            let ctx = try #require(CGContext(
                data: buffer.baseAddress, width: source.width, height: source.height,
                bitsPerComponent: 8, bytesPerRow: source.width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            ctx.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
        }
        return [pixels.filter { $0 < 40 }.count > 150, pixels.filter { $0 > 210 }.count > 150]
    }

    @Test func B2666DecoderMustMatchTheKnownPatternAndContainer() throws {
        #expect(ScannerExamples.roundTrip(nil, type: .jpeg) == .noImage)
        #expect(ScannerExamples.inspect(Data(), type: .jpeg) == .decoding)
        let sample = try #require(ScannerExamples.pattern())
        #expect(ScannerExamples.roundTrip(sample, type: .jpeg) == .opened)
        let blank = try #require(CGContext(
            data: nil, width: 640, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for gray: CGFloat in [0, 0.5, 1] {
            blank.setFillColor(CGColor(gray: gray, alpha: 1))
            blank.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
            #expect(ScannerExamples.roundTrip(blank.makeImage(), type: .jpeg) == .decoding)
        }
        let bytes = NSMutableData()
        let output = try #require(CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, sample, nil)
        try #require(CGImageDestinationFinalize(output))
        #expect(ScannerExamples.inspect(bytes as Data, type: .jpeg) == .decoding)
        #expect(ScannerExamples.inspect(bytes as Data, type: .heic) == .decoding)
    }

    @Test func B2667IndependentFailuresNeverImplyTheCameraOrListWorked() async throws {
        let bad = try await ScannerExamples.check(
            pageReader: { _ in throw PrintedListIssue.unavailable },
            labelReader: { _ in throw PrintedListIssue.unavailable })
        #expect(bad.paper == .unavailable && bad.label == .unavailable && bad.jpeg == .opened)
        let empty = try await ScannerExamples.check(pageReader: { _ in [] }, labelReader: { _ in [] })
        #expect(empty.paper == .noLines && empty.label == .different)
        let busy = try await ScannerExamples.check(
            pageReader: { _ in throw PrintedListIssue.busy },
            labelReader: { _ in try await Task.sleep(for: .milliseconds(140)); return [] },
            timeout: .milliseconds(10))
        #expect(busy.paper == .busy && busy.label == .timeout)
        try await Task.sleep(for: .milliseconds(180))
        let retry = try await ScannerExamples.check(
            pageReader: { _ in try await Task.sleep(for: .milliseconds(140)); return [] },
            labelReader: { _ in [] }, timeout: .milliseconds(10))
        #expect(retry.paper == .timeout && retry.label == .different)
        await #expect(throws: CancellationError.self) {
            try await ScannerExamples.check(
                pageReader: { _ in throw CancellationError() },
                labelReader: { _ in Issue.record("Read a label after cancellation"); return [] })
        }
    }

    /// Explicit acceptance mode. An unavailable service is a failure.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["HOMER_VERIFY_SCANS"] == "1"))
    func B2668RunEachLocalCheckThroughAppleServices() async throws {
        let result = try await ScannerExamples.run()
        print("On-device samples", result.paper, result.label, result.jpeg, result.heic)
        if case .read(let matches) = result.paper {
            #expect(matches.complete)
        } else { Issue.record("No complete Apple Vision inventory reading") }
        #expect(result.label == .matched)
        #expect(result.jpeg == .opened)
        #expect(result.heic == .opened)
    }
}
