import Foundation
import GRDB

/// The `document_processing_attempts` table: one row per document, tracking how many times the
/// raw import (blob write + `document.received`) and the classify/extract processing step have
/// each been tried, and whether the document has been given up on (fix round 1 items 5/8,
/// "idempotent import" and "caps and quarantine"). Local only, never synced - like `ProposalRow`.
struct DocumentProcessingAttemptRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "document_processing_attempts"

    var documentId: String
    var householdId: String
    var importAttempts: Int
    var processingAttempts: Int
    var quarantined: Bool
    var lastError: String?
    var updatedAt: Date
    /// Local review metadata. Neither this value nor a document id can
    /// select a shared copy for deletion. Older rows may have no digest.
    var sha256: String?

    /// Local import metadata only. A missing move on an older failed
    /// import stays unknown. A new attempt gets a fresh review identity.
    var importMoveId: String?
    var importRevision: String?
    var importByteCount: Int?

    enum Columns {
        static let documentId = Column("documentId")
        static let householdId = Column("householdId")
    }
}
