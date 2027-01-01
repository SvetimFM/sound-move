import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct InventoryProgressTests {
    let house = SpaceHome()

    @Test func B3070TwoRoomsWithTheSameNameDoNotShareItems() throws {
        let den = house.item("Lamp", 2, 3)
        let bed = house.item("Chair", 5, 7, room: house.bedroom)
        let review = InventoryProgress(house.board([den, bed]))
        #expect(review.rooms.map(\.id) == house.board([]).rooms.map(\.id))
        let rooms = review.rooms.filter { $0.place.name == "Front" }
        #expect(rooms.count == 2)
        #expect(rooms.first?.title.contains("1 of 2") == true && rooms.last?.title.contains("2 of 2") == true)
        #expect(rooms.first { $0.id == house.living }?.title.hasSuffix("(Living)") == true)
        #expect(rooms.first { $0.id == house.bedroom }?.title.hasSuffix("(Bedroom)") == true)
        #expect(rooms.first { $0.id == house.living }?.items == [den])
        #expect(rooms.first { $0.id == house.bedroom }?.items == [bed])
        #expect(rooms.allSatisfy { $0.disclosure == "1 inventory line" })
        #expect(review.coverage == "Entries in 2 of 3 rooms")
        #expect(review.rooms.last?.title == "Garage" && review.rooms.last?.counts == nil)
        #expect(review.counts == "2 pieces included")
    }

    @Test func B3071CountsArePiecesAndNotLinesBoxLabelsOrSuggestions() {
        let lamps = house.item("Lamps", 2, 6, count: 4)
        let chair = house.item("Chair", 3, 8, count: 1, plan: .move)
        let sofa = house.item("Sofa", 20, 31, room: house.garage, plan: .donate)
        let board = house.board([lamps, chair, sofa], boxes: [house.box(1, [lamps]), house.box(2, [])])
        let progress = InventoryProgress(board)
        #expect(progress.title == board.transportSize)
        #expect(progress.detail.contains("undecided"))
        #expect(progress.counts == "5 pieces included · 1 piece set aside")
        #expect(progress.coverage == "Entries in 2 of 3 rooms")
        let room = progress.rooms.first { $0.id == house.living }
        #expect(room?.counts == "5 pieces included" && room?.disclosure == "2 inventory lines")
        #expect(progress.rooms.first { $0.id == house.garage }?.counts == "1 piece set aside")
        #expect(InventoryProgress.line(lamps) == "4 × Lamps")
    }

    @Test func B3072KeepApproximationWithTheRightGroupAndOmitStaleSize() {
        let dishes = house.item("Dishes", 2, 4, count: 7, rangeCount: 6, approximate: true)
        let lamp = house.item("Lamp", 1, 2, plan: .sell)
        let board = house.board([dishes, lamp])
        let progress = InventoryProgress(board)
        #expect(board.transportSize == nil)
        #expect(progress.title == "Check sizes for a total")
        #expect(progress.counts == "About 7 pieces included · 1 piece set aside")
        #expect(InventoryProgress.line(dishes) == "About 7 × Dishes")
        let one = house.item("Chair", 4, 5, approximate: true, plan: .storage)
        let both = InventoryProgress(house.board([lamp, one]))
        #expect(both.counts == "About 2 pieces set aside")
        #expect(both.title == "All listed items are set aside")
    }

    @Test func B3073NoClaimsAboutUnlistedRoomsOrMissingRoomRecords() {
        let empty = InventoryProgress(house.board([]))
        #expect(empty.startsWithList && empty.title == "Start with your list")
        #expect(empty.counts == nil && empty.coverage == nil)
        let boxes = InventoryProgress(house.board([], boxes: [house.box(1, [])]))
        #expect(!boxes.startsWithList && boxes.counts == nil)
        let stray = InventoryProgress(house.board([house.item("Orphan", 1, 2, room: UUID())]))
        #expect(stray.coverage?.contains("no matching room") == true)
        #expect(stray.rooms.allSatisfy { $0.items.isEmpty && $0.counts == nil })
    }
}
