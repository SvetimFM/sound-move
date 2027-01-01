import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// The two indexes are local projections of content-free markers. Erasing
/// a move never deletes a household or clears its entire shared stream.
enum MoveCleanup {
    private typealias E = EventRow.Columns
    private static let homeQuery = """
        SELECT markerId FROM erasedMoves
        WHERE householdId = ? AND (originHomeId = ? OR destinationHomeId = ?) LIMIT 1
        """

    static func isErasedHome(_ home: UUID, household: UUID, db: Database) throws -> Bool {
        try homeMarker(home, household: household, db: db) != nil
    }

    private static func homeMarker(_ home: UUID, household: UUID, db: Database) throws -> String? {
        try String.fetchOne(db, sql: homeQuery, arguments: [household.uuidString, home.uuidString, home.uuidString])
    }

    static func isErasedMove(_ move: UUID, household: UUID, db: Database) throws -> Bool {
        try moveMarker(move, household: household, db: db) != nil
    }

    private static func moveMarker(_ id: UUID, household: UUID, db: Database) throws -> String? {
        try String.fetchOne(
            db, sql: "SELECT markerId FROM erasedMoves WHERE moveId = ? AND householdId = ?",
            arguments: [id.uuidString, household.uuidString])
    }

    private static func memberMarker(_ entry: EventEnvelope, db: Database) throws -> String? {
        try String.fetchOne(
            db,
            sql: """
                SELECT markerId FROM erasedMembers WHERE streamId = ? AND householdId = ? AND streamType = ?
                """, arguments: [entry.streamId.uuidString, entry.householdId.uuidString, entry.streamType.rawValue])
    }

    private static func queue(_ event: String, stream: String, after marker: String, owner: String, db: Database) throws {
        guard event != marker else { throw MoveErasureError.incomplete }
        try PendingEventDeletionRow(eventId: event, subjectId: stream, createdAt: Date(), afterMarkerId: marker, householdId: owner).save(
            db)
    }

    /// Returns true when the event has been handled or must be ignored.
    /// A malformed target grants no right to delete a record or queue a file.
    static func intercept(_ entry: EventEnvelope, db: Database) throws -> Bool {
        if case .moveErased = entry.event {
            guard let scope = entry.moveErasure else { return true }
            do {
                try apply(entry, value: scope, db: db)
            } catch is InvalidRemoval {
                return true
            }
            return true
        }
        if let move = entry.erasingMoveID {
            guard try validMember(entry, of: move, db: db) else { return true }
            try eraseMember(entry, move: move, db: db)
            return true
        }

        let household = entry.householdId
        var requiredMarker: String?
        switch entry.streamType {
        case .move:
            requiredMarker = try moveMarker(entry.streamId, household: household, db: db)
            if requiredMarker == nil, case .moveCreated(let v) = entry.event,
                try isErasedHome(v.originHomeId, household: household, db: db)
                    || isErasedHome(v.destinationHomeId, household: household, db: db)
            {
                // UI-created moves always use fresh homes. A stale or
                // malformed attempt to reuse erased home IDs cannot proceed.
                return true
            }
        case .household:
            if let home = entry.homeRecordID {
                requiredMarker = try homeMarker(home, household: household, db: db)
            }
        case .moveEntry:
            if let move = entry.event.boardMoveId {
                requiredMarker = try moveMarker(move, household: household, db: db)
            }
        case .item, .document, .box, .capture:
            if let marker = try memberMarker(entry, db: db) {
                if case .subjectDeleted = entry.event { return true }
                if case .captureDeleted = entry.event { return true }
                requiredMarker = marker
            } else {
                let owner: String?
                if let home = entry.memberHomeID {
                    owner = try homeMarker(home, household: household, db: db)
                } else if let move = entry.memberMoveID {
                    owner = try moveMarker(move, household: household, db: db)
                } else {
                    return false
                }
                guard let owner else { return false }
                guard let parent = try EventRow.fetchOne(db, key: owner)?.decodeEnvelope(),
                    let scope = parent.moveErasure, parent.householdId == household,
                    entry.memberMoveID == nil || entry.memberMoveID == scope.moveId
                else { return true }
                // A disconnected device created a new subject after review.
                // A correction may already be here. Remove that stream too.
                let marker = try parent.memberTombstone(for: entry)
                guard try validMember(marker, of: scope.moveId, db: db) else { return true }
                try eraseMember(marker, move: scope.moveId, db: db)
                requiredMarker = marker.id.uuidString
            }
        default: return false
        }
        guard let marker = requiredMarker else { return false }
        try queue(entry.id.uuidString, stream: entry.streamId.uuidString, after: marker, owner: household.uuidString, db: db)
        return true
    }

    /// Ignore an invalid scope before any change. A failure after validation
    /// must escape the transaction and roll it back.
    private struct InvalidRemoval: Error {}

    private static func apply(_ marker: EventEnvelope, value: MoveErased, db: Database) throws {
        let household = marker.householdId
        let move = value.moveId
        let owner = household.uuidString
        let first = value.originHomeId
        let last = value.destinationHomeId
        let action = marker.id.uuidString
        if let existing = try moveMarker(move, household: household, db: db) {
            guard let row = try EventRow.fetchOne(db, key: existing),
                try row.decodeEnvelope().moveErasure == value
            else { throw InvalidRemoval() }
            // Concurrent removals retain only their markers. The first
            // successful removal already covers the exact same scope.
            try EventRow(envelope: marker).insert(db)
            return
        }
        guard try !isErasedHome(first, household: household, db: db),
            try !isErasedHome(last, household: household, db: db),
            try EventRow.filter(E.streamId == move.uuidString)
                .filter(E.householdId != owner || E.streamType != StreamType.move.rawValue).fetchCount(db) == 0,
            try String.fetchOne(
                db, sql: "SELECT householdId FROM erasedMoves WHERE moveId = ?",
                arguments: [move.uuidString]) == nil
        else { throw InvalidRemoval() }
        let scope: RemovalScope
        do {
            scope = try RemovalScope(household: household, move: move, first: first, last: last, db: db)
        } catch is MoveErasureError { throw InvalidRemoval() }

        try EventRow(envelope: marker).insert(db)
        try db.execute(
            sql: """
                INSERT INTO erasedMoves(moveId, householdId, originHomeId, destinationHomeId, markerId) VALUES(?,?,?,?,?)
                """, arguments: [move.uuidString, owner, first.uuidString, last.uuidString, action])
        for (event, stream) in scope.direct {
            try queue(event, stream: stream, after: action, owner: owner, db: db)
            try EventRow.deleteOne(db, key: event)
        }
        for ref in scope.members.values {
            guard let source = try EventRow.fetchOne(db, key: ref.source)?.decodeEnvelope() else {
                throw MoveErasureError.incomplete
            }
            let member = try marker.memberTombstone(for: source)
            try eraseMember(member, move: move, db: db)
        }
        for key in scope.documents { try ProposalRow.deleteOne(db, key: key) }
        for key in scope.inventory { try InventoryProposalRow.deleteOne(db, key: key) }
        let keys = [first.uuidString, last.uuidString]
        try RoomRow.filter(RoomRow.Columns.householdId == owner && keys.contains(RoomRow.Columns.homeId)).deleteAll(db)
        try HomeRow.filter(HomeRow.Columns.householdId == owner && keys.contains(HomeRow.Columns.id)).deleteAll(db)
        try MoveRow.filter(MoveRow.Columns.householdId == owner && MoveRow.Columns.id == move.uuidString).deleteAll(db)
        // A failed import has no DocumentRow and hence no document
        // subject to erase. Only the attempted move may remove its record.
        try db.execute(
            sql: "DELETE FROM document_processing_attempts WHERE householdId = ? AND importMoveId = ?",
            arguments: [owner, move.uuidString])
        try db.execute(
            sql: "DELETE FROM phoneReminders WHERE householdId = ? AND moveId = ?",
            arguments: [owner, move.uuidString])
    }

    /// Ordinary subject tombstones can arrive before the move marker. When
    /// creation data is present, require its household, move and home to agree.
    private static func validMember(_ marker: EventEnvelope, of move: UUID, db: Database) throws -> Bool {
        guard marker.erasingMoveID == move, try ItemCleanup.validTarget(marker, db: db) else { return false }
        let key = marker.streamId.uuidString
        let owner = marker.householdId.uuidString
        if let known = try String.fetchOne(
            db, sql: "SELECT moveId FROM erasedMembers WHERE streamId = ?", arguments: [key])
        {
            return known == move.uuidString
        }
        if let linked = try MoveRow.fetchOne(db, key: move.uuidString), linked.householdId != owner { return false }
        let rows = try EventRow.filter(
            E.streamId == key && ["document.received", "capture.added", "item.added", "box.added"].contains(E.type)
        ).fetchAll(db)
        for row in rows {
            let source = try row.decodeEnvelope()
            if let id = source.memberMoveID, id != move { return false }
            if let home = source.memberHomeID {
                let id = home.uuidString
                let mismatch = try Bool.fetchOne(
                    db,
                    sql: """
                        SELECT EXISTS(SELECT 1 FROM moves WHERE householdId = ? AND
                          ((id = ? AND originHomeId <> ? AND destinationHomeId <> ?) OR
                           (id <> ? AND (originHomeId = ? OR destinationHomeId = ?))))
                        """, arguments: [owner, move.uuidString, id, id, move.uuidString, id, id])
                if mismatch == true { return false }
            } else if marker.streamType != .document || source.memberMoveID != move {
                return false
            }
        }
        return true
    }

    private static func eraseMember(_ marker: EventEnvelope, move: UUID, db: Database) throws {
        let key = marker.streamId.uuidString
        let owner = marker.householdId.uuidString
        let action = marker.id.uuidString
        let kind = marker.streamType
        guard marker.erasingMoveID == move else { throw MoveErasureError.incomplete }
        if let existing = try EventRow.fetchOne(db, key: action) {
            let event = try existing.decodeEnvelope()
            guard event.erasingMoveID == move, existing.householdId == owner,
                existing.streamId == key, existing.streamType == kind.rawValue
            else { throw MoveErasureError.incomplete }
        } else {
            try EventRow(envelope: marker).insert(db)
        }
        if try memberMarker(marker, db: db) != nil { return }
        try db.execute(
            sql: """
                INSERT INTO erasedMembers(streamId, householdId, moveId, streamType, markerId) VALUES(?,?,?,?,?)
                """, arguments: [key, owner, move.uuidString, kind.rawValue, action])
        let rows = try EventRow.filter(E.streamId == key && E.householdId == owner && E.streamType == kind.rawValue)
            .filter(!["subject.deleted", "capture.deleted"].contains(E.type)).fetchAll(db)
        for row in rows {
            try queue(row.id, stream: key, after: action, owner: owner, db: db)
            try row.delete(db)
        }
        switch kind {
        case .item:
            try ItemRow.filter(ItemRow.Columns.householdId == owner && Column("id") == key).deleteAll(db)
        case .box:
            try BoxRow.filter(BoxRow.Columns.householdId == owner && Column("id") == key).deleteAll(db)
        case .capture:
            if let row = try BlobRow.fetchOne(db, key: key), row.householdId != owner {
                throw MoveErasureError.incomplete
            }
            try CaptureRow.filter(CaptureRow.Columns.householdId == owner && Column("id") == key).deleteAll(db)
            try HouseholdStore.markBlobPendingDeletion(
                captureId: marker.streamId, householdId: marker.householdId, db: db)
        case .document:
            if let row = try DocumentBlobRow.fetchOne(db, key: key), row.householdId != owner {
                throw MoveErasureError.incomplete
            }
            try DocumentRow.filter(DocumentRow.Columns.householdId == owner && Column("id") == key).deleteAll(db)
            try HouseholdStore.purgeDocumentProposalsAndAttempts(documentId: marker.streamId, db: db)
            try HouseholdStore.markDocumentBlobPendingDeletion(
                documentId: marker.streamId, householdId: marker.householdId, db: db)
        default: throw MoveErasureError.incomplete
        }
    }
}
