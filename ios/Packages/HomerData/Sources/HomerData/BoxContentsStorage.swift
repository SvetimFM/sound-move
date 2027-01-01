import Foundation
import GRDB
import HomerContracts
import HomerDomain

extension HouseholdStore {
    /// This action removes only one link and optionally checks a
    /// description. Neither inventory nor other cartons are rewritten.
    public func removeBoxLink(_ edit: BoxLinkRemoval, context: CommandContext) throws {
        try withBoxWrite(moveID: edit.moveID, householdID: edit.householdID) { board, db in
            let events = try edit.events(on: board, context: context)
            try Self.applyContents(events, db: db)
            guard let current = try BoxRow.fetchOne(db, key: edit.carton.id.uuidString)?.toProjection(),
                current.householdId == edit.householdID, current.itemIds == edit.remainingIDs,
                current.contentsSummary == edit.revisedNote
            else { throw BoxReviewError.stale }
        }
    }

    static func applyContents(_ events: [EventEnvelope], db: Database) throws {
        for event in events {
            let checked = try ItemCleanup.reviewedBoxEvent(event, db: db)
            try Self.appendCommand(checked, db: db)
            guard try EventRow.fetchOne(db, key: event.id.uuidString)?.streamId == event.streamId.uuidString
            else { throw BoxReviewError.stale }
        }
    }

    static func saveChecks(_ edit: BoxContentsEdit, context: CommandContext, db: Database) throws {
        let entries = try edit.checkEvents(context: context)
        for entry in entries {
            guard entry.householdId == edit.householdID, entry.streamType == .move, entry.streamId == edit.moveID,
                case .taskRunRecorded(let record) = entry.event, record.moveId == edit.moveID,
                record.task == "box_contents_step", record.documentId == nil,
                try !Self.streamHasTombstone(streamId: entry.streamId, db: db),
                try EventRow.fetchOne(db, key: entry.id.uuidString) == nil
            else { throw BoxReviewError.stale }
            try Self.appendOne(entry, db: db)
            guard try EventRow.fetchOne(db, key: entry.id.uuidString)?.streamId == edit.moveID.uuidString else {
                throw BoxReviewError.stale
            }
        }
    }

    static func verifyContents(_ edit: BoxContentsEdit, photoID: UUID?, db: Database) throws {
        guard let box = try BoxRow.fetchOne(db, key: edit.boxID.uuidString)?.toProjection() else {
            throw BoxReviewError.stale
        }
        try edit.verify(box, photoID: photoID)
    }
}
