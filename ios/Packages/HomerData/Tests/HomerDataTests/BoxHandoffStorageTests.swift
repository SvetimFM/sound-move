import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct BoxHandoffStorageTests {
    private func fill(_ h: SeattleTestMove, count: Int) throws -> [UUID] {
        let first = try h.board
        let boxes = try (1...count).map { n in
            try BoxCommands.addBox(
                householdId: h.householdID, homeId: first.move.originHomeId, roomId: h.roomID,
                number: n, contentsSummary: "Cookbooks", fragile: false, captureIds: [], itemIds: [],
                context: h.command())
        }
        try h.store.appendNative(boxes.map(\.envelope))
        return boxes.map(\.boxId)
    }
    private func ready(_ h: SeattleTestMove, ordered ids: [UUID], point: BoxCustodyPoint = .loaded) throws
        -> BoxHandoffs
    {
        let index = try BoxHandoffIndex(h.board)
        var selection = try BoxHandoffs(in: index, point: point, who: .crew)
        for id in ids { try selection.collect(BoxQRCode.encode(boxId: id), in: index) }
        return selection
    }
    @Test func queueHasNoSideEffectsAndALateStorageFailureRollsBackTheEntireBatch() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("handoffs.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let ids = try fill(h, count: 21)
        let prior = try h.store.pendingEnvelopes()
        var batch = try ready(h, ordered: ids + ids)
        #expect(batch.rows.count == 21)
        batch.remove(ids[2])
        #expect(try h.store.pendingEnvelopes().map(\.id) == prior.map(\.id))
        let writer = try DatabaseQueue(path: path)
        try writer.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER no_more_handoffs BEFORE INSERT ON events WHEN NEW.type = 'box.custody_recorded'
                    AND (SELECT COUNT(*) FROM events WHERE type='box.custody_recorded') >= 10
                    BEGIN SELECT RAISE(ABORT,'test full'); END;
                    """)
        }
        #expect(throws: DatabaseError.self) { try h.store.saveBoxHandoffs(batch, context: h.command()) }
        #expect(try h.store.pendingEnvelopes().map(\.id) == prior.map(\.id))
        #expect(try h.board.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        try writer.write { db in try db.execute(sql: "DROP TRIGGER no_more_handoffs") }
        let time = h.command()
        try h.store.saveBoxHandoffs(batch, context: time)
        #expect(throws: BoxHandoffError.stale) { try h.store.saveBoxHandoffs(batch, context: h.command()) }
        let fresh = try HouseholdStore(path: path)
        let now = try #require(try fresh.moveBoard(id: h.moveID))
        #expect(now.boxes.filter { $0.custodyByPoint.isEmpty }.map(\.id) == [ids[2]])
        #expect(now.observations.isEmpty && Reconciliation(now).boxCount.loaded == 20)
        #expect(Reconciliation(now).boxCount.received == 0)
        let saved = try fresh.pendingEnvelopes().filter {
            if case .boxCustodyRecorded = $0.event { return true }
            return false
        }
        #expect(saved.count == 20)
        for event in saved {
            guard case .boxCustodyRecorded(let v) = event.event else { continue }
            #expect(v.who == .crew && v.custodyPoint == .loaded)
            #expect(abs(v.occurredAt.timeIntervalSince(time.occurredAt)) < 0.002)
            #expect(event.custodyLink != nil)
        }
        let other = try HouseholdStore()
        try other.append(Array(try fresh.pendingEnvelopes().reversed()))
        let replica = try #require(try other.moveBoard(id: h.moveID))
        #expect(replica.boxes == now.boxes)
    }

    @Test func rejectStaleRowsAndErasedCartonsBeforeAnyOtherScansAreRecorded() throws {
        for change in 0..<4 {
            let h = try SeattleTestMove(HouseholdStore())
            let ids = try fill(h, count: 12)
            let batch = try ready(h, ordered: ids)
            switch change {
            case 0: try h.act(.stage(.delivery))
            case 1:
                try h.store.append([
                    BoxCommands.deleteBox(householdId: h.householdID, boxId: ids[11], context: h.command())
                ])
            case 2:
                _ = try h.store.correctBox(
                    householdId: h.householdID, boxId: ids[11], field: .number, value: "18", previousValue: "12",
                    context: h.command())
            default:
                try h.act(.condition(ids[11], .box, .missing, detail: "Missing at stop", capture: nil))
            }
            let count = try h.store.pendingEnvelopes().count
            #expect(throws: BoxHandoffError.stale) { try h.store.saveBoxHandoffs(batch, context: h.command()) }
            #expect(try h.store.pendingEnvelopes().count == count)
            #expect(try h.board.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        }
    }

    @Test func aGenericScanCannotSettleDamageLossOrWithheldCartons() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let ids = try fill(h, count: 4)
        try h.act(.stage(.pickup))
        try h.act(.condition(ids[0], .box, .withheld, detail: "Riding with us", capture: nil))
        try h.act(.stage(.delivery))
        try h.act(.condition(ids[1], .box, .missing, detail: "Still out", capture: nil))
        try h.act(.condition(ids[2], .box, .damaged, detail: "Dent", capture: nil))
        try h.act(.condition(ids[3], .box, .unchecked, detail: "Ask before counting", capture: nil))
        let prior = try h.board
        #expect(throws: BoxHandoffError.held) { try ready(h, ordered: [ids[0]], point: .delivered) }
        #expect(throws: BoxHandoffError.condition) { try ready(h, ordered: [ids[1]], point: .delivered) }
        #expect(throws: BoxHandoffError.condition) { try ready(h, ordered: [ids[2]], point: .opened) }
        #expect(throws: BoxHandoffError.condition) { try ready(h, ordered: [ids[3]], point: .opened) }
        let after = try h.board
        #expect(after.observations == prior.observations && after.boxes == prior.boxes)
        #expect(after.openIncidents.count == 2)
        let row = try #require(Reconciliation(after).lines.first { $0.id == ids[1] })
        var edit = ConditionEdit(ConditionReview(row, on: after))
        edit.select(.received)
        edit.correctionConfirmed = true
        try h.store.saveObservation(edit, context: h.command())
        let now = try ready(h, ordered: [ids[1]], point: .opened)
        try h.store.saveBoxHandoffs(now, context: h.command())
        #expect(try h.board.openIncidents.count == 1)
        #expect(try h.store.box(id: ids[1])?.hasReached(.opened) == true)
    }

    @Test func B2626ANewDescriptionOnTheOtherCartonStopsAMixedBatch() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let ids = try fill(h, count: 2)
        let board = try h.board
        let sibling = try BoxCommands.addBox(
            householdId: h.householdID, homeId: board.move.originHomeId, roomId: h.roomID, number: 2,
            contentsSummary: "Blue tape", fragile: false, captureIds: [], itemIds: [], context: h.command())
        try h.store.appendNative([sibling.envelope])
        let index = try BoxHandoffIndex(h.board)
        var selection = try ready(h, ordered: [ids[0]])
        let matches = CartonNumberMatch("2", in: index)
        let chosen = try #require(matches.rows.first { $0.id == ids[1] })
        try selection.byNumber(chosen, from: matches, matched: true, in: index)
        #expect(selection.rows.count == 2)
        _ = try h.store.correctBox(
            householdId: h.householdID, boxId: sibling.boxId, field: .contentsSummary,
            value: "Cookbooks", previousValue: "Blue tape", context: h.command())
        let before = try h.store.pendingEnvelopes()
        #expect(throws: BoxHandoffError.stale) { try h.store.saveBoxHandoffs(selection, context: h.command()) }
        #expect(try h.store.pendingEnvelopes().map(\.id) == before.map(\.id))
        #expect(try h.board.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
    }

    @Test func B2627PaperAndQRCreateOnlyTheChosenHandoffsAtConfirmation() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let ids = try fill(h, count: 4)
        let before = try h.store.pendingEnvelopes()
        let index = try BoxHandoffIndex(h.board)
        var selection = try ready(h, ordered: [ids[0], ids[1]])
        for text in ["2", "3", "4", "4"] {
            let search = CartonNumberMatch(text, in: index)
            let row = try #require(search.rows.first)
            try selection.byNumber(row, from: search, matched: false, in: index)
        }
        selection.remove(ids[1])
        selection.remove(ids[3])
        #expect(try h.store.pendingEnvelopes().map(\.id) == before.map(\.id))
        try h.store.saveBoxHandoffs(selection, context: h.command())
        let current = try h.board
        #expect(Set(current.boxes.filter { $0.hasReached(.loaded) }.map(\.id)) == Set([ids[0], ids[2]]))
        #expect(current.observations.isEmpty && Reconciliation(current).boxCount.received == 0)
        #expect(try h.store.pendingEnvelopes().count == before.count + 2)
    }
}

extension BoxHandoffStorageTests {
    @Test func B3109ChangingTheStageBetweenPermissionAndTheFirstTapLeavesNoHandoff() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let ids = try fill(h, count: 2)
        try h.act(.stage(.pickup))
        let qr = BoxQRCode.encode(boxId: ids[0])
        var reader = BoxHandoffReader(point: .loaded)
        reader.refresh(try BoxHandoffIndex(h.board))
        reader.flow.start()
        let opened = reader.flow.attempt
        reader.flow.permission(nil, for: opened, active: true)
        let before = try h.store.pendingEnvelopes().map(\.id)
        #expect(try reader.read(qr, from: .batch, attempt: opened, addingTo: nil) == nil)
        #expect(try h.store.pendingEnvelopes().map(\.id) == before)
        try h.act(.stage(.delivery))
        let arrival = try h.store.pendingEnvelopes().map(\.id)
        // The writer can learn of a change before the observer. A deliberate
        // tap in this gap still belongs to pickup and cannot be written.
        guard case .record(let stale) = try reader.read(qr, from: .tapQR, attempt: opened, addingTo: nil) else {
            Issue.record("Expected the earlier tap to carry its pickup scope.")
            return
        }
        #expect(throws: BoxHandoffError.stale) { try h.store.saveBoxHandoffs(stale, context: h.command()) }
        let changed = reader.refresh(try BoxHandoffIndex(h.board))
        #expect(changed)
        #expect(try reader.read(qr, from: .tapQR, attempt: opened, addingTo: nil) == nil)
        #expect(try h.store.pendingEnvelopes().map(\.id) == arrival)
        #expect(try h.board.boxes.allSatisfy { $0.custodyByPoint.isEmpty })

        reader.point = .delivered
        reader.flow.start()
        let current = reader.flow.attempt
        reader.flow.permission(nil, for: current, active: true)
        #expect(try reader.read(qr, from: .tapQR, attempt: opened, addingTo: nil) == nil)
        guard case .record(let tap) = try reader.read(qr, from: .tapQR, attempt: current, addingTo: nil) else {
            Issue.record("A new tap on the intended carton was lost.")
            return
        }
        try h.store.saveBoxHandoffs(tap, context: h.command())
        let cartons = try h.board.boxes
        let saved = try #require(cartons.first { $0.id == ids[0] })
        #expect(saved.custodyByPoint.count == 1 && saved.custodyByPoint[.delivered]?.who == .me)
        #expect(cartons.first { $0.id == ids[1] }?.custodyByPoint.isEmpty == true)
        #expect(try h.store.pendingEnvelopes().count == arrival.count + 1)
    }

    @Test func B3110AStaleFirstDetectionCannotStartANewBatch() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let ids = try fill(h, count: 2)
        let first = BoxQRCode.encode(boxId: ids[0])
        let second = BoxQRCode.encode(boxId: ids[1])
        var reader = BoxHandoffReader(point: .loaded)
        reader.collecting = true
        reader.refresh(try BoxHandoffIndex(h.board))
        reader.flow.start()
        let prior = reader.flow.attempt
        reader.flow.permission(nil, for: prior, active: false)
        try h.act(.plan(.professional, .household, .cost, offer: nil))
        let changed = reader.refresh(try BoxHandoffIndex(h.board))
        #expect(changed)
        reader.flow.activated()
        #expect(try reader.read(first, from: .batch, attempt: prior, addingTo: nil) == nil)
        reader.who = .crew
        reader.flow.start()
        let current = reader.flow.attempt
        reader.flow.permission(nil, for: current, active: true)
        let before = try h.store.pendingEnvelopes().map(\.id)
        guard case .review(let selection, _) = try reader.read(second, from: .batch, attempt: current, addingTo: nil)
        else {
            Issue.record("Expected a separate batch for review.")
            return
        }
        #expect(try reader.read(first, from: .batch, attempt: prior, addingTo: selection) == nil)
        #expect(try reader.read(second, from: .batch, attempt: current, addingTo: selection) == nil)
        #expect(try reader.read(first, from: .tapQR, attempt: current, addingTo: selection) == nil)
        #expect(try h.store.pendingEnvelopes().map(\.id) == before)
        reader.flow.pause()
        #expect(try reader.read(first, from: .batch, attempt: current, addingTo: selection) == nil)
        #expect(try h.board.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        try h.store.saveBoxHandoffs(selection, context: h.command())
        let saved = try h.board.boxes
        #expect(saved.first { $0.id == ids[0] }?.custodyByPoint.isEmpty == true)
        #expect(saved.first { $0.id == ids[1] }?.custodyByPoint[.loaded]?.who == .crew)
        #expect(try h.store.pendingEnvelopes().count == before.count + 1)
    }
}
