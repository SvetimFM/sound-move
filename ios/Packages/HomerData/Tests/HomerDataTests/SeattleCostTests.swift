import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SeattleCostTests {
    private func fixed(_ price: String) throws -> MoveCostLine {
        var rate = CostLineInput()
        rate.rate.low = price
        return try rate.calculate().line
    }

    private func save(_ h: SeattleTestMove, _ action: MoveAction) throws {
        try h.store.saveMoveAction(
            action, moveID: h.moveID, householdID: h.householdID,
            context: h.command(), custody: h.command())
    }

    private func seed(_ path: String) throws -> UUID {
        let owner = try SeattleTestMove(HouseholdStore(path: path))
        try owner.add("Coffee table")
        let original = try owner.board
        var option = CostDraft(original, method: .rental)
        option.title = "Van plus help"
        option.lines = [try fixed("175.01")]
        option.checked = Set(MoveCostCategory.allKnown)
        option.aligned = true
        try save(owner, .saveCost(option))
        let board = try owner.board
        #expect(board.plan == nil && board.bookings.isEmpty && board.charges.isEmpty)
        #expect(board.estimateRequest == original.estimateRequest)
        #expect(board.schedule(today: .civil(Date())).map(\.id) == original.schedule(today: .civil(Date())).map(\.id))
        let row = try #require(board.costReviews(now: Date()).first)
        #expect(row.subtotal?.cents == 17501...17501)
        let event = try #require(board.entries.first { $0.streamId == row.id })
        let wire = String(decoding: try HomerJSON.encoder.encode(event), as: UTF8.self)
        #expect(!wire.contains("Coffee table") && !wire.contains("Bellevue") && !wire.contains("Example Road"))
        return owner.moveID
    }

    @Test func offlineSiblingsMustBeReviewedAndCanBeReopenedCombinedOrCopied() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        let path = url.appendingPathComponent("options.sqlite").path
        let id = try seed(path)
        let owner = try HouseholdStore(path: path)
        let peer = try HouseholdStore()
        let events = try owner.pendingEnvelopes()
        try peer.append(Array(events.reversed()))
        let initial = try #require(try owner.moveBoard(id: id))
        let before = try #require(initial.costOptions.first)
        let original = try #require(before.current)
        var stale = try before.edit(initial, version: original)
        let copy = try before.edit(initial, version: original, copy: true)
        #expect(copy.checked.isEmpty && !copy.aligned && copy.title.isEmpty)
        var branchEvents = [EventEnvelope]()
        for (i, store) in [owner, peer].enumerated() {
            let board = try #require(try store.moveBoard(id: id))
            let option = try #require(board.costOptions.first)
            var draft = try option.edit(board, version: original)
            draft.lines.append(try fixed(i == 0 ? "45.00" : "65.00"))
            #expect(!draft.aligned && !draft.checked.contains(.transport))
            let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
            let event = try board.record(.saveCost(draft), context: context)
            try store.append([event])
            branchEvents.append(event)
        }
        let device = UUID()
        let clock = HLCGenerator()
        func saveLocal(_ action: MoveAction) throws {
            try owner.saveMoveAction(
                action, moveID: id, householdID: initial.move.householdId,
                context: .init(deviceId: device, hlcGenerator: clock),
                custody: .init(deviceId: device, hlcGenerator: clock))
        }
        stale.title = "Stale"
        #expect(throws: CostError.current) { try saveLocal(.saveCost(stale)) }
        #expect(throws: CostError.current) { try saveLocal(.eraseCost(before)) }
        #expect(throws: CostError.current) { try saveLocal(.saveCost(copy)) }
        try owner.append(branchEvents.reversed())
        try peer.append(branchEvents)
        let b = try #require(try owner.moveBoard(id: id))
        let p = try #require(try peer.moveBoard(id: id))
        let conflict = try #require(b.costOptions.first)
        #expect(conflict.heads.count == 2 && conflict.current == nil)
        #expect(conflict.heads.map(\.id) == p.costOptions.first?.heads.map(\.id))
        #expect(b.costReviews(now: Date()).first?.subtotal == nil)
        let chosen = try #require(conflict.heads.first)
        var resolution = try conflict.edit(b, version: chosen)
        resolution.title = "Loading and unloading"
        resolution.lines = [try fixed("175.01"), try fixed("45"), try fixed("65")]
        #expect(throws: CostError.current) { try saveLocal(.saveCost(resolution)) }
        resolution.reviewedAlternatives = true
        try saveLocal(.saveCost(resolution))
        let after = try #require(try owner.moveBoard(id: id))
        let option = try #require(after.costOptions.first)
        let resolved = try #require(option.current)
        #expect(option.versions.count == 4 && Set(resolved.value.previousIds) == Set(branchEvents.map(\.streamId)))
        #expect(after.costReviews(now: Date()).first?.subtotal?.cents == 28501...28501)
        var duplicate = try option.edit(after, version: resolved, copy: true)
        duplicate.title = "Separate plan"
        try saveLocal(.saveCost(duplicate))
        try saveLocal(.eraseCost(option))
        let replica = try HouseholdStore()
        try replica.append(Array(try owner.pendingEnvelopes().reversed()))
        for db in [owner, replica] {
            let final = try #require(try db.moveBoard(id: id))
            #expect(final.costOptions.count == 1 && final.costOptions.first?.title == "Separate plan")
            #expect(final.costOptions.first?.versions.count == 1 && final.plan == nil)
        }
    }

    @Test func transactionRechecksHomeAndPricingAndRecoversAfterWriteFault() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("fault.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Table")
        var option = try CostDraft(h.board)
        option.title = "Weekend"
        option.lines = [try fixed("89.00")]
        try h.add("Chair")
        #expect(throws: CostError.changed) { try save(h, .saveCost(option)) }
        option.recheck(try h.board)
        let queue = try DatabaseQueue(path: path)
        try queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER full BEFORE INSERT ON events WHEN NEW.type = 'move.cost_plan_recorded'
                    BEGIN SELECT RAISE(ABORT,'out of space'); END;
                    """)
        }
        #expect(throws: (any Error).self) { try save(h, .saveCost(option)) }
        #expect(try h.board.costOptions.isEmpty)
        try queue.write { db in try db.execute(sql: "DROP TRIGGER full") }
        try save(h, .saveCost(option))
        #expect(try h.board.costOptions.count == 1)
        let second = try SeattleTestMove(HouseholdStore())
        #expect(throws: CostError.current) { try save(second, .saveCost(option)) }
    }

    @Test func erasedWorkingHistoryCannotReturnViaAnotherDeviceOrChangePaymentFacts() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Table")
        try h.act(.money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "Request"))
        try h.act(.money(.payment, .init(amountCents: 50000, currency: "USD"), reason: "Deposit"))
        try h.act(.money(.refund, .init(amountCents: 15000, currency: "USD"), reason: "Refund"))
        let original = try h.board
        var draft = CostDraft(original)
        draft.title = "Erase this option"
        draft.lines = [try fixed("900.45")]
        try save(h, .saveCost(draft))
        let first = try #require(try h.board.costOptions.first)
        var edit = try first.edit(h.board, version: #require(first.current))
        edit.title = "Erase this revision"
        try save(h, .saveCost(edit))
        let before = try h.board
        let second = try #require(before.costOptions.first)
        var later = try second.edit(before, version: #require(second.current))
        later.title = "Erase this late change"
        let late = try before.record(.saveCost(later), context: h.command())
        let rows = try h.store.pendingEnvelopes()
        try save(h, .eraseCost(second))
        let tombstone = try #require(try h.store.pendingEnvelopes().first { $0.streamId == first.id })
        let peer = try HouseholdStore()
        try peer.append([tombstone])
        for db in [peer, h.store] {
            try db.append([late] + rows.reversed())
            try db.append(rows + [late])
            let restored = try #require(try db.moveBoard(id: h.moveID))
            #expect(restored.costOptions.isEmpty && restored.openIncidents.count == 1)
            #expect(MoveBalance(restored) == MoveBalance(original))
            #expect(restored.activity.map(\.id) == original.activity.map(\.id))
            let log = try db.allEnvelopes(householdId: h.householdID)
            let encoded = String(decoding: try HomerJSON.encoder.encode(log), as: UTF8.self)
            #expect(!encoded.contains("Erase this") && !encoded.contains("\"amountCents\":90045"))
            let pending = Set(try db.pendingEventDeletions().map(\.subjectId))
            #expect(Set(second.versions.map(\.id) + [late.streamId]).isSubset(of: pending))
        }
    }
}
