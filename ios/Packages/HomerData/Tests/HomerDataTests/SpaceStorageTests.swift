import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SpaceStorageTests {
    private func ticket(_ h: SeattleTestMove) throws -> SpaceTicket {
        try h.store.spaceTicket(moveID: h.moveID, householdID: h.householdID)
    }
    private func proposed(_ ticket: SpaceTicket, count: Int = 3) -> SpaceReview {
        var draft = ticket.review
        draft.trySize(.studio)
        for (i, row) in draft.rows.prefix(count).enumerated() {
            draft.include(row.id, inTrial: true)
            draft.choose(SpaceReview.destinations[i % SpaceReview.destinations.count], for: row.id)
        }
        return draft
    }

    @Test func rejectAPartialCommitThenReopenAndRestoreEveryGroup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("fit.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Coffee table\n6 x Chair\nVanity")
        let original = try h.store.pendingEnvelopes().map(\.id)
        let view = try ticket(h)
        #expect(!view.shared)
        let draft = proposed(view)
        #expect(draft.canSave && draft.selected.count == 3)
        #expect(draft.comparison.current.quantity == 8 && draft.comparison.remaining.quantity == 0)
        #expect(try h.store.pendingEnvelopes().map(\.id) == original)
        let second = try DatabaseQueue(path: path)
        try second.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER full BEFORE INSERT ON events WHEN NEW.type='item.disposition_set'
                    AND (SELECT COUNT(*) FROM events WHERE type='item.disposition_set') >= 1
                    BEGIN SELECT RAISE(ABORT, 'test second change'); END;
                    """)
        }
        #expect(throws: DatabaseError.self) { try h.store.saveSpaceReview(draft, from: view, context: h.command()) }
        #expect(try h.store.pendingEnvelopes().map(\.id) == original)
        #expect(try h.board.items.allSatisfy { $0.disposition == .undecided })
        try second.write { db in try db.execute(sql: "DROP TRIGGER full") }
        try h.store.saveSpaceReview(draft, from: view, context: h.command())
        let records = try h.store.pendingEnvelopes().filter { !original.contains($0.id) }
        #expect(records.count == 3 && Set(records.map(\.streamId)) == draft.selected)
        for record in records {
            guard case .itemDispositionSet(let choice) = record.event else {
                Issue.record("Unexpected record")
                continue
            }
            #expect(record.streamId == choice.itemId && choice.disposition == draft.answers[choice.itemId])
        }
        let reopened = try HouseholdStore(path: path)
        let current = try #require(try reopened.moveBoard(id: h.moveID))
        #expect(current.destination?.size == nil && current.moving.isEmpty && current.items.count == 3)
        #expect(draft.saved(on: current))
        #expect(throws: SpaceReviewError.changed) {
            try reopened.saveSpaceReview(draft, from: view, context: h.command())
        }
        let another = try reopened.spaceTicket(moveID: h.moveID, householdID: h.householdID)
        var restore = another.review
        #expect(restore.comparison.setAside == draft.comparison.current)
        for row in restore.rows { restore.include(row.id, inTrial: true) }
        #expect(restore.comparison.returning.quantity == 8)
        try reopened.saveSpaceReview(restore, from: another, context: h.command())
        let latest = try #require(try reopened.moveBoard(id: h.moveID))
        #expect(latest.moving.count == 3 && latest.items.allSatisfy { $0.disposition == .move })
        #expect(SpaceReview(latest).comparison.current == draft.comparison.current)
        #expect(latest.destination?.size == nil)
    }

    @Test func identicalVisibleDispositionCannotStandInForTheOriginalAnswer() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Sofa\nTable")
        let initial = try ticket(h)
        let draft = proposed(initial, count: 1)
        let target = try #require(draft.selected.first)
        for choice in [ItemDisposition.move, .undecided] {
            let event = try ItemCommands.setDisposition(
                householdId: h.householdID, itemId: target, disposition: choice, context: h.command())
            try h.store.append([event])
        }
        #expect(try draft.current(h.board))
        let before = try h.store.pendingEnvelopes().map(\.id)
        #expect(throws: SpaceReviewError.changed) {
            try h.store.saveSpaceReview(draft, from: initial, context: h.command())
        }
        #expect(try h.store.pendingEnvelopes().map(\.id) == before)
        let fresh = try ticket(h)
        let edit = proposed(fresh, count: 1)
        try h.store.saveSpaceReview(edit, from: fresh, context: h.command())
        #expect(try edit.saved(on: h.board))
    }

    @Test func destinationAndOwnershipChangesInvalidateExistingTrials() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let other = try SeattleTestMove(HouseholdStore())
        try h.add("Table\nArmchair")
        try other.add("Table\nArmchair")
        let initial = try ticket(h)
        let draft = proposed(initial, count: 1)
        let size = try h.store.homeSizeTicket(moveID: h.moveID, householdID: h.householdID, role: .destination)
        var first = size.opening
        first.band = .twoBedroom
        first.garage = true
        first.basement = true
        #expect(throws: SpaceReviewError.changed) {
            try h.store.spaceTicket(moveID: h.moveID, householdID: other.householdID)
        }
        #expect(throws: SpaceReviewError.changed) {
            try other.store.saveSpaceReview(draft, from: initial, context: other.command())
        }
        #expect(throws: SpaceReviewError.changed) {
            try h.store.saveSpaceReview(draft, from: ticket(other), context: h.command())
        }
        #expect(throws: HomeSizeIssue.changed) {
            try other.store.recordHomeSize(first, from: size, context: other.command())
        }
        try h.store.recordHomeSize(first, from: size, context: h.command())
        let after = try h.board
        #expect(after.destination?.size?.bedrooms == 2 && after.destination?.size?.hasGarage == true)
        #expect(after.origin?.size == nil && SpaceReview(after).capacity?.lowCuFt == 400)
        #expect(throws: SpaceReviewError.changed) {
            try h.store.saveSpaceReview(draft, from: initial, context: h.command())
        }
        first.band = .studio
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(first, from: size, context: h.command())
        }
        let correction = try h.store.homeSizeTicket(moveID: h.moveID, householdID: h.householdID, role: .destination)
        var second = correction.opening
        second.band = .oneBedroom
        second.garage = false
        second.basement = false
        second.storage = true
        try h.store.recordHomeSize(second, from: correction, context: h.command())
        let latest = try h.board
        #expect(latest.destination?.size?.bedrooms == 1 && latest.destination?.size?.hasStorageUnit == true)
        #expect(latest.items == after.items && latest.origin == after.origin)
    }

    @Test func aNewMoveAtTheSameOriginMustNotLoseItems() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Table\nShelf")
        let initial = try ticket(h)
        let draft = proposed(initial, count: 2)
        let planned = try h.board.move
        let extra = try Commands.createMove(
            householdId: h.householdID, originHomeId: planned.originHomeId,
            destinationHomeId: planned.destinationHomeId, dateWindow: nil, captureIntent: nil, context: h.command())
        try h.store.append(extra)
        let both = try ticket(h)
        #expect(both.shared)
        #expect(throws: SpaceReviewError.shared) {
            try h.store.saveSpaceReview(draft, from: initial, context: h.command())
        }
        #expect(throws: SpaceReviewError.shared) {
            try h.store.saveSpaceReview(draft, from: both, context: h.command())
        }
        #expect(try h.board.moving.count == 2)
        #expect(try h.store.moveBoard(id: extra[0].streamId)?.moving.count == 2)
    }
}
