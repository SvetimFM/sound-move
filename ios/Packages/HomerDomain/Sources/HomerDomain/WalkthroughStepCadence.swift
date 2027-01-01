import Foundation

/// When `WalkthroughSessionEngine.beginStep` should actually send a step (docs/briefs/
/// core-1-guided-walkthrough.md W2: "send a step only when there are new frames, at most one in
/// flight, and at most one step every ~2 s"). Takes `now` as a parameter rather than reading
/// `Date()` itself, so the reducer stays as deterministic and testable as everything else in
/// this module.
public enum WalkthroughStepCadence {
    /// At most one step every ~2s (the brief's own figure) - bounds request rate (and so cost)
    /// regardless of how fast keyframes are sampled; ADR-0009's "cost per room is bounded by
    /// step cadence" reads directly off this constant.
    public static let minimumInterval: TimeInterval = 2.0

    /// `hasNewFrames`: at least one keyframe has arrived since the last step was sent - a step
    /// with nothing new to show the model would just repeat the last one's own guesses.
    /// `isStepInFlight`: at most one step at a time - a second call would race the first one's
    /// own application of its result onto the same session.
    public static func shouldSendStep(hasNewFrames: Bool, isStepInFlight: Bool, lastStepSentAt: Date?, now: Date) -> Bool {
        guard hasNewFrames, !isStepInFlight else { return false }
        guard let lastStepSentAt else { return true }
        return now.timeIntervalSince(lastStepSentAt) >= minimumInterval
    }
}
