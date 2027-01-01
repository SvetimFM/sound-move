/// One presentation of a local or live camera. Authorization, start,
/// capture and teardown callbacks can arrive long after the view goes
/// away. Never reuse a terminal state for another presentation.
public struct CameraSessionState: Equatable, Sendable {
    public enum Stage: CaseIterable, Sendable {
        case idle, authorizing, preparing, starting, preview, takingPhoto, stopped
    }
    public private(set) var stage: Stage = .idle
    public init() {}

    @discardableResult
    public mutating func enter(_ next: Stage) -> Bool {
        guard stage != .stopped else { return false }
        switch (stage, next) {
        case (_, .stopped), (.idle, .authorizing), (.authorizing, .preparing),
            (.preparing, .starting), (.starting, .preview), (.preview, .takingPhoto):
            stage = next
            return true
        default: return false
        }
    }
}
