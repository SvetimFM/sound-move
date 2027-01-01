import Foundation
import GRDB
import HomerContracts
import HomerDomain

extension HouseholdStore {
    /// Only direct user commands may start or extend a device's sequence.
    /// In the same write transaction, bind this entry to the last one we
    /// actually retained, then apply the normal append and tombstone rules.
    static func appendCommand(_ original: EventEnvelope, db: Database) throws {
        let row = try CustodyStorage.prepare(original, db: db)
        try appendOne(row, db: db)
    }
}

enum CustodyStorage {
    /// Additional columns on the event itself, kept outside EventRow's
    /// Codable model so old migrations can still insert pre-link records.
    /// These fields only accelerate the next local write. The review always
    /// derives membership from native events and surviving box ownership.
    static func index(_ row: EventEnvelope, db: Database) throws {
        guard let link = row.custodyLink, (1...CustodyEvidence.maxPosition).contains(link.position),
            let subject = row.custodySubject
        else { return }
        if case .move(let id) = subject, id != link.moveId { return }
        try db.execute(
            sql: """
                UPDATE events SET custodyMoveId = ?, custodyPosition = ?
                WHERE id = ? AND householdId = ?
                """, arguments: [link.moveId.uuidString, link.position, row.id.uuidString, row.householdId.uuidString])
    }

    private static func onlyOrigin(_ id: String, household: String, db: Database) throws -> MoveRow? {
        let matches = try MoveRow.fetchAll(
            db,
            sql: """
                SELECT * FROM moves WHERE householdId = ? AND originHomeId = ? LIMIT 2
                """, arguments: [household, id])
        return matches.count == 1 ? matches.first : nil
    }

    private static func owner(_ box: UUID, household: String, db: Database) throws -> MoveRow? {
        guard let row = try BoxRow.fetchOne(db, key: box.uuidString), row.householdId == household else { return nil }
        return try onlyOrigin(row.homeId, household: household, db: db)
    }

    static func prepare(_ event: EventEnvelope, db: Database) throws -> EventEnvelope {
        guard let subject = event.custodySubject, event.custodyLink == nil, event.recordedAt == nil else {
            return event
        }
        let household = event.householdId.uuidString
        var boxes = Set<UUID>()
        let move: UUID
        switch subject {
        case .move(let id):
            guard let row = try MoveRow.fetchOne(db, key: id.uuidString), row.householdId == household else {
                return event
            }
            move = id
        case .box(let id):
            guard let row = try owner(id, household: household, db: db), let idOfMove = UUID(uuidString: row.id) else {
                return event
            }
            boxes.insert(id)
            move = idOfMove
        }
        let latest = try EventRow.fetchOne(
            db,
            sql: """
                SELECT * FROM events
                WHERE householdId = ? AND custodyMoveId = ? AND deviceId = ?
                ORDER BY custodyPosition DESC, id DESC LIMIT 1
                """, arguments: [household, move.uuidString, event.deviceId.uuidString])
        var previous: EventEnvelope?
        if let latest {
            // A broken native link or an unknown earlier format cannot
            // keep a household from recording a new observation.
            guard let retained = try? latest.decodeEnvelope(), retained.id.uuidString == latest.id,
                retained.custodyLink != nil
            else { return event }
            previous = retained
            if case .box(let id) = retained.custodySubject, !boxes.contains(id),
                try owner(id, household: household, db: db)?.id == move.uuidString
            {
                boxes.insert(id)
            }
        }
        let scope = CustodyScope(household: event.householdId, move: move, boxes: boxes)
        return try CustodyEvidence.preparing(event, in: scope, after: previous)
    }

    static func review(_ move: UUID, household: UUID, db: Database) throws -> CustodyTrail {
        guard let row = try MoveRow.fetchOne(db, key: move.uuidString), row.householdId == household.uuidString,
            try HouseholdRow.fetchOne(db)?.toProjection()?.id == household,
            try WipedHouseholdRow.fetchOne(db, key: row.householdId) == nil
        else { throw MoveInputError.reference }
        var boxes = Set<UUID>()
        if try onlyOrigin(row.originHomeId, household: row.householdId, db: db)?.id == row.id {
            let ids = try String.fetchAll(
                db, sql: "SELECT id FROM boxes WHERE householdId = ? AND homeId = ?",
                arguments: [row.householdId, row.originHomeId])
            boxes = Set(ids.compactMap(UUID.init(uuidString:)))
        }
        let scope = CustodyScope(household: household, move: move, boxes: boxes)
        let cursor = try Row.fetchCursor(
            db,
            sql: """
                SELECT * FROM events WHERE householdId = ? AND
                (streamType = ? OR type IN ('box.custody_recorded','capture.added','document.received')
                    OR custodyMoveId = ?)
                """, arguments: [row.householdId, StreamType.moveEntry.rawValue, row.id])
        var records = [EventEnvelope]()
        while let source = try cursor.next() {
            let item = try EventRow(row: source)
            let indexedMove: String? = source["custodyMoveId"]
            let entry = try item.decodeEnvelope()
            guard entry.id.uuidString == item.id, entry.householdId == household,
                entry.streamId.uuidString == item.streamId, entry.deviceId.uuidString == item.deviceId,
                entry.streamType.rawValue == item.streamType
            else { throw MoveInputError.reference }
            if scope.includes(entry) {
                records.append(entry)
            } else if indexedMove == row.id {
                // The index and the current owner disagree. Never display
                // another move's record or silently claim a complete check.
                throw MoveInputError.reference
            }
        }
        return try CustodyTrail(records, in: scope)
    }
}
