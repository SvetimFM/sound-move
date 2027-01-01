import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct QuickRoomStorageTests {
    private func draft(_ h: SeattleTestMove, _ lines: [QuickRoomLine]) throws -> QuickRoom {
        var room = QuickRoom(try #require(try h.board.rooms.first { $0.id == h.roomID }))
        for line in lines { try room.add(line) }
        return room
    }
    private func ready(_ h: SeattleTestMove) throws -> QuickRoomReview {
        let d = try draft(
            h,
            [
                .init("Chair", count: "6", size: .chair),
                .init("Lamp", count: "2", size: .medium, fragile: true),
                .init("Cartons", count: "4", size: .carton),
            ])
        var review = try QuickRoomReview(d, on: h.board)
        review.confirmCounts(true)
        return review
    }

    @Test func oneEstimateThroughDecisionPartialArrivalAndReverseReplay() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.act(.task("supplies", done: true))
        try h.act(.money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "New rate"))
        let original = try h.board
        let d = try draft(
            h,
            [
                .init("Sofa", size: .sofa), .init("Chair", count: "2", size: .chair),
                .init("Book", count: "160", size: .book),
                .init("Taza", count: "12", size: .dish, fragile: true),
                .init("Plato", count: "12", size: .dish, fragile: true),
                .init("Vaso de vidrio", count: "12", size: .dish, fragile: true),
                .init("Garment", count: "48", size: .clothing),
                .init("Moving box", count: "4", size: .carton),
            ])
        var estimate = try QuickRoomReview(d, on: original)
        #expect(estimate.pieces == 247 && estimate.boxes == 4 && !estimate.ready)
        #expect(throws: RoomListError(.approval)) { try h.store.saveQuickRoom(estimate, context: h.command()) }
        estimate.confirmCounts(true)
        let command = h.command()
        let ids = try estimate.events(on: original, context: command).map(\.id)
        let prior = try h.store.pendingEnvelopes()
        try h.store.saveQuickRoom(estimate, context: command)
        #expect(throws: RoomListError(.stale)) { try h.store.saveQuickRoom(estimate, context: command) }
        let sent = try h.store.pendingEnvelopes()
        #expect(sent.count == prior.count + 11 && Set(ids).isSubset(of: Set(sent.map(\.id))))
        let start = try h.board
        #expect(start.charges == original.charges && start.done == original.done && start.offers == original.offers)
        #expect(start.items.count == 7 && start.items.allSatisfy { $0.disposition == .undecided && !$0.needsSizing })
        #expect(start.boxes.map(\.number) == [1, 2, 3, 4])
        #expect(start.boxes.allSatisfy { $0.custodyByPoint.isEmpty && $0.itemIds.isEmpty && $0.captureIds.isEmpty })
        let book = try #require(start.items.first { $0.label == "Book" })
        #expect(book.volumeRange.highCuFt == 0.14 * 160 && book.weightRange.highLb == 480)
        let counts = Reconciliation(start)
        #expect(counts.itemCount.unchecked == 247 && counts.boxCount.unchecked == 4)
        var decision = MovingListReview(start)
        #expect(decision.ready.pieces == 247 && decision.ready.lines == 7)
        decision.includeAll(true)
        let result = try h.store.confirmMovingList(decision, context: h.command())
        #expect(result.count.pieces == 247)
        let approved = try h.board
        #expect(approved.items.allSatisfy { $0.disposition == .move })
        let mugs = try #require(approved.items.first { $0.label == "Taza" })
        try h.act(
            .condition(
                mugs.id, .item, .countedPickup, detail: nil, capture: nil,
                tally: .init(expected: 12, present: 12, damaged: 0, missing: 0)))
        try h.act(
            .condition(
                mugs.id, .item, .countedDelivery, detail: "One cracked rim", capture: nil,
                tally: .init(expected: 12, present: 4, damaged: 1, missing: 0)))
        let replica = try HouseholdStore()
        try replica.append(h.store.pendingEnvelopes().reversed())
        for store in [replica, h.store] {
            let after = try #require(try store.moveBoard(id: h.moveID))
            let index = BoxFinder(after)
            #expect(after.boxes == approved.boxes && after.items == approved.items)
            #expect(index.find("Box 4").boxes.map(\.id) == [after.boxes[3].id])
            let totals = index.cargo.itemCount
            #expect(totals.total == 247 && totals.loaded == 12 && totals.received == 4)
            #expect(totals.damaged == 1 && totals.missing == 0 && totals.unchecked == 243)
            #expect(index.cargo.boxCount.unchecked == 4)
        }
        try h.store.append([
            ItemCommands.setDisposition(
                householdId: h.householdID, itemId: book.id,
                disposition: .donate, context: h.command())
        ])
        let removed = try h.board
        #expect(Reconciliation(removed).itemCount.total == 87 && removed.items.count == 7)
        #expect(removed.boxes == approved.boxes && removed.charges == approved.charges)
    }

    @Test func exactRoomScopeAndBilingualDuplicatesNeverReplaceAnEarlierChoice() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Chair\nBox 05 · Mug")
        let start = try h.board
        let picks = try draft(h, [.init("Silla", count: "6", size: .chair), .init("Taza", count: "4", size: .dish)])
        var review = try QuickRoomReview(picks, on: start)
        #expect(review.existing == Set(picks.lines.map(\.id)) && review.duplicates == review.existing)
        let foreign = try SeattleTestMove(HouseholdStore())
        review.confirmCounts(true)
        #expect(throws: RoomListError(.duplicate)) { try h.store.saveQuickRoom(review, context: h.command()) }
        review.confirmDuplicates(true)
        #expect(throws: RoomListError(.stale)) { try foreign.store.saveQuickRoom(review, context: foreign.command()) }
        #expect(try foreign.board.items.isEmpty)
        try h.store.saveQuickRoom(review, context: h.command())
        let saved = try h.board
        #expect(saved.items.count == 4 && Set(start.items).isSubset(of: Set(saved.items)))
        let table = try RoomListReview(RoomList.parse("Kitchen:\nMug\nCHAIR"), on: saved)
        #expect(table.summary.alreadyListed == [2, 3])
    }

    @Test func lateChangesRequireReviewEvenAfterChoosingToKeepDuplicates() throws {
        for test in 0...3 {
            let h = try SeattleTestMove(HouseholdStore())
            var review = try ready(h)
            review.confirmDuplicates(true)
            switch test {
            case 0: try h.add("Silla")
            case 1:
                let room = try #require(try h.board.rooms.first)
                _ = try h.store.createBox(
                    moveID: h.moveID, room: room, contents: "Paintings", fragile: true, context: h.command())
            case 2: try h.act(.stage(.pickup))
            default: try h.act(.stage(.closed))
            }
            let start = try h.board
            let pending = try h.store.pendingEnvelopes().map(\.id)
            #expect(throws: RoomListError(.stale)) { try h.store.saveQuickRoom(review, context: h.command()) }
            let final = try h.board
            #expect(
                final.boxes == start.boxes && final.items == start.items && final.observations == start.observations)
            #expect(try h.store.pendingEnvelopes().map(\.id) == pending)
            if test == 3 {
                #expect(throws: RoomListError(.stale)) { try ready(h) }
            }
        }
    }

    @Test func aFailedFourthBoxRollsBackLoosePiecesLabelsAndOutboxTogether() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("counts.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let queue = try DatabaseQueue(path: path)
        let choice = try ready(h)
        let ids = try h.store.pendingEnvelopes().map(\.id)
        try queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER refuse_fourth BEFORE INSERT ON events WHEN NEW.type = 'box.added'
                    AND (SELECT COUNT(*) FROM events WHERE type='box.added') >= 3
                    BEGIN SELECT RAISE(ABORT, 'test only'); END;
                    """)
        }
        let command = h.command()
        #expect(throws: DatabaseError.self) { try h.store.saveQuickRoom(choice, context: command) }
        let failed = try h.board
        #expect(failed.items.isEmpty && failed.boxes.isEmpty)
        #expect(try h.store.pendingEnvelopes().map(\.id) == ids)
        try queue.write { try $0.execute(sql: "DROP TRIGGER refuse_fourth") }
        try h.store.saveQuickRoom(choice, context: command)
        let db = try HouseholdStore(path: path)
        let saved = try #require(try db.moveBoard(id: h.moveID))
        #expect(saved.items.count == 2 && saved.boxes.count == 4)
        #expect(Reconciliation(saved).itemCount.total == 8 && saved.observations.isEmpty)
        #expect(try db.pendingEnvelopes().count == ids.count + 6)
    }
}
