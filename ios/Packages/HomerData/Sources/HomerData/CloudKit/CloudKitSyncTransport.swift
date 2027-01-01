import CloudKit
import CryptoKit
import Foundation
import HomerContracts
import HomerDomain

/// Syncs one household's event log, blobs and key through `CKSyncEngine`, on the private
/// database of container `iCloud.fm.svetim.homer`, in one custom zone per household
/// (`household-<uuid>`). Every event is one `Event` record, whose record name is the event id;
/// the full envelope JSON goes in `encryptedValues["envelope"]`. The private zone still
/// has visible record identifiers. End-to-end protection of the encrypted field depends
/// on the account's Advanced Data Protection setting. See ADR-0012.
///
/// Fix round 1 item A1 moved `Blob` and `HouseholdKey` records onto this same `CKSyncEngine`
/// pending-record-zone-change pipeline, replacing the direct `CKDatabase` RPCs this type used to
/// make for them: both are sent via `nextRecordZoneChangeBatch`, like `Event` saves always were,
/// and both are consumed from `handleEvent(.fetchedRecordZoneChanges)` - the same fetch that
/// already pulls down `Event` records, so there is no second, separate download for a record
/// `CKSyncEngine`'s own zone-wide delta sync already fetched.
///
/// Fix round 2 reshapes several parts of this:
/// - item 1 (M3): `availability` is account-status only now; a stuck or over-quota record is
///   `pendingRecordIssue` instead, which never gates a sync pass, and backs off (`RecordBackoff`)
///   rather than being retried every single pass.
/// - item 2 (M2 residual): a delete is only ever reported `.confirmed` once CloudKit actually
///   agrees the record is gone (`confirmedDeletedRecordIDs`), not merely because the request
///   didn't throw.
/// - items 3/4: `consumeBlob` writes first and re-checks liveness after, and never drops an
///   out-of-order blob - there is no more `fetchedBlobs` cache to retain ciphertext in at all.
/// - item 5 (L5): `consumeHouseholdKey` always compares the remote value, not only the first
///   time this device has no key; `fetchedHouseholdKeys` is now purely a retry buffer for a
///   failed Keychain write, dropped only once that write actually succeeds.
/// - item 6: fetched modifications are scoped to this household's own `zoneID`.
/// - item 7: every network-facing call is gated on the currently signed-in account matching this
///   household's binding (`HouseholdAccountBindingRow`, via `store`).
/// - item 8: a `.stateUpdate` is never persisted past a `.fetchedRecordZoneChanges` batch that
///   failed to apply locally (`FetchApplyFailureTracker`).
///
/// `CKSyncEngine` is delegate/event-driven, not request/response, so this bridges it to the
/// simple `SyncTransport` shape with a few buffers: `pendingUploads`/`pendingBlobUploads`/
/// `pendingKeyUploads` (records waiting to be handed to the engine when it asks for the next batch
/// to send, or already handed to it but not yet confirmed), `confirmedSaves`,
/// `quotaExceededRecordIDs` and `nonTransientFailures` (resolved by `resolveSentChange`, drained
/// by `upload()`/`queueBlobUpload()`/`queueHouseholdKeyUpload()`), `confirmedDeletedRecordIDs`
/// (item 2) and `fetchedHouseholdKeys` (item 5's retry buffer).
///
/// Unverifiable in this environment (the simulator has no iCloud account -
/// docs/briefs/phase-1a-household-log-and-sync.md): this compiles and follows the documented
/// `CKSyncEngine` delegate pattern, but nothing here has run against a real account. The app
/// must, and does, work fully offline regardless - see `availability` and `HouseholdSyncer`.
public final class CloudKitSyncTransport: NSObject, SyncTransport, @unchecked Sendable {
    public static let containerIdentifier = "iCloud.fm.svetim.homer"
    public static let eventRecordType = "Event"
    /// Holds one capture's encrypted blob as a `CKAsset`, in a plain (non-`encryptedValues`)
    /// field: `encryptedValues` only supports string/number/array/data/date/location, not
    /// `CKAsset`, so there is nowhere else to put it - and nothing is lost by that, since the
    /// asset's bytes are already `BlobCipher`'s own AES-GCM ciphertext. Whether the
    /// synced key is protected end to end still depends on iCloud settings.
    public static let blobRecordType = "Blob"
    /// The symmetric key has no second wrapper. CloudKit protects the bytes in
    /// `encryptedValues["keyData"]` (see docs/architecture/privacy-and-security.md).
    public static let householdKeyRecordType = "HouseholdKey"
    /// Holds one document's encrypted PDF blob - `blobRecordType`'s exact counterpart (docs/
    /// briefs/testflight-document-sync-and-household-setup.md). A *separate* record type, not a
    /// `kind` field on `Blob`: CloudKit record names are unique by `(recordName, zoneID)`
    /// regardless of type, so sharing one record type with captures would still let a document id
    /// and a capture id collide on the same record if the two ever matched by coincidence. This
    /// record's own name additionally carries a `doc-` prefix (`documentBlobRecordID` below) a
    /// capture's `Blob` record name never has, so the two can never collide even if some future
    /// change ever folded them back into one record type.
    public static let documentBlobRecordType = "DocumentBlob"

    private let householdId: UUID
    private let selected: CloudScope
    private let store: HouseholdStore
    private let blobStore: CaptureBlobStore
    private let documentBlobStore: DocumentBlobStore
    private let keyStore: any HouseholdKeyStoring
    private let container: CKContainer
    private let zoneID: CKRecordZone.ID

    private let lock = NSLock()
    private var syncEngine: CKSyncEngine!
    // Keep only IDs while waiting for a retry. A deletion may have
    // committed by the time the engine asks us for the actual payload.
    private var pendingUploads: [CKRecord.ID: UUID] = [:]
    private var pendingBlobUploads: [CKRecord.ID: BlobUpload] = [:]
    private var pendingDocumentBlobUploads: [CKRecord.ID: DocumentBlobUpload] = [:]
    private var pendingKeyUploads: [CKRecord.ID: HouseholdKeyUpload] = [:]
    /// Populated by `handleEvent`'s `.sentRecordZoneChanges` case (via `resolveSentChange`),
    /// drained by `upload()`: each saved - or already-saved - record's `recordedAt`.
    private var confirmedSaves: [CKRecord.ID: Date] = [:]
    /// A record's upload failed non-transiently and is still pending (never silently dropped).
    /// Not drained on read: cleared only when that record later resolves to `.saved` or
    /// `.pendingTransient`, so `pendingRecordIssue` keeps surfacing `.error` until it does.
    private var nonTransientFailures: [CKRecord.ID: String] = [:]
    /// Quota-exceeded is tracked separately from `nonTransientFailures` so `pendingRecordIssue`
    /// surfaces `.quotaExceeded` ("iCloud full"), not a generic error - for any record type,
    /// events included (Fix round 1 item 3).
    private var quotaExceededRecordIDs: Set<CKRecord.ID> = []
    /// Fix round 2 item 1 (M3): a record that failed non-transiently or hit quota sits out the
    /// next few `nextRecordZoneChangeBatch` passes rather than being retried every single one -
    /// see `backoffDelay(forAttempt:)`.
    private var backoffByRecordID: [CKRecord.ID: RecordBackoff] = [:]
    /// Fix round 2 item 2 (M2 residual): a record id whose physical deletion CloudKit has
    /// actually confirmed - a genuine delete, or a failure that means "already gone" either way
    /// (`.unknownItem`, `.zoneNotFound`/`.userDeletedZone`). `deleteEvents`/`queueBlobDeletion`
    /// drain this to decide `.confirmed` vs. `.stillPending`; never set just because a delete
    /// request didn't throw.
    private var confirmedDeletedRecordIDs: Set<CKRecord.ID> = []
    /// Fix round 2 item 5 (L5): a household key this device fetched but has not yet durably
    /// stored (the Keychain write in `consumeHouseholdKey` failed) - a retry buffer, drained by
    /// `downloadHouseholdKey`, cleared only once the store actually succeeds. Deliberately the
    /// opposite lifetime from blob ciphertext (item 4's `fetchedBlobs`, removed entirely): a
    /// blob's durable copy is a file `consumeBlob` can always write immediately, but a key's
    /// durable copy is the fallible Keychain, so this is the one case that must *not* be dropped
    /// optimistically.
    private var fetchedHouseholdKeys: [UUID: Data] = [:]
    /// Household key records this device has ever seen arrive remotely - never cleared, unlike
    /// `fetchedHouseholdKeys`. What `queueHouseholdKeyUpload` checks before queueing a save, so a
    /// device that adopted its key via sync doesn't re-upload it every pass (the key record never
    /// changes once a household has one), without a separate per-id existence RPC.
    private var observedRemoteHouseholdKeyIds: Set<UUID> = []
    /// Fix round 2 item 8: whether the most recent `.fetchedRecordZoneChanges` batch failed to
    /// apply locally - consumed by the very next `.stateUpdate`.
    private var fetchApplyFailureTracker = FetchApplyFailureTracker()
    /// Fix round 2 item 7: whether this launch has already queued the household zone's save.
    /// Queueing it is idempotent on `CKSyncEngine`'s side regardless, but this also means the
    /// account-binding check (`ensureZoneQueuedIfAccountAllows`) only has to run once per launch
    /// to get it queued, not before every single call.
    private var zoneSaveQueued = false
    /// Fix round 2 (N3, security re-review): set by `shutdown()`, checked at the top of
    /// `handleEvent` - once true, this transport does nothing further for its household,
    /// `saveSyncEngineState` included, even if `CKSyncEngine`'s own autonomous syncing (a
    /// background fetch already in flight, or a late push) calls back into it after
    /// `AppEnvironment.adoptHousehold` has already moved on to a different household's syncer.
    private let callbacks = SyncLifetime()
    private var records: CloudRecords { CloudRecords(selected: selected) }
    private var isShutDown = false

    /// - Parameter householdId: names this household's zone (`household-<uuid>`), per
    ///   docs/architecture/decisions/0007-icloud-record-stateless-gateway.md.
    public init(
        householdId: UUID, store: HouseholdStore, blobStore: CaptureBlobStore, documentBlobStore: DocumentBlobStore,
        keyStore: any HouseholdKeyStoring,
    ) throws {
        guard let scope = CloudScope(householdId, try store.boundAccountID(householdId: householdId)),
            try store.allowsSync(scope, receiving: true) else { throw HouseholdLaunch.Failure.changed }
        selected = scope
        self.householdId = householdId
        self.store = store
        self.blobStore = blobStore
        self.documentBlobStore = documentBlobStore
        self.keyStore = keyStore
        container = CKContainer(identifier: Self.containerIdentifier)
        zoneID = CKRecordZone.ID(zoneName: "household-\(householdId.uuidString)", ownerName: CKCurrentUserDefaultName)
        super.init()

        let savedStateData = try store.loadSyncEngineState(for: selected)
        // `CKSyncEngine.State.Serialization` is `Codable` (not `NSCoding`/`NSObject`), so this
        // is a plain JSON round trip, not `NSKeyedArchiver`.
        let savedState = savedStateData.flatMap {
            try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0)
        }
        let configuration = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: savedState,
            delegate: self,
        )
        syncEngine = CKSyncEngine(configuration)
        // Fix round 2 item 7: no longer queues the zone's save unconditionally here. A relaunch
        // can find a household already known locally from a *previous* account's session before
        // this device's account-binding check has ever run for it this launch - queueing the
        // save blindly at construction time would mean it's merely *also* gated by
        // `nextRecordZoneChangeBatch` rather than never queued in the first place.
        // `ensureZoneQueuedIfAccountAllows()`, called from every method below that talks to the
        // engine, is what queues it, and only once that check has passed.
    }

    /// `.iCloudOff`/`.error` map directly from `CKContainer.accountStatus()` (never swallowed
    /// with `try?`). Fix round 2 item 1 (M3): account status *only* - a per-record failure (a
    /// stuck non-transient save, or one over quota) is `pendingRecordIssue`, never folded in
    /// here, so a per-record problem can never gate a whole sync pass.
    public var availability: TransportAvailability {
        get async {
            do {
                switch try await container.accountStatus() {
                case .available:
                    return .available
                case .noAccount, .restricted:
                    return .iCloudOff
                case .temporarilyUnavailable, .couldNotDetermine:
                    return .error
                @unknown default:
                    return .error
                }
            } catch {
                return .error
            }
        }
    }

    /// Fix round 2 item 1: separate from `availability` on purpose - `HouseholdSyncer.status`
    /// reads this for the UI, but never gates `syncOnce` on it.
    public var pendingRecordIssue: TransportAvailability? {
        get async {
            lock.withLock {
                if !quotaExceededRecordIDs.isEmpty { return .quotaExceeded }
                if !nonTransientFailures.isEmpty { return .error }
                return nil
            }
        }
    }

    /// Fix round 2 item 7: a stable per-account identifier, fresh every call - never cached, so
    /// a sign-out or a switch to a different Apple ID is visible the moment it happens, not only
    /// after some later cache invalidation.
    public var currentAccountID: String? {
        get async { try? await container.userRecordID().recordName }
    }

    public func upload(_ envelopes: [EventEnvelope]) async throws -> [EventEnvelope] {
        // Fix round 2 (N1, security re-review): dropped outright, never queued for this zone -
        // this transport is bound to exactly one household, and a caller handing it an envelope
        // for a *different* one (a straggler from a task still in flight when the owner switched
        // households, before the N1 deny-list could stop it from being appended locally in the
        // first place) must never have it land in this household's zone regardless of how it got
        // here. Silently excluded from the return value too, so it stays "pending" locally
        // forever rather than ever being treated as confirmed/synced.
        let scoped = envelopes.filter(selected.accepts)
        guard !scoped.isEmpty else { return [] }
        guard await ensureZoneQueuedIfAccountAllows() else { return [] }

        let recordIDs = lock.withLock {
            scoped.map { envelope in
                let recordID = CKRecord.ID(recordName: envelope.id.uuidString, zoneID: zoneID)
                pendingUploads[recordID] = envelope.id
                return recordID
            }
        }

        syncEngine.state.add(pendingRecordZoneChanges: recordIDs.map { .saveRecord($0) })
        guard callbacks.active else { throw CancellationError() }
        try await syncEngine.sendChanges()
        guard await accountBindingAllows() else { throw CancellationError() }

        // By the time `sendChanges()` returns, `handleEvent` has already resolved
        // `.sentRecordZoneChanges` for everything it could send (via `resolveSentChange`): a
        // saved - or already-saved - record's `recordedAt` is in `confirmedSaves`. Everything
        // else (a transient failure, a non-transient one, a missing zone, or nothing heard back
        // yet) stays in `pendingUploads` for `CKSyncEngine`, and the next `upload()` call, to
        // retry.
        return lock.withLock {
            scoped.compactMap { envelope in
                let recordID = CKRecord.ID(recordName: envelope.id.uuidString, zoneID: zoneID)
                guard let recordedAt = confirmedSaves.removeValue(forKey: recordID) else { return nil }
                return envelope.withRecordedAt(recordedAt)
            }
        }
    }

    /// Fix round 1 item A2: fetches changes and lets `handleEvent(.fetchedRecordZoneChanges)`
    /// consume everything it finds - events into `store`, blobs and the key into `blobStore`/
    /// `keyStore` - directly. Always returns empty: there is nothing left to drain, whatever
    /// triggered the fetch (this call, `CKSyncEngine`'s own automatic syncing, or a silent push)
    /// already reached the store by the time this returns.
    public func downloadNewEnvelopes() async throws -> [EventEnvelope] {
        guard await accountBindingAllows(receiving: true) else { throw CancellationError() }
        try await syncEngine.fetchChanges(.init(scope: .zoneIDs([zoneID])))
        guard await accountBindingAllows(receiving: true) else { throw CancellationError() }
        return []
    }

    /// Physical deletion of event records (ADR-0007). Routed through `CKSyncEngine`, like every
    /// other change to an `Event` record: its record ids are deterministic from the event id
    /// (`CKRecord.ID(recordName: id.uuidString, ...)`), so no bookkeeping is needed to find them,
    /// and `CKSyncEngine.RecordZoneChangeBatch`'s initializer needs no record body for a delete
    /// (`nextRecordZoneChangeBatch` below only ever has to supply one for a *save*). Fix round 2
    /// item 2 (M2 residual): returns whether the delete is actually *confirmed*.
    public func deleteEvents(ids: [UUID]) async throws -> DeletionOutcome {
        let retired = try await confirmedEventDeletions(ids: ids)
        return retired == Set(ids) ? .confirmed : .stillPending
    }

    public func confirmedEventDeletions(ids: [UUID]) async throws -> Set<UUID> {
        guard !ids.isEmpty, await ensureZoneQueuedIfAccountAllows() else { return [] }
        let recordIDs = ids.map { CKRecord.ID(recordName: $0.uuidString, zoneID: zoneID) }
        lock.withLock {
            for recordID in recordIDs {
                pendingUploads.removeValue(forKey: recordID)
                confirmedSaves.removeValue(forKey: recordID)
                nonTransientFailures.removeValue(forKey: recordID)
                quotaExceededRecordIDs.remove(recordID)
                backoffByRecordID.removeValue(forKey: recordID)
            }
        }
        syncEngine.state.remove(pendingRecordZoneChanges: recordIDs.map { .saveRecord($0) })
        syncEngine.state.add(pendingRecordZoneChanges: recordIDs.map { .deleteRecord($0) })
        guard callbacks.active else { throw CancellationError() }
        try await syncEngine.sendChanges()
        guard await accountBindingAllows() else { throw CancellationError() }

        return lock.withLock {
            var retired = Set<UUID>()
            for (id, recordID) in zip(ids, recordIDs) {
                if confirmedDeletedRecordIDs.remove(recordID) != nil { retired.insert(id) }
            }
            return retired
        }
    }

    /// Queues one capture's blob as a pending `Blob` record save (item A1) and waits for this
    /// pass's `sendChanges()` to resolve it, the same way an event save resolves - including
    /// mapping `quotaExceeded` to `.quotaExceeded` rather than an error (item 3), and treating
    /// `serverRecordChanged` as success (`resolveSentChange`: blobs never change for a captureId,
    /// so a conflict here only ever means this exact blob is already saved).
    public func queueBlobUpload(_ upload: BlobUpload) async throws -> BlobUploadOutcome {
        // Fix round 2 (N1, security re-review): `upload()`'s own household-boundary check,
        // mirrored here - never queued for this zone if it's for a different household.
        // `.stillPending`, not `.unavailable`: this isn't about the transport being unreachable,
        // and `.stillPending` is what every caller already treats as "no special action, just
        // don't mark it done" (it simply never becomes done, for this transport).
        guard upload.householdId == householdId else { return .stillPending }
        guard await ensureZoneQueuedIfAccountAllows() else { return .unavailable }

        let recordID = CKRecord.ID(recordName: upload.captureId.uuidString, zoneID: zoneID)
        lock.withLock { pendingBlobUploads[recordID] = upload }
        syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
        guard callbacks.active else { throw CancellationError() }
        try await syncEngine.sendChanges()
        guard await accountBindingAllows() else { throw CancellationError() }

        return lock.withLock {
            if confirmedSaves.removeValue(forKey: recordID) != nil {
                pendingBlobUploads.removeValue(forKey: recordID)
                return .uploaded
            }
            if quotaExceededRecordIDs.contains(recordID) {
                return .quotaExceeded
            }
            return .stillPending
        }
    }

    /// Fix round 2 items 3/4: `consumeBlob` already writes any blob this device has seen arrive
    /// straight to disk, unconditionally and as soon as it can - there is no in-memory cache left
    /// to drain ("`fetchedBlobs` must not retain ciphertext in memory after it's handled" is this
    /// method's whole contract now). Reading through `blobStore` keeps this meaningful for
    /// `HouseholdSyncer.downloadMissingBlobs`'s shared "ask, then consume" shape, which every
    /// transport implements the same way even though this one only ever hands back what it
    /// already wrote itself.
    public func downloadBlob(captureId: UUID) async throws -> Data? {
        try? blobStore.loadCiphertext(captureId: captureId)
    }

    /// Queues physical deletion of a capture's `Blob` record (item A1). Fix round 2 item 2:
    /// returns whether the delete is actually *confirmed*, same as `deleteEvents`.
    public func queueBlobDeletion(captureId: UUID) async throws -> DeletionOutcome {
        guard await ensureZoneQueuedIfAccountAllows() else { return .stillPending }

        let recordID = CKRecord.ID(recordName: captureId.uuidString, zoneID: zoneID)
        lock.withLock {
            _ = pendingBlobUploads.removeValue(forKey: recordID)  // item 6: a queued save must never still fire after we've decided to delete.
            nonTransientFailures.removeValue(forKey: recordID)
            quotaExceededRecordIDs.remove(recordID)
            backoffByRecordID.removeValue(forKey: recordID)
        }
        syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
        syncEngine.state.add(pendingRecordZoneChanges: [.deleteRecord(recordID)])
        guard callbacks.active else { throw CancellationError() }
        try await syncEngine.sendChanges()
        guard await accountBindingAllows() else { throw CancellationError() }

        return lock.withLock {
            guard confirmedDeletedRecordIDs.contains(recordID) else { return .stillPending }
            confirmedDeletedRecordIDs.remove(recordID)
            return .confirmed
        }
    }

    /// `queueBlobUpload`'s exact counterpart for a document's encrypted PDF blob (docs/briefs/
    /// testflight-document-sync-and-household-setup.md).
    public func queueDocumentBlobUpload(_ upload: DocumentBlobUpload) async throws -> BlobUploadOutcome {
        // Fix round 2 (N1, security re-review): `queueBlobUpload`'s own guard, mirrored here.
        guard upload.householdId == householdId else { return .stillPending }
        guard await ensureZoneQueuedIfAccountAllows() else { return .unavailable }

        let recordID = Self.documentBlobRecordID(documentId: upload.documentId, zoneID: zoneID)
        lock.withLock { pendingDocumentBlobUploads[recordID] = upload }
        syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
        guard callbacks.active else { throw CancellationError() }
        try await syncEngine.sendChanges()
        guard await accountBindingAllows() else { throw CancellationError() }

        return lock.withLock {
            if confirmedSaves.removeValue(forKey: recordID) != nil {
                pendingDocumentBlobUploads.removeValue(forKey: recordID)
                return .uploaded
            }
            if quotaExceededRecordIDs.contains(recordID) {
                return .quotaExceeded
            }
            return .stillPending
        }
    }

    /// `downloadBlob`'s exact counterpart: `consumeDocumentBlob` (below) already writes any
    /// document blob this device has seen arrive straight to disk, the same "no in-memory cache
    /// to drain" contract `downloadBlob` documents for captures.
    public func downloadDocumentBlob(documentId: UUID) async throws -> Data? {
        try? documentBlobStore.loadCiphertext(documentId: documentId)
    }

    /// Fix round 2 (N3, security re-review): see `SyncTransport.shutdown`'s own doc comment.
    public func shutdown() {
        callbacks.stop()
        let cancel = lock.withLock {
            guard !isShutDown else { return false }
            isShutDown = true
            pendingUploads.removeAll()
            pendingBlobUploads.removeAll()
            pendingDocumentBlobUploads.removeAll()
            pendingKeyUploads.removeAll()
            fetchedHouseholdKeys.removeAll()
            observedRemoteHouseholdKeyIds.removeAll()
            confirmedSaves.removeAll()
            confirmedDeletedRecordIDs.removeAll()
            backoffByRecordID.removeAll()
            nonTransientFailures.removeAll()
            quotaExceededRecordIDs.removeAll()
            zoneSaveQueued = false
            return true
        }
        if cancel, let engine = syncEngine {
            Task { await engine.cancelOperations() }
        }
    }

    /// `queueBlobDeletion`'s exact counterpart for a document.
    public func queueDocumentBlobDeletion(documentId: UUID) async throws -> DeletionOutcome {
        guard await ensureZoneQueuedIfAccountAllows() else { return .stillPending }

        let recordID = Self.documentBlobRecordID(documentId: documentId, zoneID: zoneID)
        lock.withLock {
            _ = pendingDocumentBlobUploads.removeValue(forKey: recordID)
            nonTransientFailures.removeValue(forKey: recordID)
            quotaExceededRecordIDs.remove(recordID)
            backoffByRecordID.removeValue(forKey: recordID)
        }
        syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
        syncEngine.state.add(pendingRecordZoneChanges: [.deleteRecord(recordID)])
        guard callbacks.active else { throw CancellationError() }
        try await syncEngine.sendChanges()
        guard await accountBindingAllows() else { throw CancellationError() }

        return lock.withLock {
            guard confirmedDeletedRecordIDs.contains(recordID) else { return .stillPending }
            confirmedDeletedRecordIDs.remove(recordID)
            return .confirmed
        }
    }

    /// Queues the household's key as a pending `HouseholdKey` record save (item A1); skipped
    /// entirely once this device has ever seen that record arrive remotely
    /// (`observedRemoteHouseholdKeyIds`), since the key never changes once a household has one -
    /// no per-id existence check needed, unlike the direct-RPC version this replaced.
    public func queueHouseholdKeyUpload(_ upload: HouseholdKeyUpload) async throws {
        guard upload.householdId == householdId, upload.keyData.count == 32,
            !(lock.withLock { observedRemoteHouseholdKeyIds.contains(upload.householdId) }) else { return }
        guard await ensureZoneQueuedIfAccountAllows() else { return }
        let recordID = CKRecord.ID(recordName: upload.householdId.uuidString, zoneID: zoneID)
        lock.withLock { pendingKeyUploads[recordID] = upload }
        syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
        guard callbacks.active else { throw CancellationError() }
        try await syncEngine.sendChanges()
        guard await accountBindingAllows() else { throw CancellationError() }
    }

    /// Fix round 2 item 5 (L5): drains `fetchedHouseholdKeys` (a key this device fetched but
    /// hasn't yet durably stored - the retry buffer `consumeHouseholdKey` fills when the
    /// Keychain write fails) first; falls back to echoing this device's own local key so
    /// `HouseholdSyncer.syncHouseholdKey`'s now-unconditional pull-and-compare still has
    /// something to compare on a device that already adopted its key through the push path.
    public func downloadHouseholdKey(householdId: UUID) async throws -> Data? {
        guard householdId == self.householdId, await accountBindingAllows() else { return nil }
        if let pending = lock.withLock({ fetchedHouseholdKeys[householdId] }) {
            return pending
        }
        return (try? keyStore.loadKey(householdId: householdId))?.withUnsafeBytes { Data($0) }
    }

    /// Fix round 2 item 7: queues the household zone's save - harmless/idempotent if it already
    /// exists - once confirmed safe for the account currently signed in, and only the first time
    /// per launch (`zoneSaveQueued`). Called from the start of every method below that asks
    /// `CKSyncEngine` to send something, so nothing here ever reaches the network before this
    /// check has run. `false` means "never mind, don't proceed" - a signed-out or mismatched
    /// account, surfaced to the caller the same way "nothing happened this pass" already is for
    /// an unavailable transport.
    private func ensureZoneQueuedIfAccountAllows() async -> Bool {
        guard await accountBindingAllows() else { return false }
        let alreadyQueued = lock.withLock {
            defer { zoneSaveQueued = true }
            return zoneSaveQueued
        }
        if !alreadyQueued {
            syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
        }
        return true
    }

    /// A data access check has no authority to choose an account.
    /// Verify again for autonomous work and after network suspension.
    private func accountBindingAllows(receiving: Bool = false) async -> Bool {
        guard !Task.isCancelled, !lock.withLock({ isShutDown }), await currentAccountID == selected.account,
            (try? store.allowsSync(selected, receiving: receiving)) == true else { return false }
        return !Task.isCancelled && !lock.withLock { isShutDown }
    }

    private func makeRecord(for envelope: EventEnvelope) throws -> CKRecord {
        let recordID = CKRecord.ID(recordName: envelope.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: Self.eventRecordType, recordID: recordID)
        record.encryptedValues["envelope"] = try HomerJSON.encoder.encode(envelope)
        return record
    }

    private func makeRecord(for upload: BlobUpload) -> CKRecord {
        let recordID = CKRecord.ID(recordName: upload.captureId.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: Self.blobRecordType, recordID: recordID)
        record["ciphertext"] = CKAsset(fileURL: upload.fileURL)
        return record
    }

    /// A document's `DocumentBlob` record name - never a bare `documentId.uuidString` the way a
    /// capture's `Blob` record name is, so the two can never collide on `(recordName, zoneID)`
    /// even across record types (`documentBlobRecordType`'s own doc comment).
    private static func documentBlobRecordID(documentId: UUID, zoneID: CKRecordZone.ID) -> CKRecord.ID {
        CKRecord.ID(recordName: "doc-\(documentId.uuidString)", zoneID: zoneID)
    }

    /// Fix round 1 item H1 (security review): the document id a `fetched.deletions` entry
    /// purges, if any - `documentBlobRecordID`'s own inverse, scoped to this transport's own
    /// zone and record type. Pure parsing with no CloudKit network dependency, factored out so
    /// it's directly testable (`CKRecord.ID`/`CKRecordZone.ID` need no live account to construct)
    /// unlike the delegate callback that calls it.
    static func documentIdForDirectBlobDeletion(recordID: CKRecord.ID, recordType: CKRecord.RecordType, zoneID: CKRecordZone.ID) -> UUID? {
        guard recordID.zoneID == zoneID, recordType == documentBlobRecordType, recordID.recordName.hasPrefix("doc-") else { return nil }
        return UUID(uuidString: String(recordID.recordName.dropFirst("doc-".count)))
    }

    private func makeRecord(for upload: DocumentBlobUpload) -> CKRecord {
        let recordID = Self.documentBlobRecordID(documentId: upload.documentId, zoneID: zoneID)
        let record = CKRecord(recordType: Self.documentBlobRecordType, recordID: recordID)
        record["ciphertext"] = CKAsset(fileURL: upload.fileURL)
        return record
    }

    private func makeRecord(for upload: HouseholdKeyUpload) -> CKRecord {
        let recordID = CKRecord.ID(recordName: upload.householdId.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: Self.householdKeyRecordType, recordID: recordID)
        record.encryptedValues["keyData"] = upload.keyData
        return record
    }

    /// `fileprivate`, not `private`: `CloudKitHouseholdDiscovery.summarize` (below, same file)
    /// decodes `Event` records the exact same way, to feed `HouseholdSummaryBuilder` - a plain
    /// static decode with no dependency on `self`, so sharing it needs no new instance access.
    fileprivate static func envelope(from record: CKRecord) -> EventEnvelope? {
        guard let data = record.encryptedValues["envelope"] as? Data else { return nil }
        guard var envelope = try? HomerJSON.decoder.decode(EventEnvelope.self, from: data) else { return nil }
        envelope = envelope.withRecordedAt(record.creationDate)
        return envelope
    }
}

extension CloudKitSyncTransport: SessionTransport {
    var selectedHousehold: UUID? { householdId }
    var accountRevision: UInt64 { requiresRestart ? 1 : 0 }
    var requiresRestart: Bool { lock.withLock { isShutDown } }
}

extension CloudKitSyncTransport: CKSyncEngineDelegate {
    public func nextFetchChangesOptions(
        _ context: CKSyncEngine.FetchChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.FetchChangesOptions {
        var options = context.options
        let allowed = await accountBindingAllows(receiving: true)
        options.scope = .zoneIDs(allowed && context.options.scope.contains(zoneID) ? [zoneID] : [])
        options.prioritizedZoneIDs = []
        return options
    }

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard callbacks.active else { return }
        switch event {
        case .accountChange(let change):
            if !records.keepsSession(change.changeType) { shutdown() }
            return
        case .stateUpdate, .fetchedRecordZoneChanges, .sentRecordZoneChanges:
            break
        default: return
        }

        guard await accountBindingAllows(receiving: true) else { shutdown(); return }
        do {
            try callbacks.perform {
                guard try store.allowsSync(selected, receiving: true) else { throw HouseholdLaunch.Failure.changed }
                try applyEvent(event, syncEngine: syncEngine)
            }
        } catch {
            // A later state update on the same engine would also include
            // the unapplied batch. Rebuild from the last durable cursor.
            shutdown()
        }
    }

    private func applyEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) throws {
        switch event {
        case .stateUpdate(let stateUpdate):
            guard lock.withLock({ fetchApplyFailureTracker.consumeMaySaveStateUpdate() })
            else { throw HouseholdLaunch.Failure.changed }
            let data = try JSONEncoder().encode(stateUpdate.stateSerialization)
            try store.saveSyncEngineState(data, for: selected)

        case .fetchedRecordZoneChanges(let fetched):
            // Fix round 1 item A2 (one consumption path): every modification this fetch returned
            // is handled right here, regardless of what triggered it - an explicit
            // `downloadNewEnvelopes()` call, `CKSyncEngine`'s own automatic syncing, or a silent
            // push - rather than buffered for a caller to drain later. Event modifications are
            // applied to `store` *before* any Blob/HouseholdKey modification is consumed (two
            // passes, not one), so item 5's liveness re-check below sees this same batch's own
            // deletion if the batch happens to carry both for the same capture.
            var newEnvelopes: [EventEnvelope] = []
            var otherRecords: [CKRecord] = []
            for modification in fetched.modifications {
                let record = modification.record
                // Fix round 2 item 6: scoped to this household's own zone. `CKSyncEngine`'s
                // private-database-wide fetch can carry records from *any* zone in the account -
                // another household this device once created or adopted, or a stale leftover -
                // and this transport is bound to exactly one.
                guard record.recordID.zoneID == self.zoneID else { continue }
                if record.recordType == Self.eventRecordType {
                    // Fix round 2 (N1, security re-review): a second check, below the zoneID
                    // one above - the *decoded* envelope's own `householdId` field must also
                    // match. Untrusted sync input is validated (SECURITY_BAR item 7): the zone a
                    // record arrived in and the household id its own JSON payload claims should
                    // always agree for anything this app itself ever wrote, but this is what
                    // stops a mismatched one from ever being appended if they somehow didn't.
                    if let envelope = Self.envelope(from: record), records.eventMatches(record.recordID, envelope) {
                        newEnvelopes.append(envelope)
                    }
                } else {
                    otherRecords.append(record)
                }
            }

            if !newEnvelopes.isEmpty {
                do {
                    try store.receive(newEnvelopes, for: selected)
                    _ = try? BlobTombstonePurge.clearPending(
                        in: store, blobStore: blobStore, documentBlobStore: documentBlobStore)
                    for envelope in newEnvelopes {
                        // Fix round 1 (H1, security review): shared with `HouseholdSyncer`'s own
                        // tombstone purge, so a capture's *and* a document's blob are purged here
                        // too - before this fix, this handler purged only a capture's.
                        try? BlobTombstonePurge.purge(for: envelope, in: store, blobStore: blobStore, documentBlobStore: documentBlobStore)
                    }
                } catch {
                    lock.withLock { fetchApplyFailureTracker.recordFetchFailedToApply() }
                    throw error
                }
            }

            for record in otherRecords {
                switch record.recordType {
                case Self.blobRecordType:
                    consumeBlob(record)
                case Self.documentBlobRecordType:
                    consumeDocumentBlob(record)
                case Self.householdKeyRecordType:
                    consumeHouseholdKey(record)
                default:
                    break
                }
            }

            // Fix round 1 (H1, security review): a second safety net alongside the event-
            // tombstone purge above - a `DocumentBlob` record can disappear from a fetch as a
            // `fetched.deletions` entry on its own (for example a manual CloudKit console
            // deletion, or any future path that deletes the record without ever committing a
            // `subject.deleted` event), with no event-side tombstone for the purge above to ever
            // see. Scoped to this household's own zone, like every other record this handler
            // reads (item 6).
            for deletion in fetched.deletions {
                guard let documentId = Self.documentIdForDirectBlobDeletion(recordID: deletion.recordID, recordType: deletion.recordType, zoneID: self.zoneID)
                else {
                    continue
                }
                try documentBlobStore.purgeLocalFile(documentId: documentId)
            }

        case .sentRecordZoneChanges(let sent):
            let now = Date()
            let zoneMissing = lock.withLock {
                var zoneMissing = false
                for saved in sent.savedRecords where saved.recordID.zoneID == zoneID {
                    _ = apply(.saved(creationDate: saved.creationDate), to: saved.recordID, now: now)
                }
                for failure in sent.failedRecordSaves where failure.record.recordID.zoneID == zoneID {
                    let outcome = SentChangeOutcome.failed(
                        code: failure.error.code,
                        reason: failure.error.localizedDescription,
                        serverRecordCreationDate: failure.error.serverRecord?.creationDate,
                    )
                    if apply(outcome, to: failure.record.recordID, now: now) {
                        zoneMissing = true
                    }
                }

                // Fix round 2 item 2 (M2 residual): a delete is confirmed - safe for
                // `deleteEvents`/`queueBlobDeletion` to report `.confirmed`, and so for
                // `HouseholdSyncer` to drop its own pending-deletion row - only once CloudKit
                // actually agrees the record is gone: a genuine confirmed delete, or a failure
                // whose code means "already gone" either way, so the end state is identical to a
                // successful one.
                for deletedID in sent.deletedRecordIDs where deletedID.zoneID == zoneID {
                    confirmedDeletedRecordIDs.insert(deletedID)
                }
                for failure in sent.failedRecordDeletes where failure.key.zoneID == zoneID {
                    switch failure.value.code {
                    case .unknownItem:
                        confirmedDeletedRecordIDs.insert(failure.key)
                    case .zoneNotFound, .userDeletedZone:
                        confirmedDeletedRecordIDs.insert(failure.key)
                        zoneMissing = true
                    default:
                        break  // not resolved either way yet; stays pending for a retry.
                    }
                }
                return zoneMissing
            }
            if zoneMissing {
                lock.withLock { zoneSaveQueued = false }  // item 7: queue it again on the next gated call.
                syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
            }

        default:
            break
        }
    }

    /// Fix round 2 items 3 and 4 (the download race; out-of-order blob): writes the ciphertext
    /// to disk unconditionally, keyed only by `captureId` - whether its `capture.added` already
    /// arrived earlier in this same batch (two passes, above), arrives in a later one, or never
    /// arrives at all because a deletion shows up instead. An orphan ciphertext with no capture
    /// yet is exactly what "kept... awaiting its event" means: `CaptureBlobStore
    /// .decryptedImageData` doesn't care when the file appeared, only that it's there once the
    /// capture and the key both are too. The liveness re-check runs *after* writing, not before -
    /// closing the download race (item 3) - and is deliberately `isCaptureTombstoned`, not
    /// `captureExists`, so the ordinary "blob arrived before its event" case is never treated as
    /// a deletion.
    private func consumeBlob(_ record: CKRecord) {
        guard let captureId = UUID(uuidString: record.recordID.recordName) else { return }
        guard let asset = record["ciphertext"] as? CKAsset, let fileURL = asset.fileURL else { return }
        // Fix round 1 item L1 (security review): a metadata-only size check - no content read -
        // before this ever loads the asset into memory.
        let maxBytes = BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: try? store.captureByteCount(captureId: captureId))
        guard let data = try? SharedQueue.CheckedFile(fileURL, cap: maxBytes, provider: true).contents() else { return }

        if !blobStore.hasLocalFile(captureId: captureId) {
            do {
                try blobStore.acceptDownload(data, captureId: captureId)
            } catch {
                // Fix round 1 item L3 (security review): a failed write (for example
                // `.completeFileProtection` while the device is locked) must never be treated as
                // done - the next `.stateUpdate` must not persist past this batch, so
                // `CKSyncEngine` delivers it again instead of this device losing the blob for good.
                lock.withLock { fetchApplyFailureTracker.recordFetchFailedToApply() }
                return
            }
        }
        if (try? store.isCaptureTombstoned(captureId: captureId)) == true {
            try? blobStore.purgeLocalFile(captureId: captureId)
        }
    }

    /// `consumeBlob`'s exact counterpart for a document - same write-first-then-re-check order
    /// (closing the same download race), same reasons for both (docs/briefs/testflight-document-
    /// sync-and-household-setup.md). The record name carries the `doc-` prefix
    /// `documentBlobRecordID` writes, stripped back off here to recover the documentId.
    private func consumeDocumentBlob(_ record: CKRecord) {
        guard record.recordID.recordName.hasPrefix("doc-") else { return }
        guard let documentId = UUID(uuidString: String(record.recordID.recordName.dropFirst("doc-".count))) else { return }
        guard let asset = record["ciphertext"] as? CKAsset, let fileURL = asset.fileURL else { return }
        // Fix round 1 item L1 (security review): same metadata-only size check as `consumeBlob`.
        let maxBytes = BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: try? store.documentByteCount(documentId: documentId))
        guard let data = try? SharedQueue.CheckedFile(fileURL, cap: maxBytes, provider: true).contents() else { return }

        if !documentBlobStore.hasLocalFile(documentId: documentId) {
            do {
                try documentBlobStore.acceptDownload(data, documentId: documentId)
            } catch {
                // Fix round 1 item L3: same "never treat a failed write as done" rule as
                // `consumeBlob`.
                lock.withLock { fetchApplyFailureTracker.recordFetchFailedToApply() }
                return
            }
        }
        if (try? store.isDocumentTombstoned(documentId: documentId)) == true {
            try? documentBlobStore.purgeLocalFile(documentId: documentId)
        }
    }

    /// Fix round 2 item 5 (L5): always runs the exact remote value through `keyStore.store`'s
    /// own comparison - a no-op if it matches what this device already has, the sticky conflict
    /// if it doesn't - rather than only the very first time this device has no key of its own
    /// yet. Before this fix, a device that already had a key never looked at what arrived here
    /// again, so a genuine divergence after that point was never detected. Drops the in-memory
    /// fetched copy only once the comparison has actually gone through - successfully stored, or
    /// a detected conflict - never on the optimistic assumption that it will: a Keychain write
    /// can fail, and `downloadHouseholdKey` (which `HouseholdSyncer.syncHouseholdKey` always
    /// calls) needs another chance to retry it on a later pass rather than silently losing the
    /// only copy this device ever saw.
    private func consumeHouseholdKey(_ record: CKRecord) {
        guard records.keyMatches(record.recordID) else { return }
        lock.withLock { _ = observedRemoteHouseholdKeyIds.insert(householdId) }
        guard let keyData = record.encryptedValues["keyData"] as? Data, keyData.count == 32 else { return }

        do {
            try keyStore.store(SymmetricKey(data: keyData), householdId: householdId)
            lock.withLock { _ = fetchedHouseholdKeys.removeValue(forKey: householdId) }
        } catch {
            lock.withLock {
                fetchedHouseholdKeys[householdId] = keyData
                if !(error is HouseholdKeyConflict) { fetchApplyFailureTracker.recordFetchFailedToApply() }
            }
        }
    }

    /// Applies one record's `resolveSentChange` resolution to `pendingUploads`/`confirmedSaves`/
    /// `nonTransientFailures`/`quotaExceededRecordIDs`/`backoffByRecordID`. Must be called with
    /// `lock` held. Returns whether the zone needs recreating, so the caller can do that - a
    /// `CKSyncEngine.state` mutation, best kept outside the lock - once, after the loop.
    private func apply(_ outcome: SentChangeOutcome, to recordID: CKRecord.ID, now: Date) -> Bool {
        switch resolveSentChange(outcome, now: now) {
        case .saved(let recordedAt):
            if pendingKeyUploads.removeValue(forKey: recordID) != nil {
                observedRemoteHouseholdKeyIds.insert(householdId)
            }
            pendingUploads.removeValue(forKey: recordID)
            nonTransientFailures.removeValue(forKey: recordID)
            quotaExceededRecordIDs.remove(recordID)
            backoffByRecordID.removeValue(forKey: recordID)
            confirmedSaves[recordID] = recordedAt
            return false
        case .pendingTransient:
            nonTransientFailures.removeValue(forKey: recordID)
            quotaExceededRecordIDs.remove(recordID)
            // Fix round 2 item 1: a transient failure is `CKSyncEngine`'s own retry concern - no
            // added backoff here, only for the two categories item 1 names, below.
            return false
        case .pendingNonTransient(let reason):
            // Stays in `pendingUploads` - never silently dropped - but remembered so
            // `pendingRecordIssue` can surface `.error` instead of masquerading as "still
            // syncing" forever.
            nonTransientFailures[recordID] = reason
            quotaExceededRecordIDs.remove(recordID)
            recordBackoffFailure(recordID, now: now)
            return false
        case .zoneMissing:
            nonTransientFailures.removeValue(forKey: recordID)
            quotaExceededRecordIDs.remove(recordID)
            backoffByRecordID.removeValue(forKey: recordID)  // the zone's being recreated; no reason to also back off.
            return true
        case .quotaExceeded:
            // Item 3: iCloud full maps to `.quotaExceeded`, not `.error` - for any record type,
            // not just blobs. Stays pending either way; the next attempt, once there is room and
            // backoff allows it, retries exactly like any other pending save.
            nonTransientFailures.removeValue(forKey: recordID)
            quotaExceededRecordIDs.insert(recordID)
            recordBackoffFailure(recordID, now: now)
            return false
        }
    }

    /// Must be called with `lock` held.
    private func recordBackoffFailure(_ recordID: CKRecord.ID, now: Date) {
        var backoff = backoffByRecordID[recordID] ?? RecordBackoff()
        backoff.attempts += 1
        backoff.retryNotBefore = now.addingTimeInterval(backoffDelay(forAttempt: backoff.attempts))
        backoffByRecordID[recordID] = backoff
    }

    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine,
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        // Fix round 2 item 7: never supplies a batch - so nothing is saved or deleted - unless
        // the account currently signed in is the one this household is bound to. This is the
        // defense against `CKSyncEngine`'s own autonomous background syncing; see
        // `accountBindingAllows`'s own documentation.
        guard await accountBindingAllows() else { return nil }

        let scope = context.options.scope
        let all = syncEngine.state.pendingRecordZoneChanges
        let hasDeletions = all.contains { if case .deleteRecord = $0 { return true }; return false }
        let permitted = hasDeletions ? (try? records.permittedDeletions(in: store)) ?? [] : []
        let now = Date()
        let backoffSnapshot = lock.withLock { backoffByRecordID }
        let changes = all.filter { change in
            guard scope.contains(change), Self.recordID(of: change).zoneID == zoneID else { return false }
            if case .deleteRecord(let id) = change, !permitted.contains(id) { return false }
            // Fix round 2 item 1 (M3): still backing off from a recent non-transient or
            // quota-exceeded failure - sit this pass out rather than spending a network round
            // trip on a record that's likely to fail again immediately.
            if let backoff = backoffSnapshot[Self.recordID(of: change)], backoff.retryNotBefore > now {
                return false
            }
            return true
        }
        guard !changes.isEmpty else { return nil }

        let batch = await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { recordID in
            guard self.callbacks.active, recordID.zoneID == self.zoneID,
                (try? self.store.allowsSync(self.selected)) == true else { return nil }
            if let id = self.lock.withLock({ self.pendingUploads[recordID] }) {
                guard let envelope = try? self.store.eventForUpload(id, in: self.householdId),
                    self.records.eventMatches(recordID, envelope) else { return nil }
                return try? self.makeRecord(for: envelope)
            }
            if let blobUpload = self.lock.withLock({ self.pendingBlobUploads[recordID] }) {
                guard blobUpload.householdId == self.householdId,
                      recordID == CKRecord.ID(recordName: blobUpload.captureId.uuidString, zoneID: self.zoneID),
                      UploadCheck.photo(blobUpload).allows(store: self.store, keys: self.keyStore,
                          photos: self.blobStore, papers: self.documentBlobStore) else { return nil }
                return self.makeRecord(for: blobUpload)
            }
            if let documentBlobUpload = self.lock.withLock({ self.pendingDocumentBlobUploads[recordID] }) {
                guard documentBlobUpload.householdId == self.householdId,
                      recordID == Self.documentBlobRecordID(documentId: documentBlobUpload.documentId, zoneID: self.zoneID),
                      UploadCheck.document(documentBlobUpload).allows(store: self.store, keys: self.keyStore,
                          photos: self.blobStore, papers: self.documentBlobStore) else { return nil }
                return self.makeRecord(for: documentBlobUpload)
            }
            if let keyUpload = self.lock.withLock({ self.pendingKeyUploads[recordID] }) {
                guard self.records.keyAvailable(keyUpload, for: recordID, in: self.keyStore),
                    !self.lock.withLock({ self.observedRemoteHouseholdKeyIds.contains(self.householdId) })
                else { return nil }
                return self.makeRecord(for: keyUpload)
            }
            return nil
        }
        guard let batch, await accountBindingAllows() else { return nil }
        if !batch.recordIDsToDelete.isEmpty {
            guard let live = try? records.permittedDeletions(in: store),
                batch.recordIDsToDelete.allSatisfy(live.contains) else { return nil }
        }
        return callbacks.active ? batch : nil
    }

    private static func recordID(of change: CKSyncEngine.PendingRecordZoneChange) -> CKRecord.ID {
        switch change {
        case .saveRecord(let id): return id
        case .deleteRecord(let id): return id
        @unknown default: return CKRecord.ID(recordName: UUID().uuidString)  // never matches a real backoff entry.
        }
    }
}

/// Fix round 2 item 1 (M3): per-record backoff state - how many consecutive non-transient or
/// quota-exceeded failures in a row, and when it's next eligible for a retry.
struct RecordBackoff: Equatable {
    var attempts = 0
    var retryNotBefore = Date.distantPast
}

/// Fix round 2 item 1 (M3): the backoff delay before retrying a record's `attempts`-th
/// non-transient or quota-exceeded failure in a row - pure, so it's directly testable without a
/// live `CKSyncEngine`, the same way `resolveSentChange` is. Capped exponential: 30s, 60s, 120s,
/// ... capped at the 8th attempt (~64 minutes) - long enough that a record that's genuinely stuck
/// (truly over quota; a malformed save) doesn't spend a network round trip on every single sync
/// pass, short enough that freeing up space or fixing the record is still picked up within a
/// sync pass or two of a reasonable interval, not "next app launch only."
func backoffDelay(forAttempt attempts: Int) -> TimeInterval {
    let capped = min(max(attempts, 1), 8)
    return 30.0 * pow(2.0, Double(capped - 1))
}

/// Fix round 2 item 8 ("no silent drop on append"): tracks whether the most recent
/// `.fetchedRecordZoneChanges` batch failed to apply locally, across the `.stateUpdate` event
/// `CKSyncEngine` emits right after to persist its advanced progress - pulled out as its own
/// small, pure state machine (no `CKSyncEngine` needed) the same way `resolveSentChange` is, so
/// this decision - "may I persist this state update, or must I skip it and ask for a refetch
/// instead" - is directly testable.
struct FetchApplyFailureTracker: Equatable {
    private var failed = false

    mutating func recordFetchFailedToApply() {
        failed = true
    }

    /// Call exactly once per `.stateUpdate` event. Returns whether that update is safe to
    /// persist - `false` means the batch immediately before it failed to apply, so persisting
    /// would permanently skip past it (deletions included in that batch, included). The flag
    /// resets either way, since this call is what handles it.
    mutating func consumeMaySaveStateUpdate() -> Bool {
        defer { failed = false }
        return !failed
    }
}

/// Fix round 1 item D11: the real half of "second device joins the existing household" - looks
/// for an existing `household-<uuid>` zone in the private database before the app ever creates
/// one of its own.
public struct CloudKitHouseholdDiscovery: AccountDiscovery {
    func signedInAccount() async throws -> String {
        let container = CKContainer(identifier: CloudKitSyncTransport.containerIdentifier)
        return try await container.userRecordID().recordName
    }

    private static let zoneNamePrefix = "household-"

    public init() {}

    public func discoverExistingHouseholds() async throws -> [UUID] {
        let container = CKContainer(identifier: CloudKitSyncTransport.containerIdentifier)
        let zones = try await container.privateCloudDatabase.allRecordZones()
        return zones.compactMap { zone in
            let name = zone.zoneID.zoneName
            guard name.hasPrefix(Self.zoneNamePrefix) else { return nil }
            return UUID(uuidString: String(name.dropFirst(Self.zoneNamePrefix.count)))
        }
    }

    /// Fix round 1 item L2 (security review): the most pages `summarize` ever reads for one
    /// household, win or lose - caps memory and latency for a household with a genuinely long
    /// history, on top of the per-call timeout `HouseholdBootstrapper.summaries(for:)` already
    /// wraps this in. A household that doesn't finish within this many pages still returns
    /// whatever it folded so far (a partial, honestly smaller count) rather than reading forever;
    /// in practice the timeout is expected to fire first for a household that's actually stuck.
    private static let maxSummaryPages = 20

    /// Reads every `Event` record in `householdId`'s own zone (a `TRUEPREDICATE` query, scoped
    /// to the zone - CloudKit's documented way to fetch "every record of this type", needing no
    /// queryable index on a custom field *in principle*, though a `TRUEPREDICATE` `CKQuery` in
    /// practice still needs a queryable index on `recordName` deployed for the `Event` record
    /// type in production CloudKit - see this PR's own description for what the owner needs to
    /// deploy) and folds them with `HouseholdSummaryBuilder.fold`/`finish` page by page (fix
    /// round 1 item L2: never collects the whole set into one array first, unlike before this
    /// fix - a household with a long history no longer holds its entire event history in memory
    /// just to extract a few counts), the same logic `InMemoryHouseholdDiscovery.summarize` folds
    /// its fake cloud's envelopes with via `HouseholdSummaryBuilder.build`. `desiredKeys:
    /// ["envelope"]` fetches only the field this actually needs, not every field a future
    /// record shape might add. This never adopts the household (no `store.append` - that only
    /// happens once the owner actually chooses it, `HouseholdBootstrapper.adopt`) and is
    /// read-only: no record is saved, changed or deleted here.
    ///
    /// Unverifiable in this environment, like the rest of this file (no iCloud account in the
    /// simulator) - this compiles and follows CloudKit's documented query pattern, but nothing
    /// here has run against a real multi-household account. `pnpm ios:test`/`pnpm ios:build`
    /// cover compilation; the exit criteria's "multiple households" test coverage is against
    /// `InMemoryHouseholdDiscovery`.
    public func summarize(householdId: UUID) async throws -> HouseholdSummary {
        let container = CKContainer(identifier: CloudKitSyncTransport.containerIdentifier)
        let zoneID = CKRecordZone.ID(zoneName: "\(Self.zoneNamePrefix)\(householdId.uuidString)", ownerName: CKCurrentUserDefaultName)
        let query = CKQuery(recordType: CloudKitSyncTransport.eventRecordType, predicate: NSPredicate(value: true))

        var state = HouseholdSummaryBuilder.FoldState()
        var cursor: CKQueryOperation.Cursor?
        var pagesRead = 0
        repeat {
            let page =
                if let cursor {
                    try await container.privateCloudDatabase.records(continuingMatchFrom: cursor, desiredKeys: ["envelope"])
                } else {
                    try await container.privateCloudDatabase.records(matching: query, inZoneWith: zoneID, desiredKeys: ["envelope"])
                }
            for (_, matchResult) in page.matchResults {
                if case .success(let record) = matchResult, record.recordID.zoneID == zoneID,
                    let envelope = CloudKitSyncTransport.envelope(from: record),
                    envelope.householdId == householdId, record.recordID.recordName == envelope.id.uuidString {
                    state = HouseholdSummaryBuilder.fold(state, applying: envelope)
                }
            }
            cursor = page.queryCursor
            pagesRead += 1
        } while cursor != nil && pagesRead < Self.maxSummaryPages

        return HouseholdSummaryBuilder.finish(householdId: householdId, state: state)
    }
}

/// An explicit recovery gesture is the only reason to bypass the zone's
/// change cursor. One read from the existing private zone, no save, bind,
/// engine reset, subscription or broad refetch. See offline-files.md.
extension CloudKitSyncTransport: OriginalDownloading {
    var copyService: CopyService { .iCloud }

    static func originalID(_ request: OriginalRequest) -> CKRecord.ID {
        let zone = CKRecordZone.ID(
            zoneName: "household-\(request.household.uuidString)", ownerName: CKCurrentUserDefaultName)
        return request.document
            ? documentBlobRecordID(documentId: request.subject, zoneID: zone)
            : CKRecord.ID(recordName: request.subject.uuidString, zoneID: zone)
    }

    /// Consume the staged file while the record and asset are still alive.
    /// This bounds the app's read, not the system's network transfer.
    static func readOriginal(_ record: CKRecord, for request: OriginalRequest) throws -> Data {
        let type = request.document ? documentBlobRecordType : blobRecordType
        guard record.recordType == type, record.recordID == originalID(request),
            request.expectedSize > BlobSizeLimit.gcmOverheadBytes,
            request.expectedSize <= BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: nil),
            let asset = record["ciphertext"] as? CKAsset, let url = asset.fileURL
        else { throw FileRecoveryError.mismatch }
        return try withExtendedLifetime((record, asset)) {
            guard let file = try? SharedQueue.CheckedFile(url, cap: request.expectedSize, provider: true),
                file.stamp.size == request.expectedSize, let contents = try? file.contents()
            else { throw FileRecoveryError.mismatch }
            return contents
        }
    }

    func fetchOriginal(_ request: OriginalRequest) async throws -> Data? {
        let id = Self.originalID(request)
        func validate() async throws {
            try Task.checkCancellation()
            guard request.household == householdId, id.zoneID == zoneID,
                request.account == selected.account, await accountBindingAllows()
            else { throw FileRecoveryError.account }
        }
        try await validate()
        do {
            // FileRecovery also checks the active Apple account before and
            // after this call. Never use the auto-binding sync helper here.
            let record = try await container.privateCloudDatabase.record(for: id)
            try await validate()
            return try Self.readOriginal(record, for: request)
        } catch let error as CKError where error.code == .unknownItem {
            try await validate()
            return nil
        }
    }
}
