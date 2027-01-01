import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct BoxLabelStorageTests {
    @discardableResult private func carton(_ h: SeattleTestMove, _ n: Int, items: [UUID] = [], pictures: [UUID] = [])
        throws -> UUID
    {
        let batch = try BoxCommands.addBox(
            householdId: h.householdID, homeId: h.board.move.originHomeId, roomId: h.roomID,
            number: n, contentsSummary: "Kitchen", fragile: true, captureIds: pictures, itemIds: items,
            context: h.command())
        try h.store.appendNative([batch.envelope])
        return batch.boxId
    }

    @Test func relabelTheChosenCartonOnlyWithNoSideEffectsOnLossOrCustody() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Pasta bowl")
        let bowl = try #require(try h.board.items.first)
        let image = try h.capture(Data([1, 3]), point: .pickup)
        let a = try carton(h, 7, items: [bowl.id], pictures: [image])
        let b = try carton(h, 7)
        let index = try StickerIndex(h.board)
        let current = try #require(index.lines.first { $0.id.id == a })
        var tag = StickerReview(current, index: index)
        tag.text = "B-073"
        tag.checked = true
        try h.act(.stickers(tag))
        try h.act(.stage(.delivery))
        try h.act(.condition(a, .box, .damaged, detail: "Split at one edge", capture: nil))
        let first = try h.board
        let draft = try BoxRelabel(on: first, boxID: a)
        let also = try BoxRelabel(on: first, boxID: b)
        let before = try h.store.pendingEnvelopes()
        #expect(throws: BoxLabelError.confirm) {
            try h.store.relabelBox(draft, matched: false, context: h.command())
        }
        #expect(try h.store.pendingEnvelopes().count == before.count)
        let saved = try h.store.relabelBox(draft, matched: true, context: h.command())
        let updated = try h.board
        #expect(saved.number == 8 && saved.id == a && saved.captureIds == [image])
        #expect(saved.itemIds == [bowl.id] && saved.fragile && saved.contentsSummary == "Kitchen")
        #expect(saved.custodyByPoint == first.boxes.first { $0.id == a }?.custodyByPoint)
        #expect(try h.store.box(id: b)?.number == 7)
        #expect(try h.store.pendingEnvelopes().count == before.count + 1)
        #expect(updated.openIncidents.map(\.id) == first.openIncidents.map(\.id))
        #expect(updated.issues == first.issues && updated.observations == first.observations)
        #expect(updated.charges == first.charges && updated.releases == first.releases)
        #expect(updated.stickers == first.stickers && updated.offers == first.offers)
        let lookup = BoxFinder(updated)
        #expect(lookup.scanned(BoxQRCode.encode(boxId: a)) == .recognized(boxId: a))
        #expect(lookup.find("bowl").items.first?.links.first?.number == 8)
        #expect(lookup.box(a)?.location.ambiguous == false)
        #expect(lookup.cargo.boxCount.damaged == 1 && lookup.cargo.itemCount.unchecked == 1)
        guard case .match(_, let row) = StickerIndex(updated).lookup("B-073") else {
            Issue.record("The sticker must follow the box")
            return
        }
        #expect(row.id.id == a)
        for old in [draft, also] {
            #expect(throws: BoxLabelError.stale) {
                try h.store.relabelBox(old, matched: true, context: h.command())
            }
        }
    }

    @Test func lateChangesNeverReserveARandomNumberOrOverwriteOtherWork() throws {
        for change in 0..<5 {
            let h = try SeattleTestMove(HouseholdStore())
            let id = try carton(h, 7)
            try carton(h, 7)
            let draft = try BoxRelabel(on: h.board, boxID: id)
            switch change {
            case 0: try carton(h, 8)
            case 1: try carton(h, 7)
            case 2:
                _ = try h.store.correctBox(
                    householdId: h.householdID, boxId: id, field: .contentsSummary,
                    value: "Glass", previousValue: "Kitchen", context: h.command())
            case 3:
                try h.store.append([BoxCommands.deleteBox(householdId: h.householdID, boxId: id, context: h.command())])
            default:
                try h.act(.stage(.pickup))
            }
            let log = try h.store.pendingEnvelopes().map(\.id)
            let boxes = try h.board.boxes
            #expect(throws: BoxLabelError.stale) {
                try h.store.relabelBox(draft, matched: true, context: h.command())
            }
            #expect(try h.store.pendingEnvelopes().map(\.id) == log)
            #expect(try h.board.boxes == boxes)
        }
    }

    @Test func offlineCorrectionsCanCreateANewCollisionTheyCannotMergeTheBoxes() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let a = try carton(h, 7)
        let b = try carton(h, 7)
        let old = try h.store.pendingEnvelopes()
        let other = try HouseholdStore()
        try other.append(old)
        let first = try BoxRelabel(on: h.board, boxID: a)
        let second = try BoxRelabel(on: #require(try other.moveBoard(id: h.moveID)), boxID: b)
        _ = try h.store.relabelBox(first, matched: true, context: h.command())
        _ = try other.relabelBox(second, matched: true, context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        let left = try h.store.pendingEnvelopes()
        let right = try other.pendingEnvelopes()
        try h.store.append(right)
        try other.append(left)
        let third = try HouseholdStore()
        try third.append(Array((left + right).reversed()))
        for db in [h.store, other, third] {
            let b = try #require(try db.moveBoard(id: h.moveID))
            #expect(b.boxes.map(\.number) == [8, 8])
            #expect(BoxFinder(b).toReview == 2)
            #expect(try BoxRelabel(on: b, boxID: a).replacement == 9)
        }
    }

    @Test func anExtraCartonBlocksQuickReceivingAndInspectionButLeavesAPathToReportLoss() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Bowl")
        let bowl = try #require(try h.board.items.first)
        let id = try carton(h, 2, items: [bowl.id])
        try h.act(.stage(.delivery))
        let start = try h.board
        let before = try BoxInspection(start, boxID: id)
        func manual(_ state: MoveBoard) throws -> ConditionEdit {
            let row = try #require(Reconciliation(state).lines.first { $0.id == id })
            return ConditionEdit(ConditionReview(row, on: state))
        }
        var quick = try manual(start)
        #expect(quick.review.quickAction == .received)
        quick.select(.received)
        try carton(h, 2)
        #expect(throws: CountError.stale) { try h.store.saveObservation(quick, context: h.command()) }
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(before, checked: [bowl.id], context: h.command())
        }
        let now = try h.board
        let conflict = try BoxInspection(now, boxID: id)
        #expect(conflict.eligible.isEmpty && conflict.collision?.count == 2)
        #expect(throws: InspectionError.invalid) {
            try h.store.saveInspection(conflict, checked: [bowl.id], context: h.command())
        }
        var loss = try manual(now)
        loss.select(.missing)
        #expect(loss.review.quickAction == nil)
        #expect(throws: BoxLabelError.confirm) { try h.store.saveObservation(loss, context: h.command()) }
        #expect(try h.board.observations.isEmpty)
        loss.matchedCarton = true
        try h.store.saveObservation(loss, context: h.command())
        let after = try h.board
        #expect(after.openIncidents.count == 1 && after.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        #expect(Reconciliation(after).boxCount.missing == 1 && Reconciliation(after).itemCount.unchecked == 1)
    }

    @Test func allocateALabelForTheRoomCheckedByTheResidentAndRecheckThePackingPreview() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Mug\nSmall book")
        try carton(h, 9999)
        let board = try h.board
        let room = try #require(board.rooms.first)
        let labels = BoxLabelPlan(board)
        let plan = BoxPlanner(board)
        #expect(!plan.cartons.isEmpty && labels.numbers(plan)?.first == 1)
        let other = try SeattleTestMove(HouseholdStore())
        let foreign = try #require(try other.board.rooms.first)
        #expect(throws: BoxLabelError.stale) {
            try h.store.createBox(moveID: h.moveID, room: foreign, contents: nil, fragile: false, context: h.command())
        }
        #expect(throws: MoveInputError.access) {
            try h.store.createBox(
                moveID: h.moveID, room: room, contents: "gate code: 4521", fragile: false, context: h.command())
        }
        let added = try h.store.createBox(
            moveID: h.moveID, room: room, contents: nil, fragile: false, context: h.command())
        #expect(added.number == 1)
        let prior = try h.store.pendingEnvelopes().count
        #expect(throws: BoxLabelError.stale) {
            try h.store.saveBoxPlan(plan, labels: labels, reviewed: true, context: h.command())
        }
        #expect(try h.store.pendingEnvelopes().count == prior)
        let refreshed = try BoxLabelPlan(h.board)
        let expected = try #require(refreshed.numbers(plan))
        try h.store.saveBoxPlan(plan, labels: refreshed, reviewed: true, context: h.command())
        let final = try h.board
        #expect(final.boxes.map(\.number) == [1] + expected + [9999])
        #expect(final.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        #expect(final.boxes.flatMap(\.itemIds).count == plan.cartons.flatMap(\.contents).count)
        #expect(throws: BoxLabelError.stale) {
            try h.store.saveBoxPlan(plan, labels: refreshed, reviewed: true, context: h.command())
        }
    }
}
