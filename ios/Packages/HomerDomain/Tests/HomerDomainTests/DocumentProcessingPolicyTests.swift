import Testing

@testable import HomerDomain

// MARK: - Fix round 1 item 5: the processing attempt cap

@Test func shouldAttemptProcessingAllowsUpToTheCapThenStops() {
    #expect(DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: 0, quarantined: false, alreadyProcessed: false))
    #expect(DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: 2, quarantined: false, alreadyProcessed: false))
    #expect(!DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: 3, quarantined: false, alreadyProcessed: false))
    #expect(!DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: 4, quarantined: false, alreadyProcessed: false))
}

@Test func shouldAttemptProcessingStopsOnceAlreadyProcessedOrQuarantined() {
    #expect(!DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: 0, quarantined: false, alreadyProcessed: true))
    #expect(!DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: 0, quarantined: true, alreadyProcessed: false))
}

@Test func needsManualRetryOnlyAfterTheCapAndOnlyIfNotQuarantined() {
    #expect(!DocumentProcessingPolicy.needsManualRetry(processingAttempts: 2, quarantined: false, alreadyProcessed: false))
    #expect(DocumentProcessingPolicy.needsManualRetry(processingAttempts: 3, quarantined: false, alreadyProcessed: false))
    #expect(!DocumentProcessingPolicy.needsManualRetry(processingAttempts: 3, quarantined: true, alreadyProcessed: false))
    #expect(!DocumentProcessingPolicy.needsManualRetry(processingAttempts: 3, quarantined: false, alreadyProcessed: true))
}

// MARK: - Fix round 1 item 8: caps and quarantine for the raw import step

@Test func shouldAttemptImportAllowsUpToTheCapThenStops() {
    #expect(DocumentProcessingPolicy.shouldAttemptImport(attemptsSoFar: 0, quarantined: false))
    #expect(DocumentProcessingPolicy.shouldAttemptImport(attemptsSoFar: 2, quarantined: false))
    #expect(!DocumentProcessingPolicy.shouldAttemptImport(attemptsSoFar: 3, quarantined: false))
}

@Test func shouldAttemptImportNeverRetriesOnceQuarantinedRegardlessOfCount() {
    #expect(!DocumentProcessingPolicy.shouldAttemptImport(attemptsSoFar: 0, quarantined: true))
}

@Test func shouldQuarantineAfterImportFailureFiresExactlyAtTheCap() {
    #expect(!DocumentProcessingPolicy.shouldQuarantineAfterImportFailure(attemptsAfterThisOne: 1))
    #expect(!DocumentProcessingPolicy.shouldQuarantineAfterImportFailure(attemptsAfterThisOne: 2))
    #expect(DocumentProcessingPolicy.shouldQuarantineAfterImportFailure(attemptsAfterThisOne: 3))
}

// MARK: - Fix round 1 finding 1 (testflight-review-flows.md's PR): a permanent failure
// quarantines on the very first attempt, regardless of the cap - this is the regression: before
// the fix, nothing in HomerDomain even expressed "quarantine on the first failure because the
// failure itself is permanent" as a single, callable decision; `AppEnvironment` inlined (and got
// wrong, for two of the three `DocumentTextExtractor.ExtractionError` cases) its own check instead.

@Test func shouldQuarantineImportFailureFiresOnTheFirstAttemptWhenTheFailureIsPermanent() {
    #expect(DocumentProcessingPolicy.shouldQuarantineImportFailure(isPermanentFailure: true, attemptsAfterThisOne: 1))
}

@Test func shouldQuarantineImportFailureStillWaitsForTheCapWhenTheFailureIsNotPermanent() {
    #expect(!DocumentProcessingPolicy.shouldQuarantineImportFailure(isPermanentFailure: false, attemptsAfterThisOne: 1))
    #expect(!DocumentProcessingPolicy.shouldQuarantineImportFailure(isPermanentFailure: false, attemptsAfterThisOne: 2))
    #expect(DocumentProcessingPolicy.shouldQuarantineImportFailure(isPermanentFailure: false, attemptsAfterThisOne: 3))
}
