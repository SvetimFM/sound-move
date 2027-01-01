import Synchronization

/// A video session has one preview lifetime. Keep only monotonic times
/// here, never images or callbacks. The serial analysis queue timestamps
/// inputs and reports successful feature prints. The UI starts and stops
/// the window and checks each result again before offering it to a run.
public final class CameraFrameWindow: Sendable {
    public typealias Instant = ContinuousClock.Instant
    public static let previewLimit: Duration = .seconds(10)
    public static let analysisLimit: Duration = .seconds(12)
    public static let maximumAge = 2.0
    /// Eight local analyses per second at most, independent of the
    /// camera rate and of the slower, separately limited online run.
    public static let analysisSpacing: Duration = .milliseconds(125)

    private struct State {
        var opened: Instant?
        var latest: Instant?
        var blurrySince: Instant?
        var lastAnalysis: Instant?
        var analyzedFrame: Instant?
        var previousResult: Instant?
        var waiting: [Instant] = []
        var stopped = false
    }
    private let state = Mutex(State())

    public init() {}

    @discardableResult public func begin(at now: Instant = .now) -> Bool {
        state.withLock { value in
            guard !value.stopped, value.opened == nil else { return false }
            value.opened = now
            return true
        }
    }

    public func stop() { state.withLock { $0.stopped = true } }

    /// Calculate age using the capture session's synchronization clock.
    /// Reject an untrusted value before conversion to a Duration.
    public func timestamp(age: Double, received: Instant = .now) -> Instant? {
        guard age.isFinite, (0...Self.maximumAge).contains(age) else { return nil }
        let captured = received - .seconds(age)
        return state.withLock { value in
            guard !value.stopped, let opened = value.opened, captured >= opened,
                  value.latest.map({ captured - $0 >= Self.analysisSpacing }) ?? true else { return nil }
            value.latest = captured
            value.analyzedFrame = nil
            return captured
        }
    }

    /// Called even when the picture is too blurry to use as a keyframe.
    /// A late response after the deadline cannot reset the clock.
    @discardableResult public func analyzed(_ captured: Instant, clear: Bool, at now: Instant = .now) -> Bool {
        state.withLock { value in
            guard !value.stopped, let last = value.lastAnalysis ?? value.opened,
                  value.latest == captured, value.previousResult != captured,
                  now >= captured, now >= last else { return false }
            guard now - last < Self.analysisLimit else {
                value.stopped = true
                return false
            }
            guard now - captured <= .seconds(Self.maximumAge) else { return false }
            value.lastAnalysis = now
            value.blurrySince = clear ? nil : (value.blurrySince ?? captured)
            value.analyzedFrame = clear ? captured : nil
            value.previousResult = captured
            return true
        }
    }

    public static let detailHint = "Hold still and check the light. Keep the edges in view."

    public func needsDetail(at now: Instant = .now) -> Bool {
        state.withLock { value in
            guard !value.stopped, let since = value.blurrySince, let last = value.lastAnalysis else { return false }
            return now - since >= .seconds(2) && now - last < .seconds(Self.maximumAge)
        }
    }

    public func healthy(at now: Instant = .now) -> Bool {
        state.withLock { value in
            guard !value.stopped, let last = value.lastAnalysis ?? value.opened else { return false }
            guard now - last < Self.analysisLimit else {
                value.stopped = true
                return false
            }
            return true
        }
    }

    /// Match the lens's four-element newest-first retention policy. The
    /// same analyzed sample cannot be queued twice, even on a second tap.
    public static let bufferLimit = 4
    public func enqueue(_ captured: Instant, at now: Instant = .now) -> Bool {
        state.withLock { value in
            guard !value.stopped, value.analyzedFrame == captured, let last = value.lastAnalysis,
                  now >= last, now - captured <= .seconds(Self.maximumAge) else { return false }
            value.analyzedFrame = nil
            if value.waiting.count >= Self.bufferLimit { value.waiting.removeFirst() }
            value.waiting.append(captured)
            return true
        }
    }

    /// If a consumer skips ahead, earlier members can never arrive later.
    public func take(_ captured: Instant, at now: Instant = .now) -> Bool {
        state.withLock { value in
            guard !value.stopped, let index = value.waiting.firstIndex(of: captured) else { return false }
            value.waiting.removeFirst(index + 1)
            return captured <= now && now - captured <= .seconds(Self.maximumAge)
        }
    }
}
