import CloudKit
import Foundation

/// What `CKSyncEngine` told us about one record after a `.sentRecordZoneChanges` event: either it
/// saved, or it failed with this `CKError`'s code, description and (only populated for
/// `.serverRecordChanged`) the conflicting server record's `creationDate`.
///
/// Decomposed into plain values, rather than holding the `CKRecord`/`CKError` themselves, so
/// `resolveSentChange` stays a pure function: a fresh `CKRecord` never has a `creationDate` (it's
/// server-assigned, read-only), so a test that wants to exercise "saved with a real date" has to
/// supply one directly.
enum SentChangeOutcome: Equatable, Sendable {
    case saved(creationDate: Date?)
    case failed(code: CKError.Code, reason: String, serverRecordCreationDate: Date?)
}

/// What a sent change resolves to, and therefore what `CloudKitSyncTransport` should do with the
/// record's local pending-upload entry.
enum SentChangeResolution: Equatable, Sendable {
    /// Confirmed saved: leaves `pendingUploads`, the envelope gets this `recordedAt`, and the
    /// status can reach `.synced`.
    case saved(recordedAt: Date)
    /// A transient failure (network, rate limit, a busy zone, a truncated response). Stays
    /// pending; `CKSyncEngine` and the next `upload()` call retry it. Not surfaced as an error.
    case pendingTransient
    /// Anything else. Stays pending - never silently dropped - but is surfaced as `.error` with
    /// `reason` instead of masquerading as "still syncing".
    case pendingNonTransient(reason: String)
    /// The zone itself is gone. Stays pending; the caller must re-save the zone before a retry
    /// can succeed.
    case zoneMissing
    /// iCloud is full. Fix round 1 item 3: this maps to `.quotaExceeded`, a friendlier "iCloud
    /// full - saved on this device" status, not a generic `.error` - for *any* record type
    /// (events included, not just blobs, which is all the pre-fix-round code special-cased).
    case quotaExceeded
}

/// Resolves one record's `.sentRecordZoneChanges` outcome. Pure: no I/O, no shared state: given
/// the same `outcome` and `now`, always returns the same `SentChangeResolution`.
///
/// - `now` is only the fallback for a `saved`/`serverRecordChanged` outcome whose `creationDate`
///   is somehow `nil` - in practice CloudKit always sets it on a genuinely saved record - so the
///   envelope still gets a `recordedAt` and leaves `pendingEnvelopes()` instead of staying stuck.
func resolveSentChange(_ outcome: SentChangeOutcome, now: Date) -> SentChangeResolution {
    switch outcome {
    case .saved(let creationDate):
        return .saved(recordedAt: creationDate ?? now)

    case .failed(let code, let reason, let serverRecordCreationDate):
        switch code {
        case .serverRecordChanged:
            // Events are immutable with deterministic ids (HomerDomain's `DeterministicID`), so
            // two different records can never legitimately claim the same `Event` record name.
            // A `.serverRecordChanged` conflict on one therefore means this exact record is
            // already saved under this id - not a real conflict to merge - so it's a success,
            // dated from the record the server already has.
            return .saved(recordedAt: serverRecordCreationDate ?? now)

        case .zoneNotFound, .userDeletedZone:
            return .zoneMissing

        case .quotaExceeded:
            return .quotaExceeded

        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited,
            .zoneBusy, .limitExceeded, .resultsTruncated:
            return .pendingTransient

        default:
            return .pendingNonTransient(reason: reason)
        }
    }
}
