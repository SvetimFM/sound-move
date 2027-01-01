import Foundation
import HomerContracts
import HomerDomain

/// Fix round 1 item H1 (security review, PR #24): the *one* place that decides which local blob
/// file a tombstone event purges - shared by `HouseholdSyncer.purgeLocalFiles(forTombstonesIn:)`
/// (every transport's own poll-driven path, via `downloadNewEnvelopes`) and
/// `CloudKitSyncTransport`'s `.fetchedRecordZoneChanges` handler (which, on real CloudKit, never
/// goes through `HouseholdSyncer` for its own fetch - it appends events straight to `store`
/// itself, per `CloudKitSyncTransport`'s own doc comment). Before this fix, the real-CloudKit
/// path purged a *capture's* blob on seeing its tombstone but never a *document's* - this was the
/// only place that forgot, and the fake transport's test couldn't see it because
/// `InMemorySyncTransport.downloadNewEnvelopes` always routes through `HouseholdSyncer` instead.
/// One shared helper, called from both places, is what keeps them from drifting apart again.
enum BlobTombstonePurge {
    /// An incoming root can create multiple member tombstones locally, even
    /// though none of them was included in the current download batch.
    static func clearPending(in store: HouseholdStore, blobStore: CaptureBlobStore,
                             documentBlobStore: DocumentBlobStore) throws -> Bool {
        // A quarantined predecessor may be the only file left. Purge is
        // idempotent and also removes that copy when the active path is empty.
        var complete = true
        for id in try store.pendingBlobDeletions() {
            do { try blobStore.purgeLocalFile(captureId: id) } catch { complete = false }
        }
        for id in try store.pendingDocumentBlobDeletions() {
            do { try documentBlobStore.purgeLocalFile(documentId: id) } catch { complete = false }
        }
        return complete
    }

    /// Purges whichever local blob file `envelope`'s event tombstones, if either. Idempotent -
    /// both `CaptureBlobStore.purgeLocalFile`/`DocumentBlobStore.purgeLocalFile` tolerate an
    /// already-gone file - so this is safe to call for every envelope a batch delivers, not just
    /// ones a device is seeing for the first time.
    static func purge(for envelope: EventEnvelope, in store: HouseholdStore, blobStore: CaptureBlobStore, documentBlobStore: DocumentBlobStore) throws {
        guard try store.appliedDeletion(envelope) else { return }
        if let captureId = envelope.event.tombstonedCaptureId {
            try blobStore.purgeLocalFile(captureId: captureId)
        }
        if let documentId = envelope.event.tombstonedDocumentId {
            try documentBlobStore.purgeLocalFile(documentId: documentId)
        }
    }
}
