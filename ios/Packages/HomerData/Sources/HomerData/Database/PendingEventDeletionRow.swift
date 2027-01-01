import Foundation
import GRDB

/// The `pendingEventDeletions` table: event ids whose remote CloudKit record still needs a
/// delete request (docs/briefs/phase-1c-capture-and-encrypted-blobs.md deletion: physical,
/// everywhere). Populated when a `capture.deleted` event (or, since fix round 1's M2, a
/// document's own content events on its `subject.deleted` tombstone) is first processed (on
/// whichever device - the one that deleted it, or one that just learned about it) and removed
/// once `SyncTransport.deleteEvents` confirms the request without throwing.
///
/// `subjectId` (fix round 1, M2, security review: renamed from `captureId`, v12 migration) is
/// just for debugging/audit - `HouseholdSyncer.processPendingDeletions` only ever reads
/// `eventId` itself - so the column name was never specific to captures in practice; renaming it
/// is what lets one table serve both a capture's single `capture.added` purge and a document's
/// several content-event purges without a misleading column name.
struct PendingEventDeletionRow: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "pendingEventDeletions"

    var eventId: String
    var subjectId: String
    var createdAt: Date
    /// A move or member tombstone must survive a fresh download even if
    /// its content-bearing creation event has already been deleted.
    var afterMarkerId: String? = nil
    /// An older row without a provable owner cannot be sent.
    var householdId: String? = nil

    enum Columns {
        static let eventId = Column("eventId")
        static let subjectId = Column("subjectId")
    }
}
