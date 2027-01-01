import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SeattleMovingListTests {
    private func selectAll(_ board: MoveBoard) -> MovingListReview {
        var review = MovingListReview(board)
        review.includeAll(true)
        return review
    }
    private func change(_ h: SeattleTestMove, _ item: UUID, _ choice: ItemDisposition) throws {
        let record = try ItemCommands.setDisposition(
            householdId: h.householdID, itemId: item, disposition: choice, context: h.command())
        try h.store.append([record])
    }

    @Test func aLateFailureRollsBackEveryLineAndTheOutbox() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("list.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Coffee table\n6 x Chair\nVanity")
        let decision = try selectAll(h.board)
        let original = try h.store.pendingEnvelopes().map(\.id)
        let queue = try DatabaseQueue(path: path)
        try queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER full BEFORE INSERT ON events WHEN NEW.type = 'item.disposition_set'
                    AND (SELECT COUNT(*) FROM events WHERE type='item.disposition_set') >= 2
                    BEGIN SELECT RAISE(ABORT, 'test only'); END;
                    """)
        }
        #expect(throws: DatabaseError.self) { try h.store.confirmMovingList(decision, context: h.command()) }
        #expect(try h.store.pendingEnvelopes().map(\.id) == original)
        #expect(try h.board.items.allSatisfy { $0.disposition == .undecided })
        try queue.write { try $0.execute(sql: "DROP TRIGGER full") }
        let receipt = try h.store.confirmMovingList(decision, context: h.command())
        #expect(receipt.count.lines == 3 && receipt.count.pieces == 8)
        let atomic = try HouseholdStore(path: path)
        let current = try #require(try atomic.moveBoard(id: h.moveID))
        #expect(current.items.allSatisfy { $0.disposition == .move })
        try atomic.undoMovingList(receipt, context: h.command())
        #expect(try h.board.items.allSatisfy { $0.disposition == .undecided })
        #expect(throws: MovingListError.undo) { try atomic.undoMovingList(receipt, context: h.command()) }
        let history = try h.store.pendingEnvelopes().filter {
            if case .itemDispositionSet = $0.event { true } else { false }
        }
        #expect(history.count == 6)
    }

    @Test func changesAndDeletionsCannotBeOverwrittenByOpenScreens() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Sofa\nBed\nChair")
        let initial = try selectAll(h.board)
        let foreign = try SeattleTestMove(HouseholdStore())
        #expect(throws: MovingListError.changed) {
            try foreign.store.confirmMovingList(initial, context: foreign.command())
        }
        let sofa = try #require(try h.board.items.first { $0.label == "Sofa" })
        try change(h, sofa.id, .donate)
        #expect(throws: MovingListError.changed) { try h.store.confirmMovingList(initial, context: h.command()) }
        var active = try selectAll(h.board)
        try h.add("Side table")
        #expect(throws: MovingListError.changed) { try h.store.confirmMovingList(active, context: h.command()) }
        active = try active.refreshing(h.board)
        #expect(active.remaining == 1 && active.selected.count == 2)
        let receipt = try h.store.confirmMovingList(active, context: h.command())
        #expect(try h.board.items.first { $0.id == sofa.id }?.disposition == .donate)
        let id = try #require(active.selected.first)
        let peer = try HouseholdStore()
        let entries = try h.store.pendingEnvelopes()
        try peer.append(Array(entries.reversed()))
        let peerDevice = UUID()
        let clock = HLCGenerator()
        let later = try [ItemDisposition.storage, .move].map { choice in
            try ItemCommands.setDisposition(
                householdId: h.householdID, itemId: id, disposition: choice,
                context: .init(deviceId: peerDevice, hlcGenerator: clock))
        }
        try peer.append(later)
        try h.store.append(Array(later.reversed()))
        #expect(try h.board.items.first { $0.id == id }?.disposition == .move)
        #expect(throws: MovingListError.undo) { try h.store.undoMovingList(receipt, context: h.command()) }
        #expect(try h.board.items.filter { $0.disposition == .move }.count == 2)
        let more = try selectAll(h.board)
        let last = try h.store.confirmMovingList(more, context: h.command())
        let item = try #require(try h.board.items.first { more.selected.contains($0.id) })
        let remove = try h.store.reviewRemoval(of: item)
        try h.store.removeItem(remove, including: [], context: h.command())
        #expect(throws: MovingListError.undo) { try h.store.undoMovingList(last, context: h.command()) }
        #expect(try h.store.item(id: item.id) == nil)
        try h.add("Final open line")
        let ignored = try selectAll(h.board)
        let removal = try h.store.reviewMoveRemoval(h.moveID, in: h.householdID)
        try h.store.removeMove(removal, context: h.command())
        #expect(throws: MovingListError.changed) { try h.store.confirmMovingList(ignored, context: h.command()) }
    }

    @Test func unresolvedLinesBlockComparisonsWhileEffectiveLoadAndRangesStayTheSame() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Floor lamp\n6 x Dining chair\nHigh shelf")
        let board = try h.board
        let setAside = try #require(board.items.first { $0.label == "High shelf" })
        try change(h, setAside.id, .storage)
        var sheet = try CostDraft(h.board, method: .rental)
        sheet.title = "Drive with a helper"
        var input = CostLineInput()
        input.rate.low = "450"
        sheet.lines = [try input.calculate().line]
        sheet.checked = Set(MoveCostCategory.allKnown)
        sheet.aligned = true
        try h.act(.saveCost(sheet))
        let before = try h.board
        let range = InventoryBand(before.moving)
        let price = try #require(before.costReviews(now: Date()).first)
        #expect(price.comparable == nil && price.open.contains { $0.contains("undecided") })
        var selection = selectAll(before)
        let target = try #require(before.moving.first)
        selection.include(false, item: target.id)
        _ = try h.store.confirmMovingList(selection, context: h.command())
        #expect(try h.board.costReviews(now: Date()).first?.comparable == nil)
        let receipt = try h.store.confirmMovingList(selectAll(h.board), context: h.command())
        let after = try h.board
        #expect(
            InventoryBand(after.moving) == range && after.costReviews(now: Date()).first?.comparable == 45000...45000)
        #expect(after.items.first { $0.id == setAside.id }?.disposition == .storage)
        try h.store.undoMovingList(receipt, context: h.command())
        #expect(try h.board.costReviews(now: Date()).first?.comparable == nil)
        try change(h, target.id, .donate)
        #expect(try h.board.costReviews(now: Date()).first?.changes.isEmpty == false)
    }

    #if DEBUG
    @Test func aHouseholdCanConfirm247PiecesWithoutChangingASingleReceipt() throws {
        let device = UUID()
        let clock = HLCGenerator()
        func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let store = try HouseholdStore()
        try store.append(Commands.createHousehold(context: command()))
        let move = try SeattleDemo.seed(
            .large, store: store, today: .init(year: 2028, month: 2, day: 29), context: command)
        var b = try #require(try store.moveBoard(id: move))
        try store.saveMoveAction(
            .money(.payment, .init(amountCents: 25000, currency: "USD"), reason: "Earlier deposit"),
            moveID: move, householdID: b.move.householdId, context: command(), custody: command())
        try store.saveMoveAction(
            .task("access", done: true), moveID: move, householdID: b.move.householdId, context: command(),
            custody: command())
        b = try #require(try store.moveBoard(id: move))
        let old = Reconciliation(b)
        let decision = selectAll(b)
        #expect(decision.ready.pieces == 247 && decision.ready.lines == 205 && decision.checkFirst.isEmpty)
        let receipt = try store.confirmMovingList(decision, context: command())
        let duplicate = try HouseholdStore()
        try duplicate.append(Array(try store.pendingEnvelopes().reversed()))
        for db in [store, duplicate] {
            let saved = try #require(try db.moveBoard(id: move))
            #expect(!MovingListReview(saved).hasWork && saved.items.allSatisfy { $0.disposition == .move })
            let comparison = Reconciliation(saved)
            #expect(old.itemCount == comparison.itemCount && old.boxCount == comparison.boxCount)
            #expect(saved.boxes == b.boxes && saved.openIncidents.count == b.openIncidents.count)
            #expect(saved.charges.map(\.id) == b.charges.map(\.id) && saved.done == b.done)
        }
        try store.undoMovingList(receipt, context: command())
        let final = try #require(try store.moveBoard(id: move))
        #expect(final.items == b.items && final.boxes == b.boxes)
    }
    #endif
}
