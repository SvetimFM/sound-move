/// Deterministic retry/quarantine decisions for document ingestion and processing (fix round 1
/// items 5 and 8, "idempotent import" and "caps and quarantine"). Pure: takes plain counters,
/// makes no decision about storage - `HouseholdStore` persists the counters this reads and
/// writes, the same split `CommitPolicy` (decisions) and `HouseholdStore` (persistence) already
/// have.
public enum DocumentProcessingPolicy {
    /// Shared by both the raw *import* step (blob + `document.received`) and the *processing*
    /// step (classify + extract) - each counted separately, so a document that ingested fine but
    /// is still failing to classify/extract doesn't get its import attempts blamed, and vice
    /// versa.
    public static let maxAttempts = 3

    /// Whether a new import attempt (blob write + `document.received`) should even be tried -
    /// false once quarantined or the cap is already spent. `nil` (never attempted before) always
    /// proceeds.
    public static func shouldAttemptImport(attemptsSoFar: Int, quarantined: Bool) -> Bool {
        !quarantined && attemptsSoFar < maxAttempts
    }

    /// Whether this import attempt (the one that just incremented the counter to `attempts`)
    /// should be the last one tried automatically - the file is quarantined instead of retried
    /// forever (item 8: "after a crash mid-import or N failures, quarantine the file").
    public static func shouldQuarantineAfterImportFailure(attemptsAfterThisOne attempts: Int) -> Bool {
        attempts >= maxAttempts
    }

    /// A known unreadable file needs an immediate explanation. A
    /// temporary issue gets a bounded number of deliberate attempts.
    public static func shouldQuarantineImportFailure(isPermanentFailure: Bool, attemptsAfterThisOne attempts: Int) -> Bool {
        isPermanentFailure || shouldQuarantineAfterImportFailure(attemptsAfterThisOne: attempts)
    }

    /// Whether a new processing attempt (classify + extract) should be tried - the document must
    /// already be ingested (the caller only has a processing attempt count for one that is), not
    /// quarantined, under the cap, and not already fully processed.
    public static func shouldAttemptProcessing(attemptsSoFar: Int, quarantined: Bool, alreadyProcessed: Bool) -> Bool {
        !quarantined && !alreadyProcessed && attemptsSoFar < maxAttempts
    }

    /// The visible "Couldn't read this quote - Retry" state (item 5): processing has used up
    /// every automatic attempt but the document itself was never quarantined (it ingested fine;
    /// only classify/extract keeps failing), so a manual retry can still help.
    public static func needsManualRetry(processingAttempts: Int, quarantined: Bool, alreadyProcessed: Bool) -> Bool {
        !quarantined && !alreadyProcessed && processingAttempts >= maxAttempts
    }
}
