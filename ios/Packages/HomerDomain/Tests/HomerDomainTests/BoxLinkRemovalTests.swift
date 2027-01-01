import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BoxLinkRemovalTests {
    let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
        dateWindow: nil, captureIntent: nil)
    let room = UUID()
    private func command() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }

    private func piece(_ label: String, _ count: Int = 1, plan: ItemDisposition = .move) -> ItemProjection {
        let line = InventoryLine(label, quantity: count)
        return .init(
            id: UUID(), householdId: move.householdId, homeId: move.originHomeId, roomId: room,
            label: label, category: .other, quantity: count, quantityIsEstimate: false, volumeRange: line.volume,
            weightRange: line.weight, dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: plan)
    }
    private func carton(_ ids: [UUID], _ note: String?, _ number: Int = 3) -> BoxProjection {
        .init(
            id: UUID(), householdId: move.householdId, homeId: move.originHomeId, roomId: room, number: number,
            contentsSummary: note, fragile: false, captureIds: [], itemIds: ids)
    }
    private func board(_ items: [ItemProjection], _ boxes: [BoxProjection]) -> MoveBoard {
        let room = RoomProjection(
            id: self.room, householdId: move.householdId, homeId: move.originHomeId, name: "Kitchen", kind: .kitchen)
        return MoveBoard(move: move, rooms: [room], items: items, boxes: boxes)
    }
    @Test func twoSimilarPiecesAndThreeLocationsRequireASelectedIdentity() throws {
        let mugs = piece("Mugs", 6)
        let spare = piece("Mugs", 6)
        let lamp = piece("Lamp")
        let kettle = piece("Kettle")
        let all = [mugs, spare, lamp, kettle]
        let first = carton([lamp.id, mugs.id, kettle.id], "Blue tape")
        let second = carton([mugs.id], "Green tape")
        let third = carton([mugs.id, spare.id], "Shelf", 4)
        let state = board(all, [third, second, first])
        #expect(throws: BoxReviewError.links) { try BoxPackingSession(board: state, boxID: first.id) }
        #expect(throws: BoxReviewError.stale) { try BoxLinkRemoval(state, boxID: first.id, itemID: spare.id) }
        var removal = try BoxLinkRemoval(state, boxID: first.id, itemID: mugs.id)
        #expect(removal.carton.location.ambiguous && removal.piece.quantity == 6)
        #expect(removal.remaining.map(\.id) == [lamp.id, kettle.id])
        #expect(removal.otherRecords.map(\.id) == [second.id, third.id])
        #expect(removal.proposed == "Blue tape")
        #expect(removal.otherRecords.compactMap(removal.otherNote) == ["Green tape", "Shelf"])
        #expect(throws: BoxLabelError.confirm) { try removal.events(on: state, context: command()) }
        removal.checked = true
        let events = try removal.events(on: state, context: command())
        #expect(events.count == 1 && events[0].streamId == first.id && events[0].actor.kind == .user)
        guard case .boxContentsRecorded(let update) = events[0].event else {
            Issue.record("Expected one membership correction")
            return
        }
        #expect(update.itemIds == [lamp.id, kettle.id] && update.captureId == nil)
        let changed = board(all, [first, second, third, carton([mugs.id], nil, 21)])
        #expect(throws: BoxReviewError.stale) { try removal.events(on: changed, context: command()) }
        removal.proposed = ""
        #expect(!removal.checked && removal.revisedNote == nil)
        removal.checked = true
        let cleared = try removal.events(on: state, context: command())
        #expect(cleared.count == 2)
        guard case .boxCorrected(let note) = cleared[1].event else {
            Issue.record("Expected an empty note")
            return
        }
        #expect(note.field == .contentsSummary && note.value.isEmpty && note.previousValue == "Blue tape")
        removal.proposed = "Spare gate code: 8842"
        removal.checked = true
        #expect(throws: MoveInputError.access) { try removal.events(on: state, context: command()) }
    }
    @Test func identicalTitlesUseTheirOwnRowsInTheReview() throws {
        let a = piece("Cup", 2)
        let b = piece("cup", 2)
        let c = piece("Cup")
        let box = carton([b.id, c.id, a.id], "Glasses")
        let state = board([a, b, c], [box])
        let choice = try BoxLinkRemoval(state, boxID: box.id, itemID: a.id)
        #expect(choice.carton.linkTitle(for: choice.piece) == "Cup × 2 · line 2 of 2")
        #expect(choice.remaining.map { choice.carton.linkTitle(for: $0) } == ["cup × 2 · line 1 of 2", "Cup"])
        #expect(choice.remainingIDs == [b.id, c.id])
    }

    @Test func generatedDescriptionsAreRecomputedOnlyWhenTheWholeOldLabelMatches() throws {
        let mugs = piece("Mug", 6)
        let cup = piece("Cup")
        func result(_ description: String?, only: Bool = false) throws -> BoxLinkRemoval {
            let box = carton(only ? [mugs.id] : [mugs.id, cup.id], description)
            return try BoxLinkRemoval(board([mugs, cup], [box]), boxID: box.id, itemID: mugs.id)
        }
        #expect(try result(nil).revisedNote == nil)
        #expect(try result("Dish pack · Mug × 6, Cup").proposed == "Dish pack · Cup")
        #expect(try result("Small · Mug × 6", only: true).proposed.isEmpty)
        #expect(try result("6 × Mug, Cup").proposed == "Cup")
        #expect(try result("6 × Mug, Cup, with towels").proposed == "Cup, with towels")
        #expect(try result("6 × Mug, with towels", only: true).proposed == "with towels")
        #expect(try result("Mug? Cup on top").proposed == "Mug? Cup on top")
        #expect(try result("6 × Mug, Cupboard").proposed == "6 × Mug, Cupboard")
        let only = try result(nil, only: true)
        #expect(only.remainingIDs.isEmpty && only.otherRecords.isEmpty)
    }

    @Test func oldOrMissingLinksNeverDisappearThroughAWholeBoxReview() throws {
        let spare = piece("Getting donated", plan: .donate)
        for target in [carton([spare.id], nil), carton([UUID()], nil), carton([spare.id, spare.id], nil)] {
            let current = board([spare], [target])
            #expect(throws: BoxReviewError.links) { try BoxPackingSession(board: current, boxID: target.id) }
        }
        let phantom = carton([UUID(), spare.id], nil)
        #expect(throws: BoxReviewError.stale) {
            try BoxLinkRemoval(board([spare], [phantom]), boxID: phantom.id, itemID: spare.id)
        }
        let target = carton([spare.id], nil)
        let only = board([spare], [target])
        var manual = try BoxLinkRemoval(only, boxID: target.id, itemID: spare.id)
        manual.checked = true
        #expect(try manual.events(on: only, context: command()).count == 1)
    }

    @Test func repeatedNumbersRemainEditableByHandAndCannotBeSentAsOneCameraTarget() throws {
        let row = piece("Peeler")
        let a = carton([row.id], "Peeler")
        let b = carton([], nil)
        let plain = board([row], [a])
        let before = try BoxPackingSession(board: plain, boxID: a.id)
        let current = board([row], [a, b])
        #expect(throws: BoxReviewError.stale) { try before.validate(current) }
        let disputed = try BoxPackingSession(board: current, boxID: a.id)
        #expect(!disputed.canRequest && disputed.collision?.count == 2)
        #expect(throws: BoxLabelError.confirm) { try disputed.request(frames: []) }
        var choice = disputed.startReview()
        choice.itemIDs = [row.id]
        #expect(throws: BoxLabelError.confirm) {
            try disputed.confirm(choice, on: current, reviewedWarnings: true, context: command())
        }
        choice.matchedCarton = true
        let changes = try disputed.confirm(choice, on: current, reviewedWarnings: true, context: command())
        #expect(changes.count == 1 && changes.first?.streamId == a.id)
    }
}
