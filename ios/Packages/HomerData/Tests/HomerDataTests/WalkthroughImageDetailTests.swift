import CoreVideo
import Foundation
import Testing

@testable import HomerData

@Suite struct WalkthroughImageDetailTests {
    private typealias Decision = WalkthroughKeyframeDecision
    private func score(width: Int = 128, height: Int = 96, padding: Int = 0,
                       pixel: (Int, Int) -> UInt8) throws -> Double {
        let stride = width + padding
        var plane = [UInt8](repeating: 255, count: stride * height)
        for y in 0..<height {
            for x in 0..<width { plane[y * stride + x] = pixel(x, y) }
        }
        return try plane.withUnsafeBytes { raw in
            try #require(WalkthroughImageDetail.score(raw, width: width, height: height, bytesPerRow: stride))
        }
    }

    @Test(arguments: [1, 2, 4, 8, 16, 32])
    func B2825B2826ShelfEdgesAndQuarterTurn(period: Int) throws {
        for phase in 0..<4 {
            let shelf = try score(padding: 15) { _, y in ((y + phase) / period).isMultiple(of: 2) ? 30 : 225 }
            let upright = try score(width: 96, height: 128) { x, _ in ((x + phase) / period).isMultiple(of: 2) ? 30 : 225 }
            #expect(shelf == upright)
            #expect(!Decision.isBlurry(sharpness: shelf))
            #expect(!Decision.isBlurry(sharpness: upright))
            #expect(!Decision.shouldCaptureKeyframe(trigger: nil, sharpness: shelf))
            #expect(Decision.shouldCaptureKeyframe(trigger: .sceneChange(distance: 1), sharpness: upright))
        }
    }

    @Test func B2827NoDetailInFlatNoiseOrSoftGradient() throws {
        let dark = try score(width: 99, padding: 81) { _, _ in 0 }
        let light = try score(width: 71, padding: 16) { _, _ in 255 }
        let gradient = try score { x, y in UInt8(x + y) }
        let flat = try score { x, y in UInt8(122 + (x * y + x + 2 * y) % 12) }
        #expect(dark == 0 && light == 0)
        for value in [dark, light, gradient, flat] {
            #expect(Decision.isBlurry(sharpness: value))
            #expect(!Decision.shouldCaptureKeyframe(trigger: .holdStill(duration: 12), sharpness: value))
        }
    }

    private func buffer(_ format: OSType, width: Int, height: Int) throws -> CVPixelBuffer {
        var frame: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, width, height, format, nil, &frame)
        try #require(status == kCVReturnSuccess)
        return try #require(frame)
    }

    private func fill(_ frame: CVPixelBuffer, horizontal: Bool, edges: Bool) throws {
        try #require(CVPixelBufferLockBaseAddress(frame, []) == kCVReturnSuccess)
        defer { CVPixelBufferUnlockBaseAddress(frame, []) }
        for plane in 0..<2 {
            let pixels = try #require(CVPixelBufferGetBaseAddressOfPlane(frame, plane))
            let stride = CVPixelBufferGetBytesPerRowOfPlane(frame, plane)
            let rows = CVPixelBufferGetHeightOfPlane(frame, plane)
            let width = CVPixelBufferGetWidthOfPlane(frame, plane)
            for y in 0..<rows {
                for x in 0..<stride {
                    let color: UInt8
                    if plane == 0 && x < width {
                        let axis = horizontal ? y : x
                        color = edges && !(axis / 8).isMultiple(of: 2) ? 220 : 33
                    } else { color = (x + y).isMultiple(of: 2) ? 0 : 255 }
                    pixels.storeBytes(of: color, toByteOffset: y * stride + x, as: UInt8.self)
                }
            }
        }
    }

    @Test(arguments: [kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                      kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
    func B2828CoreVideoLumaInBothOrientations(format: OSType) throws {
        let wide = try buffer(format, width: 170, height: 82)
        let tall = try buffer(format, width: 82, height: 170)
        try fill(wide, horizontal: true, edges: true)
        try fill(tall, horizontal: false, edges: true)
        let a = try #require(WalkthroughImageDetail.measure(wide))
        let b = try #require(WalkthroughImageDetail.measure(tall))
        #expect(a == b)
        #expect(!Decision.isBlurry(sharpness: a))
        try fill(wide, horizontal: true, edges: false)
        #expect(WalkthroughImageDetail.measure(wide) == 0)
    }

    @Test func B2829RejectFormatAndInvalidGeometry() throws {
        let rgb = try buffer(kCVPixelFormatType_32BGRA, width: 32, height: 32)
        #expect(WalkthroughImageDetail.measure(rgb) == nil)
        let data = [UInt8](repeating: 88, count: 256)
        data.withUnsafeBytes { raw in
            for (w, h, stride) in [(0, 0, 0), (4, 4, 4), (9, 9, 8), (16, 16, 17), (16, 17, 16),
                                   (Int.max, 99, Int.max), (9, Int.max, 12), (9, 10, Int.max)] {
                #expect(WalkthroughImageDetail.score(raw, width: w, height: h, bytesPerRow: stride) == nil)
            }
            #expect(WalkthroughImageDetail.score(raw, width: 16, height: 16, bytesPerRow: 16) == 0)
        }
    }

    @Test func B2830NoNonfiniteOrNegativeTrigger() {
        for invalid in [Double.nan, .infinity, -.infinity, -1] {
            #expect(Decision.isBlurry(sharpness: invalid))
            #expect(Decision.isBlurry(sharpness: 1, threshold: invalid))
            #expect(!Decision.isSceneChange(distance: Float(invalid)))
            #expect(!Decision.isSceneChange(distance: 1, threshold: Float(invalid)))
            #expect(!Decision.hasHeldStill(duration: invalid))
            #expect(!Decision.hasHeldStill(duration: 1, threshold: invalid))
        }
    }

    @Test func B2831HoldUsesAcquisitionTimeAndResetsOnFailure() {
        let start = ContinuousClock.now
        var hold = WalkthroughHold()
        #expect(hold.measure(at: start) == 0)
        #expect(!Decision.hasHeldStill(duration: hold.measure(at: start + .milliseconds(599))))
        #expect(Decision.hasHeldStill(duration: hold.measure(at: start + .milliseconds(600))))
        hold.reset()
        #expect(hold.measure(at: start + .seconds(10)) == 0)
        #expect(hold.measure(at: start) == 0)
    }

    @Test(arguments: [24, 30, 60, 120, 240])
    func B2832CapsAnalysisAndNeverReplaysDroppedInput(hz: Int) {
        let start = ContinuousClock.now
        let session = CameraFrameWindow()
        session.begin(at: start)
        var admitted = 0
        for i in 0..<hz {
            let time = start + .seconds(Double(i) / Double(hz))
            if let stamp = session.timestamp(age: 0, received: time) {
                admitted += 1
                #expect(session.analyzed(stamp, clear: true, at: time))
            }
        }
        #expect((6...8).contains(admitted))
        #expect(session.timestamp(age: 0.5, received: start + .seconds(1)) == nil)
        #expect(session.timestamp(age: 0, received: start + .seconds(2)) != nil)
    }
}
