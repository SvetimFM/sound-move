import Foundation
import Testing

@testable import HomerDomain

private let epoch = Date(timeIntervalSince1970: 1_700_000_000)

@Test func noNewFramesNeverSendsAStep() {
    #expect(WalkthroughStepCadence.shouldSendStep(hasNewFrames: false, isStepInFlight: false, lastStepSentAt: nil, now: epoch) == false)
}

@Test func aStepAlreadyInFlightBlocksAnother() {
    #expect(WalkthroughStepCadence.shouldSendStep(hasNewFrames: true, isStepInFlight: true, lastStepSentAt: nil, now: epoch) == false)
}

@Test func theFirstStepSendsImmediately() {
    #expect(WalkthroughStepCadence.shouldSendStep(hasNewFrames: true, isStepInFlight: false, lastStepSentAt: nil, now: epoch) == true)
}

@Test func tooSoonAfterTheLastStepIsRefused() {
    let lastSent = epoch
    let now = epoch.addingTimeInterval(1.9)
    #expect(WalkthroughStepCadence.shouldSendStep(hasNewFrames: true, isStepInFlight: false, lastStepSentAt: lastSent, now: now) == false)
}

@Test func exactlyTheMinimumIntervalIsAllowed() {
    let lastSent = epoch
    let now = epoch.addingTimeInterval(WalkthroughStepCadence.minimumInterval)
    #expect(WalkthroughStepCadence.shouldSendStep(hasNewFrames: true, isStepInFlight: false, lastStepSentAt: lastSent, now: now) == true)
}
