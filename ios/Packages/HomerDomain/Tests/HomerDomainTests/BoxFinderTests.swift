import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BoxFinderTests {
    private struct Examples: Decodable {
        struct Row: Decodable {
            let type, label, room: String
            let number: Int
            let fragile: Bool
        }
        struct Check: Decodable {
            let text: String
            let expected: [Int]
        }
        let rows: [Row]
        let cases: [Check]
    }
    let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
        dateWindow: nil, captureIntent: nil)
    let room = UUID()
    private func here(_ name: String, id: UUID? = nil) -> RoomProjection {
        .init(id: id ?? room, householdId: move.householdId, homeId: move.originHomeId, name: name, kind: .kitchen)
    }
    private func piece(
        _ name: String, roomID: UUID? = nil, id: UUID = UUID(), count: Int = 1,
        fragile: Bool = false, plan: ItemDisposition = .move
    ) -> ItemProjection {
        let line = InventoryLine(name, quantity: count)
        return .init(
            id: id, householdId: move.householdId, homeId: move.originHomeId,
            roomId: roomID ?? room, label: name, category: .other, quantity: count,
            quantityIsEstimate: false, volumeRange: line.volume, weightRange: line.weight,
            dimensionRange: nil, fragile: fragile, disassemblyNotes: nil, disposition: plan)
    }
    private func carton(
        _ n: Int, _ note: String? = nil, _ pieces: [UUID] = [], id: UUID = UUID(),
        roomID: UUID? = nil, delivered: Bool = false, household: UUID? = nil
    ) -> BoxProjection {
        var checks = [BoxCustodyPoint: BoxCustodyRecord]()
        if delivered {
            checks[.packed] = .init(occurredAt: Date(timeIntervalSince1970: 1_800_000_000), who: .me)
            checks[.delivered] = .init(occurredAt: Date(timeIntervalSince1970: 1_800_000_030), who: .crew)
        }
        return .init(
            id: id, householdId: household ?? move.householdId, homeId: move.originHomeId,
            roomId: roomID ?? room, number: n, contentsSummary: note, fragile: false, captureIds: [],
            itemIds: pieces, custodyByPoint: checks)
    }
    private func guideRows(_ fixtures: Examples) -> (MoveBoard, [UUID: Int]) {
        var rooms = [String: RoomProjection]()
        var items = [ItemProjection]()
        var boxes = [BoxProjection]()
        var tags = [UUID: Int]()
        for row in fixtures.rows {
            let room = rooms[row.room] ?? here(row.room, id: UUID())
            rooms[row.room] = room
            let id = UUID()
            tags[id] = row.number
            if row.type == "box" {
                boxes.append(carton(row.number, row.label, id: id, roomID: room.id))
            } else {
                let name = "Item " + String(format: "%02d", row.number) + " · " + row.label
                items.append(piece(name, roomID: room.id, id: id, fragile: row.fragile))
            }
        }
        return (MoveBoard(move: move, rooms: Array(rooms.values), items: items, boxes: boxes), tags)
    }

    @Test func sameGuideLabelsAndRoomsFindTheSamePiecesInBothClients() throws {
        let fixtures = try VectorFixtures.decode(Examples.self, fromVector: "box-search.json")
        #expect(fixtures.cases.count >= 48)
        let (board, tags) = guideRows(fixtures)
        let lookup = BoxFinder(board)
        for c in fixtures.cases {
            let results = lookup.find(c.text)
            let ids = results.items.map(\.id) + results.boxes.map(\.id)
            let found = ids.compactMap { tags[$0] }.sorted()
            #expect(found == c.expected.sorted(), "Find \(c.text)")
            for arrival in [false, true] {
                let full = lookup.truck(c.text, arrival: arrival, pendingOnly: true)
                let basic = lookup.cargo.filtered(c.text, arrival: arrival, pendingOnly: true)
                #expect(full == basic)
                #expect(full.compactMap { tags[$0.id] }.sorted() == c.expected.sorted())
            }
        }
    }
    @Test func aRoomCanFindTheSamePrintedTagAsTheTruck() throws {
        let fixtures = try VectorFixtures.decode(Examples.self, fromVector: "box-search.json")
        let (home, tags) = guideRows(fixtures)
        let clock = HLCGenerator()
        let device = UUID()
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let arrival = try home.record(.stage(.delivery), context: context())
        let early = MoveBoard(move: move, rooms: home.rooms, items: home.items, boxes: home.boxes, events: [arrival])
        let before = HomeScreenIndex(early, today: .civil(Date()))
        #expect(before.search("").pending == 0 && before.search("").rooms.isEmpty)
        #expect(before.search("Box #0").message?.contains("tag") == true)
        #expect(before.search("Box 7").pending == 1)
        #expect(before.search("Box 7").message?.contains("No confirmed room") == true)
        #expect(before.search("Somewhere far away").pending == 0)
        let checks = try Reconciliation(home).lines.map { line in
            try home.record(.condition(line.id, line.subject, .received, detail: nil, capture: nil), context: context())
        }
        let board = MoveBoard(
            move: move, rooms: home.rooms, items: home.items, boxes: home.boxes, events: [arrival] + checks)
        let index = HomeScreenIndex(board, today: .civil(Date()))
        #expect(index.overview.delivered == home.items.count && index.overview.boxes == home.boxes.count)
        #expect(index.unpacking.unchecked == false && index.unpacking.find().showAll)
        for example in fixtures.cases {
            let matchesAtHome = index.search(example.text)
            #expect(matchesAtHome.pending == 0)
            let found = matchesAtHome.rooms
            let matches = index.unpacking.find(example.text, filter: .all).rows.compactMap { tags[$0.subjectID] }
            #expect(matches.sorted() == example.expected.sorted(), "Unpacking query \(example.text)")
            let all = found.flatMap(\.items).map(\.id) + found.flatMap(\.boxes).map(\.id)
            #expect(all.compactMap { tags[$0] }.sorted() == example.expected.sorted(), "Room query \(example.text)")
        }
    }

    @Test func aNewBoxAssignmentOrHandoffSupersedesAnItemReviewInProgress() throws {
        let kettle = piece("Kettle")
        let cartonID = UUID()
        let start = MoveBoard(move: move, items: [kettle])
        let arrival = try start.record(
            .stage(.delivery), context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        func home(_ boxes: [BoxProjection]) -> MoveBoard {
            .init(move: move, items: [kettle], boxes: boxes, events: [arrival])
        }
        let box = carton(2, "Cables", [kettle.id], id: cartonID)
        let board = home([box])
        let line = try #require(Reconciliation(board).lines.first { $0.subject == .item })
        let review = ConditionReview(line, on: board)
        try review.check(on: home([box, carton(9)]))
        for updated in [
            home([]), home([carton(2, "Cables", [], id: cartonID)]),
            home([carton(2, "Cables", [kettle.id], id: cartonID, delivered: true)]),
            home([box, carton(3, nil, [kettle.id])]), home([box, carton(2)]),
        ] {
            #expect(throws: CountError.stale) { try review.check(on: updated) }
        }
    }

    @Test func portableTagsAreExactAndDoNotChangeSubjectTypeOrImplyASticker() {
        let thing = piece("Item 07 · Laptop")
        let labeled = piece("Box 07 · Cables")
        let other = piece("Item 7 · Laptop")
        let similar = piece("Box 700 · Camera")
        let real = carton(7, "Books")
        let board = MoveBoard(
            move: move, rooms: [here("Study")], items: [thing, labeled, other, similar], boxes: [real])
        let index = TruckListIndex(board)
        let finder = index.householdTags
        for (q, ids) in [
            ("box 07", [real.id, labeled.id]), ("ítem #7", [thing.id]),
            ("7", [thing.id, real.id, labeled.id]), ("700", [similar.id]),
        ] {
            let rows = finder.truck(q, arrival: true, pendingOnly: false)
            #expect(rows == finder.cargo.filtered(q, arrival: true, pendingOnly: false))
            #expect(Set(rows.map(\.id)) == Set(ids))
        }
        #expect(finder.find("Box 7").boxes.map(\.id) == [real.id])
        #expect(finder.find("Box 7").items.map(\.id) == [labeled.id])
        #expect(finder.item(labeled.id)?.links.isEmpty == true)
        #expect(index.carrierStickers.lines.count == finder.cargo.lines.count)
        #expect(index.carrierStickers.lines.allSatisfy { $0.versions.isEmpty })
    }
    @Test func chooseAPackingBoxByItsOwnTagOrAFamiliarPiece() {
        let other = piece("Tray")
        let tagged = piece("Item 07 · Théière")
        let a = carton(7, "Books")
        let b = carton(7, "Lamps")
        let c = carton(14, nil, [other.id, tagged.id])
        let finder = BoxFinder(
            MoveBoard(move: move, rooms: [here("Cabinet")], items: [other, tagged], boxes: [a, b, c]))
        let same = finder.forPacking(PieceSearch("7"))
        #expect(same.map(\.selectionKey) == ["7.1", "7.2"])
        #expect(same.allSatisfy { $0.carton.location.ambiguous })
        #expect(Set(same.map(\.id)) == [a.id, b.id])
        for term in ["caja #07", "07", "Box 7"] { #expect(finder.forPacking(PieceSearch(term)) == same) }
        for term in ["theiere", "Cabinet théière", "ítem #7"] {
            let answer = finder.forPacking(PieceSearch(term))
            #expect(answer.map(\.selectionKey) == ["14"])
            #expect(answer.first?.linkedExample == tagged.label)
        }
        #expect(finder.forPacking(PieceSearch("#0")).isEmpty)
        #expect(finder.forPacking(PieceSearch("")).count == 3)
    }

    @Test func aSearchCanOnlyReadLinksNeverAssertWhatArrived() throws {
        let kettle = piece("Electric kettle")
        let cups = piece("Tea cups", count: 6, fragile: true)
        let kitchen = here("Kítchen")
        let first = carton(7, "Supplies", [kettle.id, cups.id], delivered: true)
        let second = carton(70, "Kettle")
        let board = MoveBoard(move: move, rooms: [kitchen], items: [kettle, cups], boxes: [first, second])
        let finder = BoxFinder(board)
        let query = finder.find("kettle Kitchen")
        #expect(query.boxes.map(\.id) == [second.id] && query.boxes.first?.pieces.isEmpty == true)
        let one = try #require(query.items.first)
        #expect(one.links.map(\.id) == [first.id] && !one.needsReview)
        #expect(one.delivery == "Not checked" && one.links.first?.packed == true)
        let seven = try #require(finder.find("07").boxes.first)
        #expect(seven.pieces.count == 2 && seven.pieces.last?.quantity == 6)
        #expect(seven.delivery == "Received" && seven.pickup == "Not checked")
        let payload = BoxQRCode.encode(boxId: first.id)
        #expect(finder.scanned(payload) == .recognized(boxId: first.id))
        #expect(finder.scanned("Box 7") == .foreignCode)
        #expect(finder.scanned(payload + " ") == .foreignCode)
        #expect(finder.truck("7", arrival: true, pendingOnly: true).isEmpty)
        #expect(finder.truck("KETTLE", arrival: true, pendingOnly: true).count == 2)
        #expect(finder.item(cups.id)?.delivery == "Not checked")
        #expect(finder.cargo.lines == Reconciliation(board).lines)
        #expect(board.entries.isEmpty && board.observations.isEmpty)
    }

    @Test func repeatedNumbersAndThreeConflictingLinksStayVisibleBehindFilters() throws {
        let plates = piece("Plates", count: 6)
        let gift = piece("Lamp", plan: .donate)
        let spare = piece("Stool")
        let a = carton(7, nil, [plates.id, gift.id, UUID()], delivered: true)
        let b = carton(7, "Books", [plates.id])
        let c = carton(70, "Spares", [plates.id])
        let foreign = carton(7, "Private", [plates.id], household: UUID())
        let board = MoveBoard(
            move: move, rooms: [here("Dining")], items: [plates, spare, gift], boxes: [c, b, a, foreign])
        let index = BoxFinder(board)
        #expect(index.find("Private").isEmpty && index.box(foreign.id) == nil)
        #expect(index.scanned(BoxQRCode.encode(boxId: foreign.id)) == .unknownBox(boxId: foreign.id))
        let results = index.find("Box 7")
        #expect(results.boxes.map(\.location.ordinal) == [1, 2])
        #expect(results.boxes.allSatisfy { $0.needsReview && $0.location.sameNumber == 2 })
        let match = try #require(index.find("dining plates", filter: .review).items.first)
        #expect(match.disputed && match.links.count == 3 && match.quantity == 6)
        let packing = index.forPacking(PieceSearch("dining plates"))
        #expect(packing.count == 3 && packing.allSatisfy { $0.carton.checkContentsFirst })
        #expect(index.forPacking(PieceSearch("private")).isEmpty)
        #expect(index.box(a.id)?.unavailable == 1)
        #expect(index.find("", filter: .review).boxes.count == 3)
        #expect(index.find("", filter: .review).items.count == 2)
        #expect(index.find("", filter: .open).items.map(\.id) == [spare.id])
        #expect(index.item(gift.id)?.needsReview == true)
        #expect(index.truck("lamp", arrival: true, pendingOnly: false).isEmpty)
        let stillOpen = index.truck("07", arrival: true, pendingOnly: true)
        #expect(stillOpen.map(\.id) == [b.id])
        #expect(index.box(b.id)?.location.ambiguous == true)
        #expect(index.box(b.id)?.pieces.first?.disputed == true)
        let check = try BoxInspection(board, boxID: b.id)
        #expect(check.eligible.isEmpty)
        let shuffled = BoxFinder(
            MoveBoard(move: move, rooms: [here("Dining")], items: [spare, gift, plates], boxes: [b, a, c]))
        #expect(shuffled.boxes == index.boxes)
    }
    @Test func anUnavailableRoomDoesNotExposeAnotherHomesItemsOrCreateLinksFromDescriptions() throws {
        let roomID = UUID()
        let otherRoom = RoomProjection(
            id: roomID, householdId: move.householdId,
            homeId: move.destinationHomeId, name: "New study", kind: .office)
        let lamp = piece("Reading lamp", roomID: roomID)
        let first = carton(9, "Reading lamp", [UUID()], roomID: roomID)
        let board = MoveBoard(move: move, rooms: [otherRoom], items: [lamp], boxes: [first])
        let finder = BoxFinder(board)
        #expect(finder.find("new study").isEmpty)
        #expect(finder.item(lamp.id)?.room == "Room unavailable")
        #expect(finder.item(lamp.id)?.links.isEmpty == true && finder.box(first.id)?.pieces.isEmpty == true)
        #expect(finder.find("Reading lamp").boxes.map(\.id) == [first.id])
        #expect(finder.find("Reading lamp").items.map(\.id) == [lamp.id])
        #expect(finder.box(first.id)?.needsReview == true)
        #expect(finder.find(String(repeating: "a", count: 121)).invalid)
        #expect(finder.find("999999").invalid)
    }
}
