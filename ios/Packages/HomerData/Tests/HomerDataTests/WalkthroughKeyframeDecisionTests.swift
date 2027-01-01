import Foundation
import Testing

@testable import HomerData

// --- isSceneChange / hasHeldStill / isBlurry -----------------------------------------------------

@Test func sceneChangeFiresAtOrAboveTheThreshold() {
    #expect(WalkthroughKeyframeDecision.isSceneChange(distance: 0.5, threshold: 0.5) == true)
    #expect(WalkthroughKeyframeDecision.isSceneChange(distance: 0.49, threshold: 0.5) == false)
}

@Test func holdStillFiresAtOrAboveTheThreshold() {
    #expect(WalkthroughKeyframeDecision.hasHeldStill(duration: 0.6, threshold: 0.6) == true)
    #expect(WalkthroughKeyframeDecision.hasHeldStill(duration: 0.59, threshold: 0.6) == false)
}

@Test func blurFiresBelowTheThreshold() {
    #expect(WalkthroughKeyframeDecision.isBlurry(sharpness: 0.01, threshold: 0.02) == true)
    #expect(WalkthroughKeyframeDecision.isBlurry(sharpness: 0.02, threshold: 0.02) == false)
}

// --- shouldCaptureKeyframe: the one decision point -----------------------------------------------

@Test func noTriggerNeverCaptures() {
    #expect(WalkthroughKeyframeDecision.shouldCaptureKeyframe(trigger: nil, sharpness: 1) == false)
}

@Test func aBlurryFrameIsNeverCapturedRegardlessOfTheTrigger() {
    #expect(
        WalkthroughKeyframeDecision.shouldCaptureKeyframe(
            trigger: .sceneChange(distance: 10), sharpness: 0.001, sceneChangeThreshold: 0.5, blurThreshold: 0.02,
        ) == false
    )
    #expect(
        WalkthroughKeyframeDecision.shouldCaptureKeyframe(
            trigger: .holdStill(duration: 10), sharpness: 0.001, holdStillThreshold: 0.5, blurThreshold: 0.02,
        ) == false
    )
}

@Test func aSharpSceneChangeAboveThresholdCaptures() {
    #expect(
        WalkthroughKeyframeDecision.shouldCaptureKeyframe(
            trigger: .sceneChange(distance: 1.0), sharpness: 1, sceneChangeThreshold: 0.9, blurThreshold: 0.02,
        ) == true
    )
}

@Test func aSceneChangeBelowThresholdDoesNotCapture() {
    #expect(
        WalkthroughKeyframeDecision.shouldCaptureKeyframe(
            trigger: .sceneChange(distance: 0.1), sharpness: 1, sceneChangeThreshold: 0.9, blurThreshold: 0.02,
        ) == false
    )
}

@Test func aSharpHoldStillAboveThresholdCaptures() {
    #expect(
        WalkthroughKeyframeDecision.shouldCaptureKeyframe(
            trigger: .holdStill(duration: 1.0), sharpness: 1, holdStillThreshold: 0.6, blurThreshold: 0.02,
        ) == true
    )
}
