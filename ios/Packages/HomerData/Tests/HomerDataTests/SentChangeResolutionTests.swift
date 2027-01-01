import CloudKit
import Foundation
import Testing

@testable import HomerData

/// Fix round 1 item 2: `resolveSentChange` is a pure function, so every branch is tested with
/// plain values - no live `CKSyncEngine`, no real `CKError`/`CKRecord` needed (a freshly
/// constructed `CKRecord` never has a `creationDate` - it's server-assigned - which is exactly
/// why the function takes an already-extracted `Date?` rather than a `CKRecord`).
private let now = Date(timeIntervalSince1970: 1_700_000_000)

@Test func savedResolvesToSavedWithTheRecordsCreationDate() {
    let savedAt = Date(timeIntervalSince1970: 1_000)
    #expect(resolveSentChange(.saved(creationDate: savedAt), now: now) == .saved(recordedAt: savedAt))
}

@Test func savedWithNoCreationDateFallsBackToNow() {
    // Shouldn't happen for a genuinely saved record, but must still leave `pendingEnvelopes()`
    // rather than get stuck forever over a missing metadata field.
    #expect(resolveSentChange(.saved(creationDate: nil), now: now) == .saved(recordedAt: now))
}

@Test func transientFailuresStayPendingWithoutSurfacingAnError() {
    let transientCodes: [CKError.Code] = [
        .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited,
        .zoneBusy, .limitExceeded, .resultsTruncated,
    ]
    for code in transientCodes {
        let outcome = SentChangeOutcome.failed(code: code, reason: "transient", serverRecordCreationDate: nil)
        #expect(resolveSentChange(outcome, now: now) == .pendingTransient, "\(code) should be transient")
    }
}

@Test func nonTransientFailureStaysPendingAndSurfacesAsAnErrorWithItsReason() {
    let outcome = SentChangeOutcome.failed(
        code: .invalidArguments, reason: "malformed record graph", serverRecordCreationDate: nil,
    )
    #expect(resolveSentChange(outcome, now: now) == .pendingNonTransient(reason: "malformed record graph"))
}

@Test func serverRecordChangedOnAnEventIsTreatedAsAlreadySaved() {
    // Events are immutable with deterministic ids, so a server-record-changed "conflict" on one
    // just means this exact record is already there - a success, not a real conflict.
    let serverCreationDate = Date(timeIntervalSince1970: 2_000)
    let outcome = SentChangeOutcome.failed(
        code: .serverRecordChanged, reason: "conflict", serverRecordCreationDate: serverCreationDate,
    )
    #expect(resolveSentChange(outcome, now: now) == .saved(recordedAt: serverCreationDate))
}

@Test func serverRecordChangedWithNoServerRecordDateFallsBackToNow() {
    let outcome = SentChangeOutcome.failed(code: .serverRecordChanged, reason: "conflict", serverRecordCreationDate: nil)
    #expect(resolveSentChange(outcome, now: now) == .saved(recordedAt: now))
}

/// Fix round 1 item 3: iCloud full maps to `.quotaExceeded`, not a generic non-transient
/// failure - for any record type, including an `Event` save, not only a `Blob` (the pre-fix-round
/// code's `uploadBlob` special-cased quota for blobs alone; this is the shared pipeline both now
/// go through).
@Test func quotaExceededResolvesToItsOwnCaseNotAGenericError() {
    let outcome = SentChangeOutcome.failed(code: .quotaExceeded, reason: "over quota", serverRecordCreationDate: nil)
    #expect(resolveSentChange(outcome, now: now) == .quotaExceeded)
}

@Test func zoneNotFoundResolvesToZoneMissing() {
    let outcome = SentChangeOutcome.failed(code: .zoneNotFound, reason: "no such zone", serverRecordCreationDate: nil)
    #expect(resolveSentChange(outcome, now: now) == .zoneMissing)
}

@Test func userDeletedZoneAlsoResolvesToZoneMissing() {
    let outcome = SentChangeOutcome.failed(code: .userDeletedZone, reason: "user deleted the zone", serverRecordCreationDate: nil)
    #expect(resolveSentChange(outcome, now: now) == .zoneMissing)
}

// --- Fix round 2 item 1 (M3): backoff delay, pure - no live CKSyncEngine needed --------------

@Test func backoffDelayStartsAtThirtySecondsAndDoublesEachAttempt() {
    #expect(backoffDelay(forAttempt: 1) == 30)
    #expect(backoffDelay(forAttempt: 2) == 60)
    #expect(backoffDelay(forAttempt: 3) == 120)
    #expect(backoffDelay(forAttempt: 4) == 240)
}

@Test func backoffDelayCapsRatherThanGrowingForever() {
    let atCap = backoffDelay(forAttempt: 8)
    #expect(backoffDelay(forAttempt: 9) == atCap)
    #expect(backoffDelay(forAttempt: 100) == atCap)
    #expect(atCap < 4 * 60 * 60)  // well under "forever" - a few hours at most.
}

@Test func backoffDelayTreatsAnyAttemptCountBelowOneAsTheFirst() {
    #expect(backoffDelay(forAttempt: 0) == backoffDelay(forAttempt: 1))
    #expect(backoffDelay(forAttempt: -5) == backoffDelay(forAttempt: 1))
}

// --- Fix round 2 item 8 ("no silent drop on append"): FetchApplyFailureTracker, pure ----------

@Test func stateUpdateMaySaveWhenNoFetchHasFailed() {
    var tracker = FetchApplyFailureTracker()
    #expect(tracker.consumeMaySaveStateUpdate() == true)
}

@Test func stateUpdateMustNotSaveRightAfterAFailedFetchApply() {
    var tracker = FetchApplyFailureTracker()
    tracker.recordFetchFailedToApply()
    #expect(tracker.consumeMaySaveStateUpdate() == false)
}

/// The flag is consumed (reset) by the very next `.stateUpdate`, whether that update was skipped
/// or not - `CloudKitSyncTransport` always requests a refetch when it's skipped, so the *next*
/// `.stateUpdate` after that is for a fresh attempt and must be allowed to save normally.
@Test func theFlagResetsAfterBeingConsumedOnce() {
    var tracker = FetchApplyFailureTracker()
    tracker.recordFetchFailedToApply()
    #expect(tracker.consumeMaySaveStateUpdate() == false)
    #expect(tracker.consumeMaySaveStateUpdate() == true)
    #expect(tracker.consumeMaySaveStateUpdate() == true)
}
