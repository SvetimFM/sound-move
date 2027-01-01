import Foundation

/// Acquisition time, before any slow analysis or hop to the main actor.
/// The continuous stamp orders the sample against an explicit prompt tap.
/// The civil time travels with a photo if the person eventually keeps it.
public struct WalkthroughSample: Sendable {
    public let jpegData: Data
    public let takenAt: Date
    public let captured: ContinuousClock.Instant
    public let steady: Bool

    public init(jpegData: Data, takenAt: Date = Date(), captured: ContinuousClock.Instant = .now, steady: Bool = false)
    {
        self.jpegData = jpegData
        self.takenAt = takenAt
        self.captured = captured
        self.steady = steady
    }
}

/// Shared camera admission for room walkthroughs and single cartons.
/// The AV session cannot change the user's confirmation or online scope.
@MainActor public protocol CameraIntake: AnyObject {
    var sampling: Bool { get }
    @discardableResult func offer(_ sample: WalkthroughSample) -> Bool
    func cameraUnavailable(denied: Bool)
    func pause()
}

extension WalkthroughSample {
    var usable: Bool { !jpegData.isEmpty && jpegData.count <= 12 * 1024 * 1024 }
    func wanted(afterChange: Bool, requested: Bool) -> Bool {
        !steady || afterChange || requested
    }
}
