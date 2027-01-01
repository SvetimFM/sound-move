import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// Physical privacy work lives in the transaction that inserts an event,
/// including on another device. Never depend on a download's record order.
enum ItemCleanup {
    private typealias E = EventRow.Columns

    static func validTarget(_ envelope: EventEnvelope, db: Database) throws -> Bool {
        switch envelope.event {
        case .subjectDeleted(let value):
            guard SubjectDeletedSubjectType.allKnown.contains(value.subjectType),
                  value.subjectId == envelope.streamId, value.subjectType.rawValue == envelope.streamType.rawValue
            else { return false }
        case .captureDeleted(let value):
            guard envelope.streamType == .capture, value.captureId == envelope.streamId else { return false }
        default: return true
        }
        // A wrong household or stream type must never grant deletion access.
        return try EventRow.filter(E.streamId == envelope.streamId.uuidString)
            .filter(E.householdId != envelope.householdId.uuidString || E.streamType != envelope.streamType.rawValue)
            .fetchCount(db) == 0
    }

    static func removedIDs(_ household: UUID, db: Database) throws -> Set<UUID> {
        let keys = try String.fetchAll(db, EventRow.select(E.streamId)
            .filter(E.householdId == household.uuidString && E.streamType == StreamType.item.rawValue)
            .filter(E.type == "subject.deleted")
            .filter(sql: "streamId NOT IN (SELECT streamId FROM erasedMembers)"))
        return Set(keys.compactMap(UUID.init(uuidString:)))
    }

    static func queue(_ envelope: EventEnvelope, db: Database) throws {
        try PendingEventDeletionRow(eventId: envelope.id.uuidString, subjectId: envelope.streamId.uuidString,
                                    createdAt: Date(), householdId: envelope.householdId.uuidString).save(db)
    }

    private static func purge(_ envelope: EventEnvelope, db: Database) throws {
        try queue(envelope, db: db)
        try EventRow.deleteOne(db, key: envelope.id.uuidString)
    }

    static func staleAnalysis(_ result: EventEnvelope, removed: Set<UUID>) -> Bool {
        guard !removed.isEmpty, case .quoteAnalyzed = result.event else { return false }
        // Legacy analyses may have copied labels, flags and volume estimates.
        // Without a contributor list, clear this derived cache conservatively.
        guard let basis = InventoryReferences.quote.ids(in: result) else { return true }
        return !removed.isDisjoint(with: basis)
    }

    /// Children arriving later than the tombstone need their own remote
    /// delete, even if the parent was gone before this device first synced.
    static func parentDeletion(_ entry: EventEnvelope, db: Database) throws -> EventEnvelope? {
        for parent in entry.privacyParents {
            if let event = try EventRow.filter(E.streamId == parent.id.uuidString && E.type == "subject.deleted")
                .filter(E.householdId == entry.householdId.uuidString && E.streamType == parent.type.rawValue)
                .order(E.id).fetchOne(db)?.decodeEnvelope() { return event }
        }
        return nil
    }

    /// One transaction-local index for a deletion and all of its descendants.
    /// A household can have thousands of checks. Re-decoding the remaining
    /// checks for every tombstone would make a single erase quadratic.
    /// Each child still goes through the ordinary append, validation and
    /// remote removal queue. Edges are consumed once, including shared parents.
    struct Cascade {
        private struct Parent: Hashable {
            let kind: StreamType
            let id: UUID
        }
        private var household: UUID?
        private var children = [Parent: [UUID]]()
        private var records = [UUID: EventEnvelope]()
        private var pending = [EventEnvelope]()

        private mutating func index(_ deletion: EventEnvelope, db: Database) throws {
            let kinds = [
                "move.condition_recorded", "move.separate_recorded", "move.tags_recorded", "move.home_item_recorded",
                "move.home_service_recorded", "move.task_changed", "move.release_contact_recorded",
                "move.issue_updated", "move.loss_value_recorded", "mover.lead_recorded", "mover.lead_update",
                "mover.lead_checked", "mover.lead_linked", "move.cost_plan_recorded", "move.shift_recorded",
            ]
            household = deletion.householdId
            let cursor = try EventRow.filter(E.householdId == deletion.householdId.uuidString)
                .filter(E.streamType == StreamType.moveEntry.rawValue && kinds.contains(E.type))
                .order(E.id).fetchCursor(db)
            while let row = try cursor.next() {
                let event = try row.decodeEnvelope()
                guard event.householdId == deletion.householdId, event.id.uuidString == row.id,
                      event.streamId.uuidString == row.streamId, event.streamType == .moveEntry
                else { throw MoveErasureError.incomplete }
                let links = event.privacyParents
                if links.isEmpty { continue }
                records[event.id] = event
                for link in links {
                    children[Parent(kind: link.type, id: link.id), default: []].append(event.id)
                }
            }
        }

        mutating func follow(_ deletion: EventEnvelope, db: Database) throws {
            if household == nil { try index(deletion, db: db) }
            guard household == deletion.householdId else { throw MoveErasureError.incomplete }
            let subject = Parent(kind: deletion.streamType, id: deletion.streamId)
            guard let ids = children.removeValue(forKey: subject) else { return }
            for id in ids.reversed() {
                guard let child = records.removeValue(forKey: id) else { continue }
                pending.append(try child.removingChild(of: deletion))
            }
        }

        mutating func next() -> EventEnvelope? { pending.popLast() }
    }

    /// Never purge private content or queue a remote deletion on the
    /// strength of an ignored insert. A failed check rolls the write back.
    static func requireTombstone(_ envelope: EventEnvelope, db: Database) throws {
        guard let stored = try EventRow.fetchOne(db, key: envelope.id.uuidString),
              stored.householdId == envelope.householdId.uuidString,
              stored.streamId == envelope.streamId.uuidString, stored.streamType == envelope.streamType.rawValue,
              stored.type == "subject.deleted", try stored.decodeEnvelope().event == envelope.event
        else { throw MoveErasureError.incomplete }
    }

    static func removeItem(_ deletion: EventEnvelope, db: Database) throws {
        let household = deletion.householdId.uuidString, itemID = deletion.streamId
        var batches = InventoryReferences.suggestions.ids(in: deletion) ?? []
        let rows = try EventRow.filter(E.householdId == household && E.streamId == itemID.uuidString)
            .filter(E.type != "subject.deleted").fetchAll(db)
        for row in rows {
            let event = try row.decodeEnvelope()
            if let proposal = event.proposalId { batches.insert(proposal) }
            try purge(event, db: db)
        }
        for row in try InventoryProposalRow.filter(InventoryProposalRow.Columns.householdId == household).fetchAll(db) {
            let proposal = row.toProposal()
            let named = UUID(uuidString: row.id).map(batches.contains) == true
            if named || proposal?.candidates.contains(where: { $0.committedItemId == itemID }) == true {
                // This batch may also contain a merged-away candidate, the
                // original uncorrected label or a room note about the item.
                try row.delete(db)
            }
        }
        let analyses = try EventRow.filter(E.householdId == household && E.type == "quote.analyzed").fetchAll(db)
        var documents = Set<UUID>()
        for row in analyses {
            let event = try row.decodeEnvelope()
            guard event.streamType == .document, staleAnalysis(event, removed: [itemID]) else { continue }
            try purge(event, db: db)
            documents.insert(event.streamId)
        }
        for id in documents { try HouseholdStore.rebuildStream(streamType: .document, streamId: id, db: db) }
        let removed = try removedIDs(deletion.householdId, db: db)
        let boxIDs = try String.fetchAll(db, EventRow.select(E.streamId).distinct()
            .filter(E.householdId == household && E.streamType == StreamType.box.rawValue)
            .filter(["box.added", "box.contents_recorded"].contains(E.type)))
        for id in boxIDs.compactMap(UUID.init(uuidString:)) {
            _ = try cleanBox(id, removed: removed, db: db)
        }
    }

    /// In-flight copies of a locally discarded suggestion batch cannot save
    /// over a deletion. A fresh user-initiated scan gets a new review ID.
    static func canSave(_ proposal: InventoryProposal, db: Database) throws -> Bool {
        guard try WipedHouseholdRow.fetchOne(db, key: proposal.householdId.uuidString) == nil,
              try !MoveCleanup.isErasedHome(proposal.homeId, household: proposal.householdId, db: db)
        else { return false }
        let rows = try EventRow.filter(E.householdId == proposal.householdId.uuidString)
            .filter(E.streamType == StreamType.item.rawValue && E.type == "subject.deleted")
            .filter(sql: "streamId NOT IN (SELECT streamId FROM erasedMembers)").fetchAll(db)
        let committed = Set(proposal.candidates.compactMap(\.committedItemId))
        for row in rows {
            let event = try row.decodeEnvelope()
            if committed.contains(event.streamId) || InventoryReferences.suggestions.ids(in: event)?.contains(proposal.id) == true {
                return false
            }
        }
        return true
    }

    static func boxHistory(_ boxID: UUID, db: Database) throws -> [EventEnvelope] {
        try EventRow.filter(E.streamType == StreamType.box.rawValue && E.streamId == boxID.uuidString)
            .filter(["box.added", "box.contents_recorded", "box.corrected"].contains(E.type))
            .fetchAll(db).map { try $0.decodeEnvelope() }
    }

    static func membership(_ entries: [EventEnvelope]) -> Set<UUID> {
        var ids = Set<UUID>()
        for entry in entries {
            switch entry.event {
            case .boxAdded(let value): ids.formUnion(value.itemIds)
            case .boxContentsRecorded(let value): ids.formUnion(value.itemIds)
            default: break
            }
        }
        return ids
    }

    /// Old AND former members matter. A correction contains both versions
    /// of a summary. Never try to infer which words a person would keep.
    static func cleanBox(_ id: UUID, removed: Set<UUID>, db: Database) throws -> Bool {
        guard !removed.isEmpty else { return false }
        let history = try boxHistory(id, db: db)
        let affected = membership(history).intersection(removed)
        guard !affected.isEmpty else { return false }
        for entry in history {
            switch entry.event {
            case .boxAdded(let value) where value.contentsSummary != nil:
                let safe = try entry.boxWithoutSummary()
                try purge(entry, db: db)
                if try EventRow.fetchOne(db, key: safe.id.uuidString) == nil {
                    try EventRow(envelope: safe).insert(db)
                }
            case .boxCorrected(let correction) where correction.field == .contentsSummary:
                let reviewed = InventoryReferences.reviewedAfter.ids(in: entry) ?? []
                if !affected.isSubset(of: reviewed) { try purge(entry, db: db) }
            default: break
            }
        }
        try HouseholdStore.rebuildStream(streamType: .box, streamId: id, db: db)
        return true
    }

    /// Apply the current removal IDs only to a new local correction, never
    /// to a late sync event. This is causal, independent of the wall clock.
    static func reviewedBoxEvent(_ event: EventEnvelope, db: Database) throws -> EventEnvelope {
        guard event.streamType == .box,
              let current = try BoxRow.fetchOne(db, key: event.streamId.uuidString)?.toProjection(),
              current.householdId == event.householdId else { throw MoveInputError.reference }
        switch event.event {
        case .boxCorrected(let correction) where correction.field == .contentsSummary:
            guard correction.previousValue == BoxCommands.summaryForHistory(current.contentsSummary)
            else { throw MoveInputError.reference }
            let erased = try removedIDs(event.householdId, db: db)
            if erased.isEmpty { return event }
            let affected = try membership(boxHistory(current.id, db: db)).intersection(erased)
            return try event.reviewingBoxLabel(after: affected)
        case .boxContentsRecorded(let value):
            for id in value.itemIds {
                guard let item = try ItemRow.fetchOne(db, key: id.uuidString),
                      item.householdId == current.householdId.uuidString, item.homeId == current.homeId.uuidString
                else { throw MoveInputError.reference }
            }
        default: break
        }
        return event
    }
}
