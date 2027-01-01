import Foundation
import GRDB

/// The `documentBlobs` table: tracks the sync state of one document's encrypted PDF blob - the
/// exact counterpart of `BlobRow` for documents (docs/briefs/testflight-document-sync-and-
/// household-setup.md), kept as its own table/type rather than folding documents into `BlobRow`
/// so a document id and a capture id can never be confused by a shared primary key, even though
/// in practice the two id spaces never overlap. The ciphertext itself lives in a local file,
/// owned by `DocumentBlobStore`, not here.
///
/// `state` moves `pendingUpload` -> `uploaded` once `SyncTransport.queueDocumentBlobUpload`
/// confirms it, or `pendingUpload`/`uploaded` -> `pendingDeletion` -> (row removed) when the
/// document is deleted - mirroring `BlobRow`'s own lifecycle exactly, including never moving back
/// out of `pendingDeletion` once there (`markDocumentBlobUploaded` enforces that, not this type).
struct DocumentBlobRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "documentBlobs"

    var documentId: String
    var householdId: String
    var state: String
    var quotaExceeded: Bool
    var missingFile: Bool
    var byteCount: Int
    var createdAt: Date

    enum Columns {
        static let documentId = Column("documentId")
        static let householdId = Column("householdId")
        static let state = Column("state")
        static let quotaExceeded = Column("quotaExceeded")
        static let missingFile = Column("missingFile")
    }
}

enum DocumentBlobSyncState: String {
    case pendingUpload
    case uploaded
    case pendingDeletion
}
