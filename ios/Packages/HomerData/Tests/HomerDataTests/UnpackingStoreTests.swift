import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct UnpackingStoreTests {
    private func carton(_ h: SeattleTestMove, _ number: Int, _ ids: [UUID]) throws -> UUID {
        let pair = try BoxCommands.addBox(
            householdId: h.householdID,
            homeId: h.board.move.originHomeId, roomId: h.roomID, number: number,
            contentsSummary: "First night", fragile: false, captureIds: [], itemIds: ids, context: h.command())
        let (box, add) = pair
        try h.store.append([add])
        return box
    }

    @Test func theRoomAndManifestHaveSeparateSearchTermsAndTheCartonLeavesItsContentsOpen() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Kettle\n6 x Cups")
        let all = try h.board.items
        let kettle = try #require(all.first { $0.label == "Kettle" }?.id)
        let cups = try #require(all.first { $0.quantity == 6 }?.id)
        let box = try carton(h, 2, [kettle, cups])
        try h.act(.stage(.delivery))
        try h.act(.condition(box, .box, .received, detail: "Private margin", capture: nil))
        let before = try h.board
        let size = try h.store.eventCount()
        let unpack = UnpackingIndex(before)
        let result = try #require(unpack.find("kitchen kettle").rows.first)
        #expect(unpack.find().rows.map(\.subjectID).first == box)
        #expect(unpack.summary == "7 pieces unchecked")
        #expect(result.links.first?.title == "Box 2" && result.contents?.id == box)
        #expect(before.settledRooms(matching: "kettle").isEmpty)
        #expect(before.settledRooms(matching: "Box 02").flatMap(\.boxes).map(\.id) == [box])
        let contents = try unpack.inspect(result, on: before)
        #expect(contents.eligible.count == 2)
        #expect(try h.store.eventCount() == size)
        try h.store.saveInspection(contents, checked: [kettle], context: h.command())
        func card(_ name: String) throws {
            try h.act(
                .homeItem(
                    .init(
                        type: "move.home_item_recorded", moveId: h.moveID, itemId: kettle, roomLabel: name,
                        manufacturer: "Example", model: "Maker-12", serial: "001234567", purchasedOn: nil, paid: nil,
                        receipt: "Private basket",
                        warrantyEndsOn: nil, careOn: nil, careNote: nil)))
        }
        try card("Former room")
        try card("Café counter")
        try h.act(.stage(.closed))
        let today = try h.board
        let here = UnpackingIndex(today)
        let rooms = HomeRoomIndex(today)
        #expect(here.items.received == 1 && here.boxes.received == 1 && here.items.unchecked == 6)
        #expect(here.find("Kettle").showAll)
        for query in ["Café kettle", "kitchen kettle", "CAFE counter"] {
            #expect(here.find(query, filter: .all).rows.map(\.subjectID) == [kettle])
            #expect(rooms.matching(query).flatMap(\.items).map(\.id) == [kettle])
        }
        for query in ["001234567", "Maker-12", "Example"] {
            #expect(here.find(query, filter: .all).rows.isEmpty)
            #expect(rooms.matching(query).flatMap(\.items).map(\.id) == [kettle])
        }
        for privateTerm in ["Private margin", "Private basket", "Former room", "Seattle", "00123"] {
            #expect(here.find(privateTerm, filter: .all).rows.isEmpty)
            #expect(rooms.matching(privateTerm).isEmpty)
        }
        let own = try #require(here.find("Kettle", filter: .all).rows.first)
        var correction = ConditionEdit(try here.review(own, on: today))
        correction.select(.unchecked)
        correction.detail = "Count again"
        try h.store.saveObservation(correction, context: h.command())
        let changed = try h.board
        #expect(changed.stage == .closed && changed.boxes == before.boxes)
        #expect(changed.settledRooms.flatMap(\.items).isEmpty)
        #expect(NextMoveReview(changed).lines.isEmpty)
        let current = UnpackingIndex(changed)
        #expect(current.find("counter", filter: .all).rows.isEmpty)
        #expect(current.find("Kettle").rows.map(\.subjectID) == [kettle])
        #expect(changed.settledRooms(matching: "001234567").isEmpty)
        #expect(HomeOverview(changed, today: .civil(Date())).privateReviews.map(\.id) == [kettle])
        let remaining = try current.inspect(try #require(current.find("Box 2").rows.first), on: changed)
        #expect(remaining.eligible.map(\.id) == [cups])
        #expect(throws: CountError.stale) { try here.review(own, on: changed) }
    }

    @Test func aStickerOnAnotherDeviceCannotRedirectASaveOrAContentsCheck() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Kettle\nNight light")
        let first = try h.board.items[0].id
        let second = try h.board.items[1].id
        let box = try carton(h, 2, [first])
        try h.act(.stage(.delivery))
        try h.act(.condition(box, .box, .received, detail: nil, capture: nil))
        let original = try h.board
        let assignments = StickerIndex(original)
        func tag(_ id: UUID, _ ctx: CommandContext) throws -> EventEnvelope {
            var mark = StickerReview(try #require(assignments.lines.first { $0.id.id == id }), index: assignments)
            mark.text = "B-002"
            mark.checked = true
            return try original.record(.stickers(mark), context: ctx)
        }
        let a = try tag(first, h.command())
        let b = try tag(second, .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        try h.store.appendNative([a])
        let board = try h.board
        let start = UnpackingIndex(board)
        let row = try #require(start.find("B 002", sticker: true).rows.first)
        #expect(row.subjectID == first)
        #expect(start.find("B-002", filter: .all).rows.isEmpty)
        #expect(start.find("2", filter: .all).rows.map(\.subjectID) == [box])
        let contents = try start.inspect(row, on: board)
        var intact = ConditionEdit(try start.review(row, on: board))
        intact.select(.received)
        try h.store.append([b])
        let fork = try h.board
        let lookup = UnpackingIndex(fork).find("B002", filter: .all, sticker: true)
        #expect(lookup.rows.isEmpty && lookup.message?.contains("needs review") == true)
        #expect(throws: CountError.stale) { try start.review(row, on: fork) }
        #expect(throws: CountError.stale) { try h.store.saveObservation(intact, context: h.command()) }
        #expect(throws: InspectionError.stale) {
            try h.store.saveInspection(contents, checked: [first], context: h.command())
        }
        let after = try h.board
        #expect(after.observations.map(\.id) == original.observations.map(\.id))
        let all = try h.store.allEnvelopes(householdId: h.householdID)
        let peer = try HouseholdStore()
        try peer.append(Array(all.reversed()) + all)
        let copy = try #require(try peer.moveBoard(id: h.moveID))
        #expect(UnpackingIndex(copy).find("B002", filter: .all, sticker: true).message == lookup.message)
        #expect(UnpackingIndex(copy).items.unchecked == 2)
    }
}
