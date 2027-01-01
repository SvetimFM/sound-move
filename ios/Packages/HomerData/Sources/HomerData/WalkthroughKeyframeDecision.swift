import Foundation

/// What made a candidate keyframe worth considering - computed from the live video feed
/// (`WalkthroughCaptureController`, Vision feature-print distance for scene change, a hold-still
/// timer) and handed to `shouldCaptureKeyframe` below, which is the one place the actual decision
/// is made (docs/briefs/core-1-guided-walkthrough.md W2: "put the scene-change and blur
/// decisions behind testable functions where you can" - the camera needs a device, this doesn't).
public enum WalkthroughKeyframeTrigger: Sendable, Equatable {
    /// The latest frame's Vision feature print is at least this far from the last keyframe's own
    /// - the view has changed enough to be worth a fresh look.
    case sceneChange(distance: Float)
    /// The camera has stayed on roughly the same scene for at least this long - the user is
    /// deliberately holding still (for example after following a "hold still" guidance prompt),
    /// which is worth a keyframe even with no scene change to trigger one.
    case holdStill(duration: TimeInterval)
}

/// Whether a sampled video frame becomes a keyframe (docs/briefs/core-1-guided-walkthrough.md
/// W2 "Keyframes"): on scene change or after a hold-still, and never a blurry frame. Pure and
/// deterministic - no camera, no Vision framework call, no clock read - so it is fully covered
/// by `pnpm ios:test` even though nothing that produces its inputs can be.
public enum WalkthroughKeyframeDecision {
    /// Provisional starting threshold. Verify with the actual Vision
    /// revision, camera and household scenes before making a claim.
    public static let defaultSceneChangeThreshold: Float = 0.9
    /// How long the scene must stay unchanged before a hold counts as deliberate, not just a
    /// brief pause between steps.
    public static let defaultHoldStillDuration: TimeInterval = 0.6
    /// Below this sharpness score (`WalkthroughImageDetail`'s normalized luma signal,
    /// between 0 and 1), a frame is too blurry to keep,
    /// no matter how large the scene change or how long the hold - a blurry frame would make a
    /// bad `propose_item`/`guide` thumbnail and a worse model input.
    public static let defaultBlurThreshold: Double = 0.015

    public static func isSceneChange(distance: Float, threshold: Float = defaultSceneChangeThreshold) -> Bool {
        distance.isFinite && threshold.isFinite && threshold >= 0 && distance >= threshold
    }

    public static func hasHeldStill(duration: TimeInterval, threshold: TimeInterval = defaultHoldStillDuration) -> Bool {
        duration.isFinite && threshold.isFinite && threshold >= 0 && duration >= threshold
    }

    public static func isBlurry(sharpness: Double, threshold: Double = defaultBlurThreshold) -> Bool {
        !sharpness.isFinite || !threshold.isFinite || threshold < 0 || sharpness < threshold
    }

    /// The single decision point the capture controller calls per analyzed frame.
    public static func shouldCaptureKeyframe(
        trigger: WalkthroughKeyframeTrigger?, sharpness: Double, sceneChangeThreshold: Float = defaultSceneChangeThreshold,
        holdStillThreshold: TimeInterval = defaultHoldStillDuration, blurThreshold: Double = defaultBlurThreshold,
    ) -> Bool {
        guard let trigger else { return false }
        guard !isBlurry(sharpness: sharpness, threshold: blurThreshold) else { return false }
        switch trigger {
        case .sceneChange(let distance): return isSceneChange(distance: distance, threshold: sceneChangeThreshold)
        case .holdStill(let duration): return hasHeldStill(duration: duration, threshold: holdStillThreshold)
        }
    }
}
