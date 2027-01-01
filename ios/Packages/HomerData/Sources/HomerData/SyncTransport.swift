import Foundation
import HomerContracts
import HomerDomain

/// How a household's event log gets to and from the user's other devices. `CloudKitSyncTransport`
/// is the real implementation (`CKSyncEngine`); `InMemorySyncTransport` is a fake "cloud" shared
/// by several simulated devices, for tests.
///
/// Both directions return envelopes already carrying `recordedAt` (the transport's server
/// creation time): `upload` for this device's own writes once they're confirmed saved, and
/// `downloadNewEnvelopes` for records other devices wrote. `HouseholdSyncer` just appends
/// whatever either call returns.
///
/// Phase 1c adds `Blob` and `HouseholdKey` records to the same household zone, alongside `Event`
/// (docs/briefs/phase-1c-capture-and-encrypted-blobs.md). Fix round 1 item A1 moved them onto the
/// same `CKSyncEngine` pending-record-zone-change pipeline `Event` already uses, rather than
/// separate direct-database RPCs: `queueBlobUpload`/`queueBlobDeletion`/`queueHouseholdKeyUpload`
/// register the change and report its eventual outcome (for `CloudKitSyncTransport`, by waiting on
/// the same `sentRecordZoneChanges` resolution events already use); downloading one is still a
/// dedicated call (unlike events, there is no envelope to decode a `Blob`/`HouseholdKey` record
/// into, a blob's bytes are a `CKAsset` rather than a JSON field, and a household has exactly one
/// key record rather than a growing log of them), but for `CloudKitSyncTransport` it now reads
/// from what `handleEvent(.fetchedRecordZoneChanges)` already fetched instead of re-fetching the
/// same record a second time.
public protocol SyncTransport: Sendable {
    /// Whether the transport can sync right now, and why not if it can't - for
    /// `CloudKitSyncTransport`, `CKContainer.accountStatus()` alone. Fix round 2 item 1 (M3):
    /// deliberately *never* reflects a per-record failure (a stuck non-transient save, or one
    /// over quota) any more - `syncOnce` gates on this alone, so a per-record problem must never
    /// be folded in here, or it would block every other record, and deletions, along with it.
    /// When not `.available`, the app works fully offline rather than failing
    /// (docs/briefs/phase-1a-household-log-and-sync.md).
    var availability: TransportAvailability { get async }

    /// Whether *some* record is currently stuck on a non-transient failure or iCloud quota -
    /// separate from `availability` on purpose (Fix round 2 item 1): `HouseholdSyncer.status`
    /// reads this to show the UI something other than an endless "syncing", but `syncOnce` must
    /// never gate on it. `nil` when nothing is stuck. `.quotaExceeded` or `.error`; any other
    /// case is never returned here.
    var pendingRecordIssue: TransportAvailability? { get async }

    /// The iCloud account currently signed in, if any - a stable per-account identifier
    /// (`CKContainer.userRecordID()`'s `recordName` for `CloudKitSyncTransport`), `nil` when
    /// signed out or unavailable. The production bootstrapper records a
    /// choice during setup. Engine checks compare against it on subsequent
    /// passes and callbacks. Reading sync status never chooses an account.
    var currentAccountID: String? { get async }

    /// Uploads envelopes this device wrote. Returns each, with `recordedAt` set once CloudKit
    /// (or the fake, for `InMemorySyncTransport`) confirms it saved.
    func upload(_ envelopes: [EventEnvelope]) async throws -> [EventEnvelope]

    /// Envelopes other devices have written since this device's last successful download, each
    /// already carrying `recordedAt`.
    func downloadNewEnvelopes() async throws -> [EventEnvelope]

    /// Requests physical deletion of the given events' records (ADR-0007: deletion propagates
    /// everywhere). Deleting an id that is already gone remotely is not an error. Fix round 2
    /// item 2 (M2 residual): returns whether the delete is actually *confirmed* - the caller
    /// must not drop its own pending-deletion bookkeeping just because this didn't throw.
    @discardableResult
    func deleteEvents(ids: [UUID]) async throws -> DeletionOutcome

    /// A transport that can acknowledge individual records in one batch may
    /// return partial success. Never infer confirmation from an empty reply.
    func confirmedEventDeletions(ids: [UUID]) async throws -> Set<UUID>

    /// Queues one capture's encrypted blob as a pending `Blob` record save (Fix round 1 item A1).
    /// `.quotaExceeded` when iCloud is full rather than throwing, so the caller can keep the blob
    /// local and surface "iCloud full - saved on this device"; `.stillPending` when this pass
    /// didn't resolve it (a transient failure, or no resolution yet) - never thrown for a
    /// per-record outcome, so one bad or slow blob never blocks any other (item A3).
    func queueBlobUpload(_ upload: BlobUpload) async throws -> BlobUploadOutcome

    /// Fetches one capture's encrypted blob, if a `Blob` record for it exists remotely yet.
    /// `nil` when it does not (for example the writing device has not finished uploading it) -
    /// not an error.
    func downloadBlob(captureId: UUID) async throws -> Data?

    /// Queues physical deletion of a capture's `Blob` record (Fix round 1 item A1). Not an error
    /// when it is already gone remotely. Fix round 2 item 2: returns whether the delete is
    /// actually *confirmed*, same as `deleteEvents`.
    @discardableResult
    func queueBlobDeletion(captureId: UUID) async throws -> DeletionOutcome

    /// Queues the household's symmetric key as a pending `HouseholdKey` record save (Fix round 1
    /// item A1), so the user's other devices can fetch it. A no-op (not an error, not a second
    /// write) if a key record already exists remotely - the key never changes once a household
    /// has one.
    func queueHouseholdKeyUpload(_ upload: HouseholdKeyUpload) async throws

    /// Fetches the household's symmetric key, if a `HouseholdKey` record exists remotely yet.
    /// `nil` when it does not yet (for example this device joined before the creating device's
    /// upload landed) - not an error.
    func downloadHouseholdKey(householdId: UUID) async throws -> Data?

    /// `queueBlobUpload`'s exact counterpart for a document's encrypted PDF blob (docs/briefs/
    /// testflight-document-sync-and-household-setup.md: "Give documents the same lifecycle").
    func queueDocumentBlobUpload(_ upload: DocumentBlobUpload) async throws -> BlobUploadOutcome

    /// `downloadBlob`'s exact counterpart for a document.
    func downloadDocumentBlob(documentId: UUID) async throws -> Data?

    /// `queueBlobDeletion`'s exact counterpart for a document.
    @discardableResult
    func queueDocumentBlobDeletion(documentId: UUID) async throws -> DeletionOutcome

    /// Fix round 2 (N3, security re-review): called right before this transport is discarded in
    /// favor of a new one bound to a *different* household (`HouseholdSyncer.shutdown`'s own
    /// doc comment, called from `AppEnvironment.adoptHousehold` before nilling out the old
    /// syncer). Stops the transport from doing anything further on behalf of the household it
    /// was bound to - in particular, from ever persisting `CKSyncEngine` state again - so an old,
    /// still-live engine (a background fetch already in flight, or a late `.stateUpdate`) can
    /// never act, or write stale state back, after the switch. A default no-op (below) covers
    /// every transport but `CloudKitSyncTransport`, which is the only one with any state of its
    /// own to stop persisting.
    func shutdown()
}

extension SyncTransport {
    public func shutdown() {}

    public func confirmedEventDeletions(ids: [UUID]) async throws -> Set<UUID> {
        var done = Set<UUID>()
        for id in ids {
            if (try? await deleteEvents(ids: [id])) == .confirmed { done.insert(id) }
        }
        return done
    }
}

/// Looks for a household that already exists in iCloud, before this device creates one of its
/// own - Fix round 1 item D11: a second device must join the household its first device already
/// made, not start a sibling one.
public protocol HouseholdDiscovery: Sendable {
    /// Household ids whose zone (`household-<uuid>`) already exists in the private database.
    /// Empty when there is none yet, or (for `NullHouseholdDiscovery`) when there is no way to
    /// check at all.
    func discoverExistingHouseholds() async throws -> [UUID]

    /// Enough about `householdId` to tell it apart from another one in the "multiple households
    /// found" chooser (docs/briefs/testflight-document-sync-and-household-setup.md) - created
    /// date, its latest move's destination city or date, room/document counts
    /// (`HouseholdSummaryBuilder`). Throws when this household's data can't be read at all;
    /// `HouseholdBootstrapper.summaries(for:)` is what turns that into "Details unavailable"
    /// rather than ever propagating the throw to the UI.
    func summarize(householdId: UUID) async throws -> HouseholdSummary
}

/// No iCloud to check - an unsigned build, or a device with no usable account. Always reports no
/// existing households, so the caller falls back to creating one locally, same as always.
public struct NullHouseholdDiscovery: HouseholdDiscovery {
    public struct NotAvailable: Error, Equatable, Sendable {}

    public init() {}
    public func discoverExistingHouseholds() async throws -> [UUID] { [] }

    /// Never actually called in practice - `discoverExistingHouseholds` always reports zero
    /// households, so there is never a candidate id to summarize - but a real implementation is
    /// still required to satisfy the protocol; throwing is the honest answer for "no way to check
    /// at all", matching this type's own doc comment.
    public func summarize(householdId: UUID) async throws -> HouseholdSummary { throw NotAvailable() }
}

/// One capture's encrypted blob, ready to upload: `fileURL` points at the ciphertext already
/// written locally by `CaptureBlobStore` - the same bytes are what gets uploaded, so there is no
/// separate in-memory copy to keep out of logs.
public struct BlobUpload: Sendable, Equatable {
    public let captureId: UUID
    public let householdId: UUID
    public let fileURL: URL

    public init(captureId: UUID, householdId: UUID, fileURL: URL) {
        self.captureId = captureId
        self.householdId = householdId
        self.fileURL = fileURL
    }
}

/// `BlobUpload`'s exact counterpart for a document's encrypted blob: `fileURL` points at the
/// ciphertext `DocumentBlobStore` already wrote locally.
public struct DocumentBlobUpload: Sendable, Equatable {
    public let documentId: UUID
    public let householdId: UUID
    public let fileURL: URL

    public init(documentId: UUID, householdId: UUID, fileURL: URL) {
        self.documentId = documentId
        self.householdId = householdId
        self.fileURL = fileURL
    }
}

/// What came of queueing a blob upload.
public enum BlobUploadOutcome: Sendable, Equatable {
    case uploaded
    /// iCloud is full. The blob stays local-only and pending; the caller's `SyncStatus` should
    /// read `.quotaExceeded` ("iCloud full - saved on this device") until a later attempt - after
    /// the user frees up space - succeeds.
    case quotaExceeded
    /// The transport cannot sync right now (`TransportAvailability` other than `.available`).
    /// `NullSyncTransport`'s only possible outcome; `HouseholdSyncer` never actually reaches this
    /// case in practice, since it only calls `queueBlobUpload` once `availability == .available`.
    case unavailable
    /// This pass didn't resolve the save either way (a transient failure `CKSyncEngine` will
    /// retry on its own, or no resolution came back yet). Fix round 1 item A3: never thrown as an
    /// error here - the blob stays `pendingUpload` and the next sync pass tries again, the same
    /// way an unresolved event save does.
    case stillPending
}

/// What came of requesting a record's physical deletion. Fix round 2 item 2 (M2 residual):
/// "the call didn't throw" was never the same thing as "CloudKit confirmed the record is gone" -
/// `HouseholdSyncer` must only drop its own pending-deletion row on `.confirmed`.
public enum DeletionOutcome: Sendable, Equatable {
    /// CloudKit confirmed the record is gone - a genuine delete, or it was already gone
    /// (`.unknownItem`) or its whole zone was (`.zoneNotFound`/`.userDeletedZone`): the end
    /// state is identical either way, so all three count as confirmed.
    case confirmed
    /// Not resolved either way yet (a transient failure, the engine dropping and needing the
    /// change re-queued, or simply no resolution back this pass). Never thrown for this - the
    /// row stays queued and the next pass retries, exactly like an unresolved upload does.
    case stillPending
}

/// The household's symmetric blob-encryption key, ready to upload: the raw key bytes
/// (`SymmetricKey.withUnsafeBytes`), destined for `encryptedValues` - never a plain field
/// (`docs/architecture/privacy-and-security.md` Controls).
public struct HouseholdKeyUpload: Sendable, Equatable {
    public let householdId: UUID
    public let keyData: Data

    public init(householdId: UUID, keyData: Data) {
        self.householdId = householdId
        self.keyData = keyData
    }
}

/// Whether a `SyncTransport` can sync right now, and why not if it can't. Fix round 2 item 1:
/// account-level only - never a per-record concern (see `SyncTransport.pendingRecordIssue`), so
/// a value here is always safe to gate a whole sync pass on.
public enum TransportAvailability: Sendable, Equatable {
    /// Can sync.
    case available
    /// No usable iCloud account: none configured, signed out, or restricted (parental controls,
    /// MDM). Not an error - the app works fully offline.
    case iCloudOff
    /// Something is wrong: the account-status check itself failed, or came back
    /// `.temporarilyUnavailable`/`.couldNotDetermine`.
    case error
    /// iCloud is full. Fix round 2: reachable only from `SyncTransport.pendingRecordIssue`, never
    /// from `availability` any more - quota is inherently a per-record concern (how big is this
    /// one save), not an account-status one, so it must never gate a whole sync pass.
    case quotaExceeded
}

/// What the app's sync-status indicator shows (docs/briefs/phase-1a-household-log-and-sync.md
/// "Move home" screen). `HouseholdSyncer` is the only thing that constructs these.
public enum SyncStatus: Hashable, Sendable {
    /// No iCloud account is available (the common case in the simulator, and for a signed-out
    /// device). Local data is kept and fully usable; nothing is lost, nothing is sent anywhere.
    case iCloudOff
    /// A sync pass is in flight.
    case syncing
    /// Caught up: no pending local writes, last sync attempt succeeded.
    case synced
    /// The last sync attempt failed. Local data is unaffected; the next attempt will retry.
    case error
    /// iCloud is full: at least one blob could not be uploaded for that reason. Shown as
    /// "iCloud full - saved on this device" (docs/briefs/phase-1c-capture-and-encrypted-blobs.md);
    /// local data is unaffected, and the next sync pass retries once there is room.
    case quotaExceeded
    /// Fix round 2 item 7: the account signed in right now is not the one this household is
    /// bound to (a sign-out, or a switch to a different Apple ID). Nothing syncs either
    /// direction - no zone, key or record upload, and no download - until the original account
    /// is signed back in; local data is unaffected.
    case differentAccount
}
