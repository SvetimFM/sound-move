import Foundation
import Testing

@testable import HomerData

@Suite struct CameraFrameWindowTests {
    @Test func B2817NoQueuedPictureFromBeforePreview() {
        let window = CameraFrameWindow()
        let open = ContinuousClock.now
        #expect(window.timestamp(age: 0, received: open) == nil)
        #expect(!window.healthy(at: open))
        #expect(window.begin(at: open))
        #expect(!window.begin(at: open))
        #expect(window.timestamp(age: 0.4, received: open + .milliseconds(200)) == nil)
        #expect(!window.enqueue(open, at: open))
        #expect(!window.take(open, at: open))
        #expect(window.timestamp(age: 0, received: open) == open)
        #expect(window.analyzed(open, clear: true, at: open))
        #expect(window.enqueue(open, at: open))
        #expect(!window.enqueue(open, at: open))
        #expect(!window.analyzed(open, clear: true, at: open))
        #expect(window.take(open, at: open))
        #expect(!window.take(open, at: open))
    }

    @Test func B2818AQueuedPictureCannotAnswerALaterTap() throws {
        let window = CameraFrameWindow()
        let preview = ContinuousClock.now
        let tap = preview + .seconds(1)
        let after = tap + .milliseconds(125)
        window.begin(at: preview)
        let older = try #require(window.timestamp(age: 0.25, received: after))
        #expect(older == tap - .milliseconds(125))
        #expect(window.analyzed(older, clear: true, at: after))
        let first = WalkthroughSample(jpegData: Data([1]), captured: older)
        #expect(first.captured < tap)
        let fresh = try #require(window.timestamp(age: 0.0625, received: after))
        let second = WalkthroughSample(jpegData: Data([2]), captured: fresh)
        #expect(second.captured > tap)
        #expect(!window.enqueue(older, at: after))
    }

    @Test func B2819InvalidClocksAndStaleSamplesCannotOpenTheWindow() {
        let window = CameraFrameWindow()
        let start = ContinuousClock.now
        let now = start + .seconds(5)
        window.begin(at: start)
        for age in [Double.nan, .infinity, -.infinity, -0.000001, .greatestFiniteMagnitude, 2.001] {
            #expect(window.timestamp(age: age, received: now) == nil)
        }
        let then = now - .seconds(2)
        #expect(window.timestamp(age: 2, received: now) == then)
        #expect(window.timestamp(age: 2, received: now) == nil)
        #expect(window.timestamp(age: 2, received: now - .milliseconds(1)) == nil)
        #expect(window.analyzed(then, clear: true, at: now))
        #expect(!window.enqueue(then, at: now + .milliseconds(1)))
        #expect(window.timestamp(age: 0, received: now) == now)
        #expect(window.analyzed(now, clear: true, at: now))
        #expect(window.enqueue(now, at: now))
        #expect(!window.take(now, at: now + .seconds(3)))
        #expect(!window.take(now, at: now))
    }

    @Test func B2820AndB2821AnalysisMustContinue() {
        let opened = ContinuousClock.now
        let limit = CameraFrameWindow.analysisLimit
        let silent = CameraFrameWindow()
        silent.begin(at: opened)
        #expect(silent.healthy(at: opened + limit - .milliseconds(1)))
        #expect(!silent.healthy(at: opened + limit))
        #expect(!silent.begin(at: opened + limit))
        #expect(silent.timestamp(age: 0, received: opened + limit) == nil)

        let late = CameraFrameWindow()
        late.begin(at: opened)
        let deadline = opened + limit
        #expect(late.timestamp(age: 0, received: deadline) == deadline)
        #expect(!late.analyzed(deadline, clear: true, at: deadline))
        #expect(!late.healthy(at: deadline))

        let blurry = CameraFrameWindow()
        blurry.begin(at: opened)
        for tick in 1...15 {
            let time = opened + .seconds(tick * 2)
            #expect(blurry.timestamp(age: 0, received: time) == time)
            #expect(blurry.analyzed(time, clear: false, at: time))
            #expect(blurry.healthy(at: time))
            #expect(!blurry.take(time, at: time))
        }
        #expect(!blurry.healthy(at: opened + .seconds(30) + limit))
    }

    @Test func B2822SkipDroppedFramesAndExpireBuffersOnStop() {
        let window = CameraFrameWindow()
        let opened = ContinuousClock.now
        window.begin(at: opened)
        let times = (0...7).map { opened + .milliseconds($0 * 125) }
        for time in times {
            #expect(window.timestamp(age: 0, received: time) == time)
            #expect(window.analyzed(time, clear: true, at: time))
            #expect(window.enqueue(time, at: time))
        }
        #expect(CameraFrameWindow.bufferLimit == 4)
        #expect(!window.take(times[3], at: times[7]))
        #expect(window.take(times[5], at: times[7]))
        #expect(!window.take(times[4], at: times[7]))
        window.stop()
        #expect(!window.take(times[6], at: times[7]))
        #expect(!window.take(times[7], at: times[7]))
        #expect(!window.healthy(at: times[7]))
        #expect(window.timestamp(age: 0, received: opened + .seconds(1)) == nil)
        #expect(!window.begin(at: opened + .seconds(1)))
    }
}

extension CameraFrameWindowTests {
    @Test func B2833NoBlurryImageCanQueueAndTipsClearOnRecovery() {
        let start = ContinuousClock.now
        let camera = CameraFrameWindow()
        camera.begin(at: start)
        for i in 0...20 {
            let time = start + .milliseconds(125 * i)
            #expect(camera.timestamp(age: 0, received: time) == time)
            #expect(camera.analyzed(time, clear: false, at: time))
            #expect(camera.healthy(at: time))
            #expect(camera.needsDetail(at: time) == (i >= 16))
            #expect(!camera.enqueue(time, at: time))
            #expect(!camera.take(time, at: time))
        }
        #expect(!camera.needsDetail(at: start + .seconds(5)))
        let clear = start + .seconds(6)
        #expect(camera.timestamp(age: 0, received: clear) == clear)
        #expect(camera.analyzed(clear, clear: true, at: clear))
        #expect(!camera.needsDetail(at: clear))
        #expect(camera.enqueue(clear, at: clear))
        #expect(camera.take(clear, at: clear))
        camera.stop()
        #expect(!camera.needsDetail(at: clear))
    }
}
