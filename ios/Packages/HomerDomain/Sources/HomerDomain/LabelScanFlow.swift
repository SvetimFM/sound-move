import Foundation

/// A single VisionKit attempt. An in-flight permission decision cannot
/// turn the camera on after a switch to paper, a dismissal or backgrounding.
public struct LabelScanFlow: Equatable, Sendable {
    /// The coordinator decides how a value arrived. Updating a SwiftUI
    /// callback cannot turn automatic detection into a deliberate tap.
    public enum Input: Sendable, Equatable { case batch, tapQR, sticker }

    public func accepts(_ token: UUID, from source: Input, for expected: Input) -> Bool {
        source == expected && accepts(token)
    }

    public enum Problem: Equatable, Sendable {
        case unsupported, denied, restricted, unavailable
        public var message: String {
            switch self {
            case .unsupported: "This device can’t read labels with the camera."
            case .denied: "Camera access is off. To use the reader, allow access in Settings."
            case .restricted: "Camera use is restricted on this device."
            case .unavailable: "The label camera is unavailable. Try again or use the printed number."
            }
        }
        public var canRetry: Bool { self == .unavailable || self == .denied }
    }

    public enum Phase: Equatable, Sendable {
        case ready, requesting, authorized, reading, paused, failed(Problem)
    }
    public private(set) var phase = Phase.ready
    public private(set) var attempt = UUID()
    public init() {}

    public mutating func start() {
        switch phase {
        case .ready, .paused: break
        case .failed(let problem) where problem.canRetry: break
        default: return
        }
        attempt = UUID()
        phase = .requesting
    }

    public mutating func permission(_ error: Problem?, for token: UUID, active: Bool) {
        guard token == attempt, phase == .requesting else { return }
        if let error { phase = .failed(error) }
        else { phase = active ? .reading : .authorized }
    }

    public func accepts(_ token: UUID) -> Bool {
        token == attempt && phase == .reading
    }

    public mutating func unavailable(for token: UUID) {
        if accepts(token) { phase = .failed(.unavailable) }
    }

    public mutating func activated() {
        if phase == .authorized { phase = .reading }
    }

    public mutating func resigned() {
        if phase == .reading { pause() }
    }

    public mutating func pause() {
        switch phase {
        case .reading, .requesting, .authorized:
            attempt = UUID()
            phase = .paused
        default: break
        }
    }
}
