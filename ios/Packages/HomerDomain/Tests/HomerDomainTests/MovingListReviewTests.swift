import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct MovingListReviewTests {
    let household = UUID(), origin = UUID(), destination = UUID(), trip = UUID()
    let a = UUID(), b = UUID(), other = UUID()
    func item(
        id: UUID = UUID(), _ room: UUID, _ n: Int = 1, _ value: ItemDisposition = .undecided,
        uncertain: Bool = false, stale: Bool = false, valuable: Bool = false
    ) -> ItemProjection {
        let ref = InventoryLine("Chair", quantity: n, size: .chair)
        return .init(
            id: id, householdId: household, homeId: origin, roomId: room, label: "Chair", category: .furniture,
            quantity: n, quantityIsEstimate: uncertain, volumeRange: ref.volume, weightRange: ref.weight,
            dimensionRange: nil, fragile: valuable, disassemblyNotes: nil, disposition: value,
            rangeQuantity: stale ? n + 1 : n, highValue: valuable)
    }
    func board(_ items: [ItemProjection], id: UUID? = nil) -> MoveBoard {
        let move = MoveProjection(
            id: id ?? trip, householdId: household, originHomeId: origin, destinationHomeId: destination,
            dateWindow: nil, captureIntent: .haveInventory)
        let rooms = [a, b].map {
            RoomProjection(id: $0, householdId: household, homeId: origin, name: "Bedroom", kind: .bedroom)
        }
        return .init(move: move, rooms: rooms, items: items)
    }
    func context() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }

    @Test func onlyReadyUndecidedItemsAreSelectableEvenWithIdenticalNames() throws {
        let one = item(a, 6, valuable: true)
        let two = item(b, 4)
        let three = item(a)
        let others = [
            item(a, 2, .move), item(b, 3, .sell), item(b, 5, .donate), item(a, 10, .storage), item(b, 1, .discard),
        ]
        let check = [
            item(b, 4, uncertain: true), item(a, 3, stale: true), item(b, 4, .move, uncertain: true), item(other),
        ]
        let all = board([one, two, three] + others + check)
        var draft = MovingListReview(all)
        #expect(draft.ready.lines == 3 && draft.ready.pieces == 11)
        #expect(draft.setAside == 4 && draft.alreadyMoving == 2)
        #expect(draft.selected.isEmpty && !draft.allSelected)
        #expect(draft.checkFirst.count == 4)
        #expect(draft.rooms.map(\.title) == ["Bedroom · 1 of 2", "Bedroom · 2 of 2"])
        for row in others + check { draft.include(true, item: row.id) }
        draft.include(true, room: other)
        #expect(throws: MovingListError.empty) { try draft.commands(on: all, context: context()) }
        let room = try #require(draft.rooms.first { $0.id == a })
        #expect(room.count.pieces == 7)
        #expect(room.rows.first { $0.id == one.id }?.note == "Fragile · Valuable")
        draft.include(true, room: a)
        #expect(draft.inRoom(room) == 2 && draft.includesAll(room))
        draft.include(false, item: three.id)
        #expect(draft.selectedCount.text == "6 pieces on 1 line" && !draft.includesAll(room))
        draft.includeAll(true)
        #expect(draft.selectedRange == InventoryBand([one, two, three]))
        #expect(draft.allSelected && draft.remaining == 0)
        draft.include(false, room: b)
        #expect(draft.selected == [one.id, three.id] && draft.remaining == 1)
        let cmd = context()
        let changes = try draft.commands(on: all, context: cmd)
        let retry = try draft.commands(on: all, context: cmd)
        #expect(changes.map(\.id) == retry.map(\.id) && Set(changes.map(\.id)).count == 2)
        #expect(Set(changes.map(\.streamId)) == draft.selected)
        for event in changes {
            guard case .itemDispositionSet(let choice) = event.event else {
                Issue.record("Wrong event")
                continue
            }
            #expect(choice.disposition == .move && event.streamType == .item && choice.itemId == event.streamId)
            #expect(event.actor.kind == .user && event.provenance.first?.source.kind == .userInput)
            let text = String(decoding: try HomerJSON.encoder.encode(event), as: UTF8.self)
            #expect(!text.contains("Chair") && !text.contains("Bedroom") && !text.contains("Valuable"))
        }
        draft.includeAll(false)
        #expect(draft.selectedCount.lines == 0 && draft.selectedRange == nil)
    }
    @Test func anEditReopensThatLineAndNoNewSelectionCanRideAlong() throws {
        let one = item(a)
        let two = item(b, 2)
        let before = board([one, two])
        var draft = MovingListReview(before)
        draft.includeAll(true)
        let after = board([one, item(id: two.id, b, 4), item(a)])
        #expect(throws: MovingListError.changed) { try draft.commands(on: after, context: context()) }
        let fresh = draft.refreshing(after)
        #expect(fresh.selected == [one.id] && fresh.remaining == 2)
        let separate = board([one, two], id: UUID())
        #expect(throws: MovingListError.changed) { try draft.commands(on: separate, context: context()) }
        #expect(draft.refreshing(separate).selected.isEmpty)
        #expect(!MovingListReview(board([])).hasWork)
        #expect(!MovingListReview(board([item(a, 3, .donate)])).hasWork)
    }

    @Test func allSubsetsAndUndoAreOneHumanEventPerSelectedLine() throws {
        let records = (1...7).map { item($0 % 2 == 0 ? a : b, $0) }
        let all = board(records)
        for mask in 1..<128 {
            var draft = MovingListReview(all)
            let ids = Set(records.indices.filter { mask & (1 << $0) != 0 }.map { records[$0].id })
            for id in ids { draft.include(true, item: id) }
            let events = try draft.commands(on: all, context: context())
            #expect(Set(events.map(\.streamId)) == ids)
            let changed = board(records.map { ids.contains($0.id) ? item(id: $0.id, $0.roomId, $0.quantity, .move) : $0 })
            let inverse = try draft.reverse(on: changed, context: context())
            #expect(Set(inverse.map(\.streamId)) == ids)
            #expect(
                inverse.allSatisfy {
                    if case .itemDispositionSet(let c) = $0.event { c.disposition == .undecided } else { false }
                })
        }
    }
}
