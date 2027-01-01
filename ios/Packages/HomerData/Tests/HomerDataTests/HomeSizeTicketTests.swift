import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct HomeSizeTicketTests {
    private func ticket(_ h: SeattleTestMove, _ role: HomeSizeEdit.Role) throws -> HomeSizeTicket {
        try h.store.homeSizeTicket(moveID: h.moveID, householdID: h.householdID, role: role)
    }
    private func sharedMove(_ h: SeattleTestMove, reverse: Bool = true) throws -> UUID {
        let first = try h.board.move
        let event = try Commands.createMove(
            householdId: h.householdID,
            originHomeId: reverse ? first.destinationHomeId : first.originHomeId,
            destinationHomeId: reverse ? first.originHomeId : first.destinationHomeId,
            dateWindow: nil, captureIntent: nil, context: h.command())
        try h.store.append(event)
        return event[0].streamId
    }

    @Test func twoOpenEditorsForDifferentHomesDoNotOverwriteEachOther() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Chair\nTable")
        let previous = try h.board
        let from = try ticket(h, .origin)
        let to = try ticket(h, .destination)
        var old = from.opening
        var new = to.opening
        old.band = .threeBedroom
        old.basement = true
        new.band = .studio
        new.storage = true
        #expect(from.moveCount == 1 && to.moveCount == 1)
        #expect(from.saveLabel.contains("current home") && to.saveLabel.contains("new home"))
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(old, from: to, context: h.command())
        }
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(new, from: from, context: h.command())
        }
        #expect(throws: HomeSizeIssue.missing) {
            try h.store.recordHomeSize(to.opening, from: to, context: h.command())
        }
        let history = try h.store.pendingEnvelopes().map(\.id)
        try h.store.recordHomeSize(old, from: from, context: h.command())
        let between = try h.board
        #expect(between.origin?.size == old.proposed && between.destination == previous.destination)
        #expect(SpaceReview(between).capacity == nil)
        try h.store.recordHomeSize(new, from: to, context: h.command())
        let latest = try h.board
        #expect(latest.origin?.size == old.proposed && latest.destination?.size == new.proposed)
        #expect(latest.items == previous.items && latest.rooms == previous.rooms)
        #expect(SpaceReview(latest).capacity?.highCuFt == 250)
        let fresh = try ticket(h, .destination)
        #expect(throws: HomeSizeIssue.unchanged) {
            try h.store.recordHomeSize(fresh.opening, from: fresh, context: h.command())
        }
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(new, from: to, context: h.command())
        }
        let added = try h.store.pendingEnvelopes().filter { !history.contains($0.id) }
        #expect(added.count == 2)
        let targets = added.compactMap { e -> UUID? in
            guard case .homeSizeSet(let payload) = e.event else { return nil }
            return payload.homeId
        }
        #expect(Set(targets) == [old.homeID, new.homeID])
        #expect(added.allSatisfy { $0.streamId == h.householdID && $0.streamType == .household })
    }

    @Test func aNewMoveOrDifferentSetOfMovesRequiresAnotherLook() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let initial = try ticket(h, .destination)
        var draft = initial.opening
        draft.band = .twoBedroom
        let independent = try HouseholdStore()
        try independent.append(h.store.pendingEnvelopes())
        let extra = try sharedMove(h)
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(draft, from: initial, context: h.command())
        }
        let second = try ticket(h, .destination)
        #expect(second.moveCount == 2 && second.scope.contains("2 moves"))
        #expect(second.saveLabel.contains("2 moves"))
        #expect(!second.scope.contains("Example") && !second.scope.contains("Seattle"))
        #expect(throws: MoveErasureError.sharedHome) {
            try h.store.reviewMoveRemoval(extra, in: h.householdID)
        }
        // Two offline copies of the same move each acquired a
        // different second move. A count by itself would agree.
        let first = try h.board.move
        let otherMove = try Commands.createMove(
            householdId: h.householdID,
            originHomeId: first.destinationHomeId, destinationHomeId: first.originHomeId,
            dateWindow: nil, captureIntent: nil, context: h.command())
        try independent.append(otherMove)
        let different = try independent.homeSizeTicket(moveID: h.moveID, householdID: h.householdID, role: .destination)
        #expect(otherMove[0].streamId != extra && different.moveCount == second.moveCount)
        #expect(different.opening == second.opening)
        #expect(throws: HomeSizeIssue.changed) {
            try independent.recordHomeSize(draft, from: second, context: h.command())
        }
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(draft, from: different, context: h.command())
        }
        let acknowledged = try ticket(h, .destination)
        #expect(acknowledged.moveCount == 2)
        var confirmed = acknowledged.opening
        confirmed.band = .twoBedroom
        try h.store.recordHomeSize(confirmed, from: acknowledged, context: h.command())
        let other = try #require(try h.store.moveBoard(id: extra))
        let here = try h.board
        #expect(other.origin?.size?.bedrooms == 2 && other.origin == here.destination)
        #expect(other.destination == here.origin && here.origin?.size == nil)
        #expect(SpaceReview(other).capacity == nil && SpaceReview(here).capacity?.lowCuFt == 400)
    }

    @Test func anIdenticalVisibleReplacementStillProtectsANewerDecision() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let original = try ticket(h, .origin)
        let id = original.opening.homeID
        let area = AreaRange(lowSqFt: 810, highSqFt: 815, confidence: 1, method: "user_entered")
        func edit() throws -> [EventEnvelope] {
            try Commands.setHomeSize(
                householdId: h.householdID, homeId: id, bedrooms: 6, floorArea: area,
                hasGarage: true, hasBasement: false, hasStorageUnit: false, context: h.command())
        }
        try h.store.append(edit())
        let current = try ticket(h, .origin)
        var draft = current.opening
        draft.storage = true
        try h.store.append(edit())
        let before = try h.store.pendingEnvelopes().map(\.id)
        #expect(try draft.current(h.board))
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(draft, from: current, context: h.command())
        }
        #expect(try h.store.pendingEnvelopes().map(\.id) == before)
        let fresh = try ticket(h, .origin)
        var next = fresh.opening
        next.storage = true
        try h.store.recordHomeSize(next, from: fresh, context: h.command())
        let saved = try #require(try h.board.origin?.size)
        #expect(saved.bedrooms == 6 && saved.hasStorageUnit && saved.hasGarage)
        #expect(saved.floorArea == area)
    }

    @Test func aChangedStageOrMissingHouseholdDoesNotCarryAChoiceForward() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp")
        let initial = try ticket(h, .destination)
        var review = initial.opening
        review.band = .oneBedroom
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.homeSizeTicket(moveID: h.moveID, householdID: UUID(), role: .destination)
        }
        try h.store.saveMoveAction(
            .stage(.pickup), moveID: h.moveID, householdID: h.householdID, context: h.command(), custody: h.command())
        #expect(throws: HomeSizeIssue.changed) { try ticket(h, .origin) }
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(review, from: initial, context: h.command())
        }
        try h.store.saveMoveAction(
            .stage(.planning), moveID: h.moveID, householdID: h.householdID, context: h.command(), custody: h.command())
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(review, from: initial, context: h.command())
        }
        let reopened = try ticket(h, .origin)
        var next = reopened.opening
        next.band = .threeBedroom
        try h.store.wipeLocalHouseholdCompletely(
            householdId: h.householdID,
            captureBlobStore: makeTestBlobStore(), documentBlobStore: makeTestDocumentBlobStore(),
            keyStore: InMemoryHouseholdKeyStore())
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(next, from: reopened, context: h.command())
        }
        #expect(try h.store.allEnvelopes(householdId: h.householdID).isEmpty)
    }

    @Test func verifyReadbackBeforeCommittingThenRebuildFromHistory() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("sizing.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Sectional sofa\nBed")
        let ticket = try self.ticket(h, .destination)
        var edit = ticket.opening
        edit.band = .studio
        let before = try h.board
        let pending = try h.store.pendingEnvelopes().map(\.id)
        let second = try DatabaseQueue(path: path)
        try second.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER full BEFORE INSERT ON events WHEN NEW.type='home.size_set'
                    BEGIN SELECT RAISE(ABORT,'unable to persist'); END;
                    """)
        }
        #expect(throws: DatabaseError.self) {
            try h.store.recordHomeSize(edit, from: ticket, context: h.command())
        }
        #expect(try h.store.pendingEnvelopes().map(\.id) == pending)
        #expect(try h.board.destination == before.destination)
        try second.write { db in
            try db.execute(sql: "DROP TRIGGER full")
            // Simulate a lost projection before the readback. This must
            // roll back the new event as well as the home row.
            try db.execute(
                sql: """
                    CREATE TRIGGER lost AFTER UPDATE ON homes WHEN NEW.sizeJSON IS NOT NULL
                    BEGIN UPDATE homes SET sizeJSON = NULL WHERE id = NEW.id; END;
                    """)
        }
        #expect(throws: HomeSizeIssue.changed) {
            try h.store.recordHomeSize(edit, from: ticket, context: h.command())
        }
        #expect(try h.store.pendingEnvelopes().map(\.id) == pending)
        #expect(try h.board.destination == before.destination)
        try second.write { db in try db.execute(sql: "DROP TRIGGER lost") }
        try h.store.recordHomeSize(edit, from: ticket, context: h.command())
        let after = try h.board
        #expect(after.destination?.size == edit.proposed && after.origin == before.origin)
        #expect(try h.store.pendingEnvelopes().count == pending.count + 1)
        try second.write { db in
            try HouseholdStore.rebuildStream(streamType: .household, streamId: h.householdID, db: db)
        }
        let reopened = try HouseholdStore(path: path)
        let board = try #require(try reopened.moveBoard(id: h.moveID))
        #expect(board.destination == after.destination && board.origin == before.origin)
        #expect(board.items == before.items && board.rooms == before.rooms)
    }
}
