import Foundation
import GRDB
import HomerContracts
import HomerDomain

extension HouseholdStore {
    /// No number promised before opening the writer. Allocate it once.
    public func createBox(
        moveID: UUID, room: RoomProjection, contents: String?, fragile: Bool,
        context: CommandContext
    ) throws -> BoxProjection {
        try withBoxWrite(moveID: moveID, householdID: room.householdId) { board, db in
            guard board.rooms.contains(room) else { throw BoxLabelError.stale }
            guard let number = BoxManifest.nextNumber(board.boxes) else { throw BoxLabelError.full }
            let pair = try BoxCommands.addBox(
                householdId: room.householdId, homeId: room.homeId,
                roomId: room.id, number: number, contentsSummary: contents, fragile: fragile, captureIds: [],
                itemIds: [], context: context)
            try Self.insertCarton(pair.envelope, db: db)
            guard let saved = try BoxRow.fetchOne(db, key: pair.boxId.uuidString)?.toProjection()
            else { throw BoxLabelError.stale }
            return saved
        }
    }

    public func saveBoxPlan(
        _ plan: BoxPlanner, labels: BoxLabelPlan, approval: ReviewedPackingPlan? = nil,
        reviewed: Bool, context: CommandContext
    ) throws {
        try withBoxWrite(moveID: labels.moveID, householdID: labels.householdID) { board, db in
            try Task.checkCancellation()
            try approval?.requireCurrent(on: board, db: db)
            guard reviewed || approval == nil else { throw BoxLabelError.confirm }
            let events = try labels.events(
                on: board, plan: plan, request: approval?.request, reviewed: reviewed, context: context)
            for event in events { try Self.insertCarton(event, db: db) }
            try Task.checkCancellation()
        }
    }

    private static func insertCarton(_ event: EventEnvelope, db: Database) throws {
        guard case .boxAdded(let box) = event.event,
            try BoxRow.fetchOne(db, key: box.boxId.uuidString) == nil
        else { throw BoxLabelError.stale }
        try appendCommand(event, db: db)
        guard let saved = try BoxRow.fetchOne(db, key: box.boxId.uuidString)?.toProjection(),
            saved.homeId == box.homeId, saved.householdId == event.householdId,
            saved.number == box.number, saved.roomId == box.roomId,
            saved.itemIds == box.itemIds, saved.contentsSummary == box.contentsSummary
        else { throw BoxLabelError.stale }
    }

    /// A correction keeps the old QR identity. Confirm what is on disk
    /// before offering to reprint, including after a late tombstone or
    /// an update from a clock ahead of the local one.
    public func relabelBox(_ selection: BoxRelabel, matched: Bool, context: CommandContext) throws -> BoxProjection {
        try withBoxWrite(moveID: selection.moveID, householdID: selection.householdID) { board, db in
            let change = try selection.correction(on: board, matched: matched, context: context)
            try Self.appendCommand(change, db: db)
            guard let after = try BoxRow.fetchOne(db, key: selection.id.uuidString)?.toProjection(),
                after.householdId == selection.householdID, after.number == selection.replacement
            else { throw BoxLabelError.stale }
            return after
        }
    }
}

extension HouseholdStore {
    /// Match against one read snapshot, append in the person's order and
    /// check every projection before committing any outbox or custody row.
    public func saveBoxHandoffs(_ review: BoxHandoffs, context: CommandContext) throws {
        try withBoxWrite(moveID: review.moveID, householdID: review.householdID) { board, db in
            let changes = try review.events(on: board, context: context)
            for event in changes {
                try Self.appendCommand(event, db: db)
                guard let carton = try BoxRow.fetchOne(db, key: event.streamId.uuidString)?.toProjection(),
                    carton.householdId == review.householdID, carton.homeId == board.move.originHomeId,
                    let check = carton.custodyByPoint[review.point], check.who == review.who,
                    abs(check.occurredAt.timeIntervalSince(context.occurredAt)) < 0.002
                else { throw BoxHandoffError.stale }
            }
        }
    }
}
