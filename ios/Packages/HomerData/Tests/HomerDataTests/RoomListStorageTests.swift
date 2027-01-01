import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct RoomListStorageTests {
    @Test func reviewThenPartialReceiptAndReverseReplay() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp")
        try h.act(.money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "New rate"))
        try h.act(.task("supplies", done: true))
        let base = try h.board
        let input = RoomList.sample + "\nkitchen,LAMP,1,,move,item\nKitchen,Do not keep,3,,sell,item"
        var review = try RoomListReview(RoomList.parse(input), on: base)
        #expect(review.summary.rooms == 3 && review.summary.newRooms == 2)
        #expect(review.summary.duplicates == [5] && review.summary.alreadyListed == [5])
        #expect(review.summary.pieces == 7 && review.summary.boxes == 1 && review.summary.excluded == 4)
        #expect(review.summary.roomNames[5] == "Kitchen")
        #expect(throws: RoomListError(.approval)) { try h.store.saveRoomList(review, context: h.command()) }
        review.confirmCounts(true)
        #expect(throws: RoomListError(.duplicate)) { try h.store.saveRoomList(review, context: h.command()) }
        review.confirmDuplicates(true)
        #expect(review.ready)
        try review.include(6, false)
        #expect(!review.ready && !review.checked && !review.keepDuplicates)
        review.confirmCounts(true)
        review.confirmDuplicates(true)
        let cmd = h.command()
        let draft = try review.events(on: base, context: cmd)
        #expect(Set(draft.map(\.id)).count == draft.count)
        #expect(Set(draft.map(\.hlc)).count == draft.count)
        #expect(
            draft.allSatisfy {
                $0.provenance.contains { $0.extractor.task == "room_list" && $0.source.locator?.quote == nil }
            })
        let repeated = try review.events(on: base, context: cmd)
        #expect(repeated.map(\.id) == draft.map(\.id))
        try h.store.saveRoomList(review, context: cmd)
        #expect(throws: RoomListError(.stale)) { try h.store.saveRoomList(review, context: cmd) }
        let board = try h.board
        #expect(board.charges == base.charges && board.done == base.done)
        #expect(board.items.count == 4 && board.rooms.count == 3 && board.boxes.count == 1)
        #expect(board.items.filter { $0.roomId == h.roomID }.count == 2)
        let box = try #require(board.boxes.first)
        #expect(box.fragile && box.contentsSummary == "Plates" && box.itemIds.isEmpty && box.custodyByPoint.isEmpty)
        #expect(board.items.first { $0.label == "Bed" }?.disposition == .donate)
        #expect(board.moving.allSatisfy { $0.label != "Bed" })
        let chairs = try #require(board.items.first { $0.label == "Chair" })
        #expect(chairs.quantity == 6 && !chairs.quantityIsEstimate)
        #expect(chairs.volumeRange.lowCuFt == 30 && chairs.volumeRange.highCuFt == 108)
        #expect(chairs.volumeRange.method == "packed_size_v1" && chairs.volumeRange.confidence == 0.3)
        let truck = Reconciliation(board)
        #expect(truck.itemCount.total == 8 && truck.boxCount.total == 1 && truck.loaded == 0)
        let all = String(decoding: try HomerJSON.encoder.encode(h.store.pendingEnvelopes()), as: UTF8.self)
        #expect(
            !all.contains("Do not keep") && !all.contains("Item,Quantity") && all.contains("Reviewed list · line 2"))
        try h.act(
            .condition(
                chairs.id, .item, .countedPickup, detail: nil, capture: nil,
                tally: .init(expected: 6, present: 6, damaged: 0, missing: 0)))
        try h.act(
            .condition(
                chairs.id, .item, .countedDelivery, detail: "Short shipment", capture: nil,
                tally: .init(expected: 6, present: 4, damaged: 1, missing: 1)))
        let second = try HouseholdStore()
        try second.append(h.store.pendingEnvelopes().reversed())
        let copy = try #require(try second.moveBoard(id: h.moveID))
        #expect(copy.items == board.items && copy.rooms == board.rooms && copy.boxes == board.boxes)
        let count = Reconciliation(copy).itemCount
        #expect(count.received == 4 && count.total == 8 && count.loaded == 6)
        #expect(count.damaged == 1 && count.missing == 1 && count.unchecked == 3)
    }

    @Test func noPartialRoomsOnFailureAndFreshRosterRequired() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("list.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let start = try h.board
        let events = try h.store.eventCount()
        var review = try RoomListReview(RoomList.parse(RoomList.sample), on: start)
        review.confirmCounts(true)
        let db = try DatabaseQueue(path: path)
        try db.write {
            try $0.execute(
                sql: """
                    CREATE TRIGGER failBox BEFORE INSERT ON events WHEN NEW.type='box.added'
                    BEGIN SELECT RAISE(ABORT,'Out of room'); END
                    """)
        }
        #expect(throws: DatabaseError.self) { try h.store.saveRoomList(review, context: h.command()) }
        #expect(try h.store.eventCount() == events)
        let after = try h.board
        #expect(after.rooms == start.rooms && after.items.isEmpty && after.boxes.isEmpty)
        try db.write { try $0.execute(sql: "DROP TRIGGER failBox") }
        try h.add("Plate")
        #expect(throws: RoomListError(.stale)) { try h.store.saveRoomList(review, context: h.command()) }
        var retry = try RoomListReview(review.rows, on: h.board)
        retry.confirmCounts(true)
        try h.store.saveRoomList(retry, context: h.command())
        let copy = try HouseholdStore(path: path)
        let reopened = try #require(try copy.moveBoard(id: h.moveID))
        #expect(reopened.items.count == 3 && reopened.boxes.count == 1 && reopened.rooms.count == 3)
    }

    @Test func anActualMultiRoomListWith247IndividualPiecesAnd21EmptyCartons() throws {
        let h = try SeattleTestMove(HouseholdStore())
        var text = ["Room,Item,Quantity,Type,Plan"]
        for i in 1...201 { text.append("Room \(i%8),Book \(i),1,Item,Move") }
        text += [
            "Dining,Chairs,6,Item,Move", "Hall,Lamps,12,Item,Move",
            "Study,Prints,24,Item,Move", "Den,Stools,4,Item,Move",
        ]
        for i in 1...21 { text.append("Room \(i%8),Unpacked supplies \(i),1,Box,Move") }
        text.append("Kitchen,Table,1,Item,Donate")
        let source = text.joined(separator: "\n")
        var review = try RoomListReview(RoomList.parse(source), on: h.board)
        #expect(review.summary.pieces == 247 && review.summary.excluded == 1 && review.summary.boxes == 21)
        review.confirmCounts(true)
        try h.store.saveRoomList(review, context: h.command())
        let result = try h.board
        #expect(result.moving.count == 205 && result.items.count == 206 && result.boxes.count == 21)
        let counts = Reconciliation(result)
        #expect(counts.itemCount.total == 247 && counts.itemCount.unchecked == 247)
        #expect(counts.boxCount.total == 21 && counts.boxCount.unchecked == 21)
        #expect(result.boxes.allSatisfy { $0.custodyByPoint.isEmpty && $0.itemIds.isEmpty })
        #expect(result.boxes.map(\.number) == Array(1...21))
    }

    @Test func correctingAnOversizeGroupDoesNotInventAMeasurement() throws {
        let h = try SeattleTestMove(HouseholdStore())
        var review = try RoomListReview(RoomList.parse("Garage:\n500 x Refrigerator\nTool box"), on: h.board)
        #expect(review.summary.needsSizing == [2])
        review.confirmCounts(true)
        try h.store.saveRoomList(review, context: h.command())
        let board = try h.board
        let line = try #require(board.items.first { $0.label == "Refrigerator" })
        #expect(line.needsSizing && line.quantity == 500)
        #expect(board.transportSize == nil && board.boxes.isEmpty)
        #expect(board.items.first { $0.label == "Tool box" }?.category == .other)
    }
}
