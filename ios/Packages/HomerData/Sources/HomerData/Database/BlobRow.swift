import Foundation
import GRDB

/// The `blobs` table: tracks the sync state of one capture's encrypted blob (the ciphertext
/// itself lives in a local file, owned by `CaptureBlobStore`, not here - this row is purely
/// bookkeeping for `HouseholdSyncer`). One row per capture that has ever had a blob.
///
/// `state` moves `pendingUpload` -> `uploaded` once `SyncTransport.queueBlobUpload` confirms it,
/// or `pendingUpload`/`uploaded` -> `pendingDeletion` -> (row removed) when the capture is deleted
/// (docs/briefs/phase-1c-capture-and-encrypted-blobs.md). Once a row reaches `pendingDeletion` it
/// never moves back to `uploaded` (Fix round 1 item 6: delete-while-uploading must never resurrect
/// a blob iCloud is about to be told to forget) - `markBlobUploaded` enforces that, not this type.
///
/// `quotaExceeded` and `missingFile` are sticky, independent status flags for the UI
/// (`SyncStatus.quotaExceeded`, "iCloud full - saved on this device"; `missingFile` is Fix round 1
/// item 4's "pendingUpload with no local file" state), each cleared again once a later attempt
/// resolves it; both are independent of `state`, since the next sync pass retries exactly like any
/// other pending upload.
struct BlobRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "blobs"

    var captureId: String
    var householdId: String
    var state: String
    var quotaExceeded: Bool
    var missingFile: Bool
    var byteCount: Int
    var createdAt: Date

    enum Columns {
        static let captureId = Column("captureId")
        static let householdId = Column("householdId")
        static let state = Column("state")
        static let quotaExceeded = Column("quotaExceeded")
        static let missingFile = Column("missingFile")
    }
}

enum BlobSyncState: String {
    case pendingUpload
    case uploaded
    case pendingDeletion
}
