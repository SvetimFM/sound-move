import Observation

/// One non-restartable counter per camera session. The camera owns the
/// short delivery window. The receiver has neither a frame nor a run.
@Observable @MainActor public final class LocalCounter: CameraIntake {
    public enum Phase: Equatable {
        case listening, stopped, interrupted, denied, unavailable
        public var title: String {
            switch self {
            case .listening: "Live preview"
            case .stopped: "Camera stopped"
            case .interrupted: "Camera paused after an interruption"
            case .denied: "Camera access is off. You can allow Camera Check in Settings."
            case .unavailable: "Camera or frame analysis unavailable. Try the generated examples."
            }
        }
    }
    public private(set) var phase = Phase.listening
    public private(set) var steady = 0
    public private(set) var change = 0
    public var sampling: Bool { phase == .listening }
    public var count: Int { steady + change }

    public init() {}

    @discardableResult public func offer(_ sample: WalkthroughSample) -> Bool {
        guard sampling, sample.usable else { return false }
        if sample.steady { steady += 1 } else { change += 1 }
        return true
    }

    public func cameraUnavailable(denied: Bool) {
        if sampling { phase = denied ? .denied : .unavailable }
    }

    public func pause() {
        if sampling { phase = .interrupted }
    }

    public func stop() {
        if sampling { phase = .stopped }
    }
}
