import CryptoKit
import Foundation
import HomerContracts
import HomerDomain

/// Orchestrates one sync pass: upload whatever this device has written that isn't confirmed
/// saved yet, then download whatever other devices have written since last time. Appends
/// everything it gets back to `store`, which is what fills in `recordedAt` and, for downloaded
/// envelopes, inserts them and updates projections.
///
/// Phase 1c adds the household key and captures' encrypted blobs to the same pass
/// (docs/briefs/phase-1c-capture-and-encrypted-blobs.md), and adds `deleteCapture`: capture
/// deletion needs both `store` and `transport` together, which is exactly what this type already
/// holds, so it is the natural place for that orchestration too rather than a separate type.
public final class HouseholdSyncer: Sendable {
    private let store: HouseholdStore
    private let transport: any SyncTransport
    private let lifetime = SyncLifetime()
    private let passes = SyncQueue()

    public var needsNewEngine: Bool {
        (transport as? any SessionTransport)?.requiresRestart == true
    }

    public func canRestartEngine(for owner: UUID) async -> Bool {
        guard needsNewEngine, lifetime.active, let account = await transport.currentAccountID,
            let scope = CloudScope(owner, account) else { return false }
        return (try? store.allowsSync(scope, receiving: true)) == true && lifetime.active
    }
    public let recovery: FileRecovery
    private let keyStore: any HouseholdKeyStoring
    private let blobStore: CaptureBlobStore
    private let documentBlobStore: DocumentBlobStore

    public init(
        store: HouseholdStore, transport: any SyncTransport, keyStore: any HouseholdKeyStoring,
        blobStore: CaptureBlobStore, documentBlobStore: DocumentBlobStore,
    ) {
        self.store = store
        self.transport = transport
        self.keyStore = keyStore
        self.blobStore = blobStore
        self.documentBlobStore = documentBlobStore
        recovery = FileRecovery(store: store, keys: keyStore, transport: transport as? any OriginalDownloading,
                                photos: blobStore, pdfs: documentBlobStore)
    }

    /// The status the app's sync indicator should show right now, without starting a sync pass.
    public var status: SyncStatus {
        get async {
            do {
                if case .localOnly = try store.launchState() { return .iCloudOff }
            } catch { return .error }
            switch await transport.availability {
            case .iCloudOff:
                return .iCloudOff
            case .error:
                return .error
            case .quotaExceeded:
                // Fix round 2 item 1: no longer reachable from `availability` itself (quota is a
                // per-record concern now - see `pendingRecordIssue`), but handled for
                // exhaustiveness in case a future transport ever did report it this way.
                return .quotaExceeded
            case .available:
                do {
                    guard lifetime.active, let current = await transport.currentAccountID, CloudScope.valid(current)
                    else { return .error }
                    let state = try store.launchState()
                    if let id = try state.id ?? store.selectedRestore()?.household {
                        if let bound = try store.boundAccountID(householdId: id) {
                            guard CloudScope.valid(bound) else { return .error }
                            if bound != current { return .differentAccount }
                        } else { return .syncing }
                    }
                    if needsNewEngine { return .error }
                    guard case .established = state else { return .syncing }
                    // Fix round 2 item 1 (M3): a stuck or over-quota record is surfaced here, for
                    // the UI, without ever gating `syncOnce` on it (that would block every other
                    // record, and deletions, right along with it).
                    switch await transport.pendingRecordIssue {
                    case .quotaExceeded: return .quotaExceeded
                    case .error: return .error
                    case .available, .iCloudOff, nil: break
                    }
                    if try store.hasQuotaExceededBlob() || store.hasQuotaExceededDocumentBlob() { return .quotaExceeded }
                    let pendingEnvelopes = try store.pendingEnvelopes()
                    let pendingBlobs = try store.pendingBlobUploads()
                    // Fix round 1 (notes, security review): document blob uploads counted too -
                    // before this fix, a PDF still uploading could show "synced" while it was
                    // genuinely still pending.
                    let pendingDocumentBlobs = try store.pendingDocumentBlobUploads()
                    let deletionsComplete = try store.pendingEventDeletions().isEmpty
                        && store.pendingBlobDeletions().isEmpty && store.pendingDocumentBlobDeletions().isEmpty
                    return (pendingEnvelopes.isEmpty && pendingBlobs.isEmpty && pendingDocumentBlobs.isEmpty && deletionsComplete)
                        ? .synced : .syncing
                } catch {
                    return .error
                }
            }
        }
    }

    /// Runs one sync pass: events first, then the household key, then captures' encrypted
    /// blobs, then any deletions still owed to the cloud. Events come first on purpose: a
    /// brand-new device's very first pass doesn't know its own `householdId` until the
    /// `household.created` event it downloads here gets appended, and `syncHouseholdKey` needs
    /// that id to know which key to ask for - putting events first means one pass is enough for
    /// a new device to learn its household *and* fetch the key, rather than needing a second
    /// pass just for the key.
    ///
    /// A no-op (not an error) when the transport isn't available - callers that want
    /// `.iCloudOff`/`.error` reflected in the UI should check `status` (or the transport's
    /// `availability`) rather than treat a skipped sync as a failure.
    ///
    /// Fix round 1 item A3: each phase after the initial event exchange runs even if an earlier
    /// one threw - in particular, a household-key conflict (item 8) must never stop deletions
    /// from reaching the cloud. The first error any phase raises is what this throws, once every
    /// phase has had its turn.
    public func syncOnce() async throws {
        guard lifetime.active else { return }
        try await passes.run { [self] in try await runPass() }
    }

    private func runPass() async throws {
        guard lifetime.active else { return }
        _ = try lifetime.perform { try clearRemovedFiles() }
        if case .localOnly = try store.launchState() { return }
        guard await transport.availability == .available,
            let session = await SyncSession(store: store, transport: transport, lifetime: lifetime)
        else { return }

        let expected: CloudScope?
        switch try store.launchState() {
        case .localOnly: return
        case .empty:
            // A real restore already has a durable, explicit selection.
            // An unscoped first download is for isolated test transports.
            expected = try store.selectedRestore()
            if let chosen = expected {
                guard chosen == session.scope(chosen.household) else { return }
            } else if transport is CloudKitSyncTransport { return }
        case .established(let id):
            guard let scope = session.scope(id) else { return }
            if transport is CloudKitSyncTransport {
                guard try store.allowsSync(scope) else { return }
            } else {
                guard try session.apply({
                    try store.bindAccountIfNeeded(householdId: id, accountID: scope.account)
                }) else { return }
            }
            expected = scope
            let pending = try store.pendingEnvelopes().filter(scope.accepts)
            if !pending.isEmpty {
                let pass = HouseholdPass(session: session, scope: scope)
                let confirmed = try await pass.call { try await transport.upload(pending) }
                let ids = Set(pending.map(\.id))
                guard confirmed.allSatisfy({ ids.contains($0.id) }) else { throw HouseholdLaunch.Failure.changed }
                try session.apply { try store.receive(confirmed, for: scope) }
            }
        }

        try await session.checkLogin()
        if let expected, try !store.allowsSync(expected, receiving: true) { return }
        let incoming = try await transport.downloadNewEnvelopes()
        // A database-wide fetch can also contain other households. Only
        // the selected one may contribute events, keys or file removals.
        let downloaded = expected.map { scope in incoming.filter { $0.householdId == scope.household } } ?? incoming
        try await session.deliver(downloaded, expected: expected) {
            try purgeLocalFiles(forTombstonesIn: downloaded)
            _ = try clearRemovedFiles()
        }
        guard case .established(let id) = try store.launchState(), let scope = session.scope(id),
            expected == nil || expected == scope, try store.allowsSync(scope) else { return }
        let pass = HouseholdPass(session: session, scope: scope)

        var firstError: Error?
        for phase in [syncHouseholdKey, uploadPendingBlobs, downloadMissingBlobs,
                      uploadPendingDocumentBlobs, downloadMissingDocumentBlobs, processPendingDeletions] {
            try await pass.allowed()
            do { try await phase(pass) } catch { firstError = firstError ?? error }
        }
        try await pass.allowed()
        if let firstError { throw firstError }
    }

    /// Returns false if a file remains for a later attempt. A successful
    /// database transaction is never presented as a failed save.
    @discardableResult
    public func clearRemovedFiles() throws -> Bool {
        try BlobTombstonePurge.clearPending(in: store, blobStore: blobStore, documentBlobStore: documentBlobStore)
    }

    /// Fix round 1 item 5 (security H1/M2/M4): whichever device processes a tombstone - the one
    /// that deleted it, or one that merely learned about it via sync - must purge the capture's
    /// local ciphertext file, not just its event/projection rows (`HouseholdStore.append` already
    /// handles those). Fix round 1 (H1, security review PR #24): delegates to the shared
    /// `BlobTombstonePurge` helper, which `CloudKitSyncTransport`'s own `.fetchedRecordZoneChanges`
    /// handler also calls - the one place that decides this, so the two paths can't drift apart
    /// the way they once did (the real-CloudKit path purged a capture's blob but never a
    /// document's).
    private func purgeLocalFiles(forTombstonesIn envelopes: [EventEnvelope]) throws {
        for envelope in envelopes {
            try BlobTombstonePurge.purge(for: envelope, in: store, blobStore: blobStore, documentBlobStore: documentBlobStore)
        }
    }

    /// Fix round 2 (N3, security re-review): call before discarding this syncer in favor of a
    /// new one bound to a *different* household (`AppEnvironment.adoptHousehold`, right before
    /// `HouseholdBootstrapper.adopt` may wipe that same household out from under it) - stops the
    /// transport from persisting any further state for the household it was bound to. See
    /// `SyncTransport.shutdown`'s own doc comment.
    /// Leave the local recovery and reading tools available after a sign-out.
    public func accountChanged() {
        if transport is CloudKitSyncTransport { transport.shutdown() }
    }

    public func shutdown() {
        lifetime.stop()
        recovery.stop()
        transport.shutdown()
    }

    /// Deletes a capture: appends the `capture.deleted`/`subject.deleted` pair (which also
    /// purges the capture's `capture.added` event, its projection row and queues its blob for
    /// remote deletion - `HouseholdStore.append`'s reaction to seeing `capture.deleted`, the same
    /// reaction a device *receiving* that event via sync gets too), removes the local blob file,
    /// and lets the next steps of a sync pass carry the deletion to the cloud. Physical deletion,
    /// everywhere (ADR-0007).
    public func deleteCapture(householdId: UUID, captureId: UUID, context: CommandContext) throws {
        let envelopes = try Commands.deleteCapture(householdId: householdId, captureId: captureId, context: context)
        try store.append(envelopes)
        guard let first = envelopes.first, try store.appliedDeletion(first) else { throw MoveInputError.reference }
        try blobStore.purgeLocalFile(captureId: captureId)
    }

    /// `deleteCapture`'s exact counterpart for a document (docs/briefs/testflight-document-sync-
    /// and-household-setup.md): appends the single `subject.deleted` tombstone
    /// (`DocumentCommands.deleteDocument` - which also queues the blob *and* every other event
    /// on the document's stream for remote deletion, and removes the document's local Proposals
    /// and attempt row, via `HouseholdStore.append`'s reaction to seeing it - fix round 1, M2,
    /// security review), then removes the local blob file. Full physical deletion, matching a
    /// capture's own (ADR-0007) - the document's classification, extraction and review events do
    /// not survive this, only the content-free tombstone does.
    public func deleteDocument(householdId: UUID, documentId: UUID, context: CommandContext) throws {
        let envelope = try DocumentCommands.deleteDocument(householdId: householdId, documentId: documentId, context: context)
        try store.append([envelope])
        guard try store.appliedDeletion(envelope) else { throw MoveInputError.reference }
        try documentBlobStore.purgeLocalFile(documentId: documentId)
    }

    /// `deleteDocument`'s exact counterpart for a box (docs/briefs/
    /// phase-2d-diy-and-container-moves.md part 2d-2): appends the single `subject.deleted`
    /// tombstone (`BoxCommands.deleteBox` - which also queues every other event on the box's
    /// stream for remote deletion via `HouseholdStore.append`'s reaction to seeing it). No local
    /// blob step - a box has none of its own; any contents photo is a separate capture subject,
    /// deleted independently through `deleteCapture`.
    public func deleteBox(householdId: UUID, boxId: UUID, context: CommandContext) throws {
        let envelope = try BoxCommands.deleteBox(householdId: householdId, boxId: boxId, context: context)
        try store.append([envelope])
    }

    // --- household key -------------------------------------------------------------------------

    /// Uploads this device's key if it has one (a no-op remotely once any device's upload has
    /// landed), and - Fix round 2 item 5 (L5), *always*, not only when this device has no key of
    /// its own yet - pulls whatever the transport currently reports remotely and runs it through
    /// `keyStore.store`'s own comparison: a no-op when it matches what this device already has,
    /// and the sticky conflict when it doesn't. Before this fix, a device that already had a
    /// local key only ever uploaded it and never compared against the remote copy again, so a
    /// genuine divergence was never detected once either side had adopted a key. Rejects remote
    /// key data that isn't exactly 32 bytes outright. `syncOnce` makes sure a conflict here still
    /// doesn't block any other phase, but it is not hidden here.
    private func syncHouseholdKey(_ pass: HouseholdPass) async throws {
        let householdId = pass.owner
        if let key = try keyStore.loadKey(householdId: householdId) {
            let keyData = key.withUnsafeBytes { Data($0) }
            try await pass.call {
                try await transport.queueHouseholdKeyUpload(HouseholdKeyUpload(householdId: householdId, keyData: keyData))
            }
        }
        if let key = try await pass.call({ try await transport.downloadHouseholdKey(householdId: householdId) }) {
            guard key.count == 32 else { return }
            try pass.commit { try keyStore.store(SymmetricKey(data: key), householdId: householdId) }
        }
    }

    private func uploadPendingBlobs(_ pass: HouseholdPass) async throws {
        for pending in try store.pendingBlobUploads() where pending.householdId == pass.owner {
            guard pass.session.live else { throw CancellationError() }
            let upload = BlobUpload(captureId: pending.captureId, householdId: pending.householdId,
                                    fileURL: blobStore.fileURL(captureId: pending.captureId))
            guard UploadCheck.photo(upload).allows(store: store, keys: keyStore, photos: blobStore,
                                                   papers: documentBlobStore) else { continue }
            do {
                let outcome = try await pass.call { try await transport.queueBlobUpload(upload) }
                switch outcome {
                case .uploaded:
                    try pass.commit { try store.markBlobUploaded(captureId: pending.captureId) }
                case .quotaExceeded:
                    try pass.commit { try store.markBlobQuotaExceeded(captureId: pending.captureId) }
                case .stillPending, .unavailable:
                    break  // retried next pass; availability already gated this whole pass.
                }
            } catch {
                continue
            }
        }
    }

    /// Downloads ciphertext for any live capture this device does not have a local file for yet
    /// - no decryption attempted here (`CaptureBlobStore.decryptedImageData` does that, lazily,
    /// at display time), so this succeeds whether or not the household key has arrived.
    private func downloadMissingBlobs(_ pass: HouseholdPass) async throws {
        for capture in try store.allCaptures()
            where capture.householdId == pass.owner && !blobStore.hasLocalFile(captureId: capture.id) {
            guard let ciphertext = try await pass.call({ try await transport.downloadBlob(captureId: capture.id) })
            else { continue }
            try pass.commit { try consumeBlobCiphertext(captureId: capture.id, ciphertext: ciphertext) }
        }
    }

    /// Writes one capture's downloaded ciphertext to disk, then re-checks liveness - shared by
    /// `downloadMissingBlobs` (the known-capture, poll-driven path every transport uses here) and
    /// callable directly by a transport (`CloudKitSyncTransport.consumeBlob`) - or a test
    /// standing in for one - that learns of a blob before its capture's `capture.added` has
    /// arrived at all.
    ///
    /// Fix round 2 items 3 and 4: written first, *then* re-checked - a concurrent deletion (local,
    /// or a tombstone a fetch batch's event pass already applied) can only be observed once it's
    /// actually landed, and writing first closes the window a check-then-write order would leave
    /// open (item 3, the download race). The liveness check is deliberately `isCaptureTombstoned`,
    /// not `captureExists` - a capture that simply hasn't been *added* yet (the ordinary
    /// "blob-before-its-event" case, item 4) must never be purged the same way an actually-deleted
    /// one is; it stays on disk as an orphan ciphertext with no plaintext until `capture.added`
    /// arrives (nothing more has to happen for it to "attach" - `decryptedImageData` doesn't care
    /// when the file appeared) or a deletion arrives instead, at which point this exact check
    /// purges it like any other tombstoned capture's blob.
    public func consumeBlobCiphertext(captureId: UUID, ciphertext: Data) throws {
        // Fix round 1 item L1 (security review): a second check alongside
        // `CloudKitSyncTransport.consumeBlob`'s own metadata-only one, so a transport that hands
        // over `Data` directly with no file to check first (a fake transport in tests, or any
        // future one) still never writes an oversized ciphertext to disk.
        let maxBytes = BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: try store.captureByteCount(captureId: captureId))
        guard ciphertext.count <= maxBytes else { return }
        if !blobStore.hasLocalFile(captureId: captureId) {
            try blobStore.acceptDownload(ciphertext, captureId: captureId)
        }
        if try store.isCaptureTombstoned(captureId: captureId) {
            try blobStore.purgeLocalFile(captureId: captureId)
        }
    }

    // --- document blobs (docs/briefs/testflight-document-sync-and-household-setup.md): the
    // three methods above, mirrored exactly for documents -------------------------------------

    /// `uploadPendingBlobs`'s exact counterpart for documents.
    private func uploadPendingDocumentBlobs(_ pass: HouseholdPass) async throws {
        for pending in try store.pendingDocumentBlobUploads() where pending.householdId == pass.owner {
            guard pass.session.live else { throw CancellationError() }
            let upload = DocumentBlobUpload(documentId: pending.documentId, householdId: pending.householdId,
                                            fileURL: documentBlobStore.fileURL(documentId: pending.documentId))
            guard UploadCheck.document(upload).allows(store: store, keys: keyStore, photos: blobStore,
                                                      papers: documentBlobStore) else { continue }
            do {
                let outcome = try await pass.call { try await transport.queueDocumentBlobUpload(upload) }
                switch outcome {
                case .uploaded:
                    try pass.commit { try store.markDocumentBlobUploaded(documentId: pending.documentId) }
                case .quotaExceeded:
                    try pass.commit { try store.markDocumentBlobQuotaExceeded(documentId: pending.documentId) }
                case .stillPending, .unavailable:
                    break
                }
            } catch {
                continue
            }
        }
    }

    /// `downloadMissingBlobs`'s exact counterpart for documents.
    private func downloadMissingDocumentBlobs(_ pass: HouseholdPass) async throws {
        for document in try store.allDocuments()
            where document.householdId == pass.owner && !documentBlobStore.hasLocalFile(documentId: document.id) {
            guard let ciphertext = try await pass.call({ try await transport.downloadDocumentBlob(documentId: document.id) })
            else { continue }
            try pass.commit { try consumeDocumentBlobCiphertext(documentId: document.id, ciphertext: ciphertext) }
        }
    }

    /// `consumeBlobCiphertext`'s exact counterpart for documents - called by
    /// `downloadMissingDocumentBlobs` (the known-document, poll-driven path every transport uses
    /// here). Fix round 1 (doc fix, security review): `CloudKitSyncTransport.consumeDocumentBlob`
    /// does *not* call this - it has its own, separate write-then-recheck implementation (shared
    /// only for the tombstone purge, via `BlobTombstonePurge`, after fix round 1 item H1) for a
    /// document whose blob arrives before its `document.received` has. A test or future caller
    /// standing in for that case can still call this directly, same as before.
    public func consumeDocumentBlobCiphertext(documentId: UUID, ciphertext: Data) throws {
        // Fix round 1 item L1: `consumeBlobCiphertext`'s exact counterpart.
        let maxBytes = BlobSizeLimit.maxCiphertextBytes(knownPlaintextByteCount: try store.documentByteCount(documentId: documentId))
        guard ciphertext.count <= maxBytes else { return }
        if !documentBlobStore.hasLocalFile(documentId: documentId) {
            try documentBlobStore.acceptDownload(ciphertext, documentId: documentId)
        }
        if try store.isDocumentTombstoned(documentId: documentId) {
            try documentBlobStore.purgeLocalFile(documentId: documentId)
        }
    }

    // --- deletions owed to the cloud ---------------------------------------------------------

    /// Large moves can contain thousands of old versions. Limit each send
    /// and retain the individual outbox rows for unresolved records, even
    /// on a partial reply. A failure in one group cannot hold up the rest.
    static func drainEventDeletions(
        from store: HouseholdStore, pass: HouseholdPass? = nil, send: ([UUID]) async throws -> Set<UUID>
    ) async throws {
        let ready = try store.readyEventDeletions(for: pass?.owner), size = 100
        for start in stride(from: 0, to: ready.count, by: size) {
            let ids = Array(ready[start..<min(start + size, ready.count)])
            do {
                let confirmed = try await send(ids)
                if let pass {
                    try pass.commit { try store.clearPendingEventDeletions(confirmed.intersection(ids)) }
                } else {
                    try store.clearPendingEventDeletions(confirmed.intersection(ids))
                }
            } catch { continue }
        }
    }

    private func processPendingDeletions(_ pass: HouseholdPass) async throws {
        try await Self.drainEventDeletions(from: store, pass: pass) { ids in
            try await pass.call { try await transport.confirmedEventDeletions(ids: ids) }
        }
        for id in try store.pendingBlobDeletions(for: pass.owner) {
            try await pass.allowed()
            do {
                let removed = (try? pass.commit { try blobStore.purgeLocalFile(captureId: id) }) != nil
                if try await pass.call({ try await transport.queueBlobDeletion(captureId: id) }) == .confirmed, removed {
                    try pass.commit { try store.clearBlob(captureId: id) }
                }
            } catch { continue }
        }
        for id in try store.pendingDocumentBlobDeletions(for: pass.owner) {
            try await pass.allowed()
            do {
                let removed = (try? pass.commit { try documentBlobStore.purgeLocalFile(documentId: id) }) != nil
                if try await pass.call({ try await transport.queueDocumentBlobDeletion(documentId: id) }) == .confirmed, removed {
                    try pass.commit { try store.clearDocumentBlob(documentId: id) }
                }
            } catch { continue }
        }
    }
}
