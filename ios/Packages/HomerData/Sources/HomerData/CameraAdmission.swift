/// One presentation in one window. A permission alert can make the
/// scene inactive. Wait through the alert but end any running camera
/// that becomes inactive. A retired presentation cannot be reused.
public struct CameraAdmission: Sendable, Equatable {
    public enum Scene: Sendable { case active, inactive, background }
    public enum Access: Sendable { case ask, allowed, denied, restricted, unavailable }
    public enum Exit: Sendable { case denied, restricted, unavailable, interrupted, background }
    public enum Action: Equatable, Sendable {
        case wait, ask, present, finish(Exit)
    }

    private enum Stage: Sendable { case waiting, requesting, returned, presenting, stopped }
    private var stage = Stage.waiting

    public init() {}

    public var requesting: Bool { stage == .requesting }
    public var presenting: Bool { stage == .presenting }

    public mutating func advance(_ scene: Scene, access: Access, returned: Bool = false) -> Action {
        guard stage != .stopped else { return .wait }
        if scene == .background { return end(.background) }
        if returned {
            guard stage == .requesting else { return .wait }
            stage = .returned
        }
        if stage == .requesting { return .wait }
        if scene != .active {
            return stage == .presenting ? end(.interrupted) : .wait
        }
        switch access {
        case .ask:
            guard stage == .waiting else { return end(.unavailable) }
            stage = .requesting
            return .ask
        case .allowed:
            guard stage != .presenting else { return .wait }
            stage = .presenting
            return .present
        case .denied: return end(.denied)
        case .restricted: return end(.restricted)
        case .unavailable: return end(.unavailable)
        }
    }

    public mutating func stop() { stage = .stopped }

    private mutating func end(_ issue: Exit) -> Action {
        stop()
        return .finish(issue)
    }
}

/// Poll local readiness independently of authorization and typed counts.
/// Neither a running session nor a rendering layer alone is sufficient.
public struct CameraPreviewCheck: Sendable {
    public enum Result: Sendable { case wait, ready, stopped, interrupted, unavailable }
    private let deadline: ContinuousClock.Instant
    public private(set) var showing = false
    private var stopped = false

    public init(at now: ContinuousClock.Instant = .now) {
        deadline = now + CameraFrameWindow.previewLimit
    }

    public mutating func check(
        active: Bool, running: Bool, rendering: Bool, healthy: Bool,
        at now: ContinuousClock.Instant = .now
    ) -> Result {
        if stopped { return .stopped }
        if !active {
            stopped = true
            return .interrupted
        }
        if showing {
            if running && rendering && healthy { return .wait }
        } else if now < deadline {
            guard running && rendering else { return .wait }
            showing = true
            return .ready
        }
        stopped = true
        return .unavailable
    }
}
