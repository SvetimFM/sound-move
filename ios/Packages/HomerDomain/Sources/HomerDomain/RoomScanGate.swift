import Synchronization

/// A single RoomPlan attempt. UIKit teardown, an interruption and the two
/// synchronous delegate calls can race. No Apple objects cross this boundary.
public final class RoomScanGate: Sendable {
    public enum Problem: Error, Equatable, Sendable {
        case unsupported, denied, restricted, unavailable, interrupted, tracking, tooLarge, tooHot, insufficient, timeout, unknown

        public var title: String {
            switch self {
            case .unsupported: "Room scanning isn’t available"
            case .denied, .restricted: "Camera access is off"
            case .unavailable: "The room camera couldn’t start"
            case .interrupted: "The scan stopped"
            case .tracking: "The camera lost its place"
            case .tooLarge: "Try a smaller area"
            case .tooHot: "Give the device time to cool"
            case .insufficient: "The scan needs another view"
            case .timeout: "Processing took too long"
            case .unknown: "The scan couldn’t finish"
            }
        }

        public var guidance: String {
            switch self {
            case .unsupported: "Scanning needs a device with LiDAR and RoomPlan support. You can still add items by hand or from a list."
            case .denied: "Allow camera access in Settings to scan. You can also add items by hand or from a list."
            case .restricted: "Camera use is restricted on this device. Add items by hand or from a list."
            case .tracking: "Try again in an evenly lit room. Keep the furniture in view and move the camera slowly."
            case .tooLarge: "Scan one part of the room at a time. Check for repeats between scans."
            case .tooHot: "Stop scanning for now. Try again once the device cools down."
            case .insufficient: "Try another pass. Show the edges of the furniture and its surroundings in good light."
            case .unavailable: "Try again or go back to the room and choose Count with Quick picks."
            case .interrupted, .timeout, .unknown: "You can start again or add items by hand. Earlier saved scans are still available."
            }
        }

        public var canRetry: Bool {
            switch self {
            case .unsupported, .restricted, .tooHot: false
            default: true
            }
        }
    }

    public enum Decision: Equatable, Sendable {
        case ignore, accept, report(Problem)
    }

    private enum Phase: Sendable { case ready, preparing, capturing, finishing, processing, ended }
    private let phase = Mutex(Phase.ready)

    public init() {}

    /// Keep only the state here. The synchronous caller owns any camera
    /// objects. Never hold the lock while constructing a platform view.
    /// Cancellation during construction wins even if the session is missing.
    public func open<Camera>(
        blockedBy issue: Problem? = nil, prepare: () -> Camera?
    ) throws(Problem) -> Camera? {
        let first = phase.withLock { state in
            guard state == .ready else { return false }
            state = issue == nil ? .preparing : .ended
            return true
        }
        guard first else { return nil }
        if let issue { throw issue }
        let camera = prepare()
        let available = camera != nil
        let current = phase.withLock { state in
            guard state == .preparing else { return false }
            state = available ? .capturing : .ended
            return true
        }
        guard current else { return nil }
        guard let camera else { throw .unavailable }
        return camera
    }

    /// Supplied readings don't need a camera.
    public func start() -> Bool {
        (try? open { true }) == true
    }

    /// Only this transition may request the normal stop that produces data.
    public func finish() -> Bool {
        phase.withLock { state in
            guard state == .capturing else { return false }
            state = .finishing
            return true
        }
    }

    /// Cancel first, then stop the camera only if a stop is still owed.
    @discardableResult
    public func cancel() -> Bool {
        phase.withLock { state in
            defer { state = .ended }
            return state == .capturing
        }
    }

    public func shouldProcess(_ error: Problem?) -> Decision {
        phase.withLock { state in
            guard state == .capturing || state == .finishing else { return .ignore }
            if let error {
                state = .ended
                return .report(error)
            }
            guard state == .finishing else {
                state = .ended
                return .report(.interrupted)
            }
            state = .processing
            return .accept
        }
    }

    public func didProcess(_ error: Problem?) -> Decision {
        phase.withLock { state in
            guard state != .ended && state != .ready && state != .preparing else { return .ignore }
            defer { state = .ended }
            if let error { return .report(error) }
            return state == .processing ? .accept : .report(.interrupted)
        }
    }
}
