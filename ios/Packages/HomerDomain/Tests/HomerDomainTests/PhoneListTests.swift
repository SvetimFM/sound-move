import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct PhoneListTests {
    let owner = UUID(), home = UUID(), destination = UUID(), first = UUID(), second = UUID(), move = UUID()

    private func line(
        _ name: String, id: UUID = UUID(), room: UUID? = nil, count: Int = 1,
        estimated: Bool = false, fragile: Bool = false, high: Bool = false,
        plan: ItemDisposition = .move
    ) -> ItemProjection {
        .init(
            id: id, householdId: owner, homeId: home, roomId: room ?? first, label: name, category: .furniture,
            quantity: count, quantityIsEstimate: estimated,
            volumeRange: .init(lowCuFt: 9, highCuFt: 15, confidence: nil, method: "ShouldStayOnPhone"),
            weightRange: .init(lowLb: 8, highLb: 25, confidence: 0.75, method: "PrivateMethod"),
            dimensionRange: nil, fragile: fragile, disassemblyNotes: "SensitiveNote", disposition: plan, highValue: high
        )
    }

    private func box(
        _ items: [ItemProjection] = [], id: UUID = UUID(), number: Int = 7,
        summary: String = "Café"
    ) -> BoxProjection {
        .init(
            id: id, householdId: owner, homeId: home, roomId: second, number: number,
            contentsSummary: summary, fragile: false, captureIds: [UUID()], itemIds: items.map(\.id),
            custodyByPoint: [.delivered: .init(occurredAt: Date(), who: .me)])
    }

    private func board(
        _ items: [ItemProjection], _ boxes: [BoxProjection] = [],
        a: String = "Comedor", b: String = "Kitchen", events: [EventEnvelope] = []
    ) -> MoveBoard {
        let address = Address(
            line1: "789 Spruce Place", line2: "Unit 84", city: "Seattle", region: "WA",
            postalCode: "98103", country: "US", latitude: 47.61, longitude: -122.33)
        return .init(
            move: .init(
                id: move, householdId: owner, originHomeId: home, destinationHomeId: destination,
                dateWindow: nil, captureIntent: nil),
            homes: [.init(id: home, householdId: owner, address: address, kind: nil)],
            rooms: [
                .init(id: first, householdId: owner, homeId: home, name: a, kind: .dining),
                .init(id: second, householdId: owner, homeId: home, name: b, kind: .kitchen),
            ],
            items: items, boxes: boxes, events: events)
    }

    @Test func B3099MovingSelectionRespectsRoomAndOmitsSetAsideAndLinkedItems() throws {
        let chair = line("Chair", count: 6)
        let donation = line("Donation", count: 2, plan: .donate)
        let stored = line("Stored", plan: .storage)
        let rejected = line("Old table", plan: .discard)
        let sale = line("Sofa", room: second, plan: .sell)
        let lamp = line("Lamp", room: second)
        let cup = line("Cup", room: second)
        let carton = box([cup])
        var file = PhoneList(board([chair, donation, stored, rejected, sale, lamp, cup], [carton]))
        #expect(!file.canReviewMovingItems)
        file.selectVisible(true)
        file.chooseRoom(first)
        file.confirm(true)
        #expect(file.approved && file.summary.aside == 4)
        file.selectMoving()
        #expect(!file.approved && file.summary.selected.map(\.id) == [chair.id])
        #expect(file.selected == [chair.id, sale.id, lamp.id, carton.id])
        #expect(throws: PhoneListError.confirmation) { try file.approvedData() }
        file.chooseRoom(nil)
        file.selectMoving()
        #expect(file.selected == [chair.id, lamp.id, carton.id])
        #expect(file.summary.loose == 7 && file.summary.cartons == 1 && file.summary.aside == 0)
        file.confirm(true)
        let rows = try PhoneListFile.read(file.approvedData())
        #expect(rows.count == 3 && rows.allSatisfy { $0.disposition == .move })
        file.selectVisible(false)
        file.selectMoving()
        #expect(file.selected == [chair.id, lamp.id, carton.id] && !file.approved)
    }

    @Test func B3100OfferTheChecklistOnlyWhenThereIsADecisionToMake() {
        let waiting = line("Dining chair", plan: .undecided)
        let count = line("Plate", count: 12, estimated: true)
        for item in [waiting, count] {
            for boxes in [[], [box([item])]] {
                let held = PhoneList(board([item], boxes))
                #expect(held.canReviewMovingItems && held.lines.isEmpty && held.held.count == 1)
            }
        }
        #expect(!PhoneList(board([])).canReviewMovingItems)
        #expect(!PhoneList(board([line("Heater", estimated: true, plan: .sell)])).canReviewMovingItems)
        #expect(!PhoneList(board([line("Chair", room: UUID(), plan: .undecided)])).canReviewMovingItems)
        #expect(!PhoneList(board([waiting, waiting])).canReviewMovingItems)
    }

    @Test func sixChairsAndCartonCountOnceWithoutTransferringHistory() throws {
        let cups = line("Mug", count: 3, fragile: true)
        let kettle = line("Kettle")
        let chairs = line("Chairs", count: 6)
        let gift = line("Bookcase", count: 2, plan: .donate)
        let carton = box([cups, kettle], summary: "HiddenManifest")
        let original = board([cups, kettle, chairs, gift], [carton], a: "Study", b: " study ")
        var list = PhoneList(original)
        #expect(list.held.isEmpty && list.lines.count == 3 && list.rooms.count == 2)
        #expect(list.summary.loose == 6 && list.summary.cartons == 1 && list.summary.aside == 0)
        #expect(list.summary.selected.allSatisfy { $0.value.room.hasPrefix("Room ") })
        #expect(list.lines.first { $0.id == carton.id }?.linkedGroups == 2)
        #expect(!list.selected.contains(cups.id) && !list.selected.contains(kettle.id))
        #expect(throws: PhoneListError.confirmation) { try list.approvedData() }
        list.confirm(true)
        let masked = String(decoding: try list.approvedData(), as: UTF8.self)
        #expect(!masked.contains("Chairs") && !masked.contains("Study") && !masked.contains("Bookcase"))
        list.names(rooms: true, items: true)
        #expect(!list.approved)
        list.selectVisible(true)
        list.confirm(true)
        let actual = try list.approvedData()
        let rows = try PhoneListFile.read(actual)
        let text = String(decoding: actual, as: UTF8.self)
        #expect(actual.count == list.summary.bytes && rows == list.summary.selected.map(\.value))
        #expect(Set(rows.map(\.room)).count == 2 && list.summary.selected.allSatisfy(\.maskedRoom))
        #expect(rows.contains { $0.label == "Chairs" && $0.quantity == 6 })
        #expect(rows.contains { $0.label == "Bookcase" && $0.disposition == .donate && $0.quantity == 2 })
        #expect(rows.contains { $0.label == "Phone carton 7" && $0.type == .box && $0.fragile })
        for marker in [
            "Mug", "Kettle", "HiddenManifest", "ShouldStayOnPhone", "PrivateMethod", "SensitiveNote",
            "Seattle", "Spruce", "Unit 84", "98103", "47.61", "-122.33", "Study", "study", "delivered",
            "capture", "date", "price",
        ] + [owner, home, move, first, second, chairs.id, carton.id, carton.captureIds[0]].map(\.uuidString) {
            #expect(!text.contains(marker))
        }
        let again = try RoomListReview(rows, on: original)
        #expect(again.summary.pieces == 6 && again.summary.boxes == 1 && again.summary.excluded == 2 && !again.ready)
    }

    @Test func roomChoiceAndRestoredRowsAlwaysReopenConsent() throws {
        let a = line("Table, \"Maple\"", count: 500)
        let b = line("Lamp", room: second)
        var list = PhoneList(board([a, b], [box()]))
        list.names(rooms: true, items: true)
        list.confirm(true)
        let all = try PhoneListFile.read(list.approvedData())
        #expect(all.contains { $0.room == "Comedor" && $0.label == a.label && $0.quantity == 500 })
        #expect(all.contains { $0.room == "Kitchen" && $0.label == "Phone carton 7 · Café" })
        list.chooseRoom(first)
        #expect(!list.approved && list.summary.selected.count == 1 && list.allIncluded)
        list.confirm(true)
        list.include(a.id, false)
        #expect(!list.approved && !list.allIncluded && list.summary.problem == .empty)
        list.include(b.id, false)
        list.selectVisible(true)
        list.confirm(true)
        #expect(try PhoneListFile.read(list.approvedData()).map(\.label) == [a.label])
        list.chooseRoom(nil)
        #expect(!list.approved && list.summary.selected.count == 3 && list.selected.contains(b.id))
        list.selectVisible(false)
        list.confirm(true)
        #expect(!list.approved)
        #expect(throws: PhoneListError.empty) { try list.approvedData() }
    }

    @Test func keepThePlanAndDeclineUnsupportedDecisions() throws {
        let many = [
            line("Mirror"), line("A", plan: .sell), line("B", plan: .storage), line("C", plan: .discard),
            line("D", plan: .donate), line("E", plan: .undecided), line("F", estimated: true), line("G", count: 0),
            line("H", count: 501), line("I", plan: .unrecognized("move")), line("J", room: UUID()),
            line("K", high: true),
        ]
        var list = PhoneList(board(many))
        #expect(list.summary.loose == 1 && list.held.count == 7 && list.lines.count == 5)
        list.selectVisible(true)
        list.confirm(true)
        let rows = try PhoneListFile.read(list.approvedData())
        #expect(Set(rows.map(\.disposition)) == Set(RoomListRow.Plan.allCases))
        #expect(list.summary.aside == 4 && list.summary.loose == 1)
    }

    @Test func noLooseFallbackForInconsistentCartons() {
        let a = line("Kettle")
        let b = line("Chair")
        let c = line("Cups", plan: .storage)
        let other = line("Towels")
        let both = PhoneList(board([a, b], [box([a]), box([a], number: 8)]))
        #expect(both.held.count == 2 && both.lines.map(\.id) == [b.id])
        let duplicate = PhoneList(board([a, b], [box([a]), box([b])]))
        #expect(duplicate.held.count == 2 && duplicate.lines.isEmpty)
        let odd = PhoneList(
            board([a, b, c], [box([a, other]), box([c], number: 2), box(number: 3, summary: "Chair")]))
        #expect(odd.lines.isEmpty && odd.held.count == 4)
        let clash = PhoneList(board([a, a, b], [box(id: b.id)]))
        #expect(clash.held.count == 4 && clash.lines.isEmpty)
        #expect(PhoneList(board([], [box(number: 0), box(number: 10000)])).lines.isEmpty)
    }

    @Test func namesStayOutWhenAFieldLooksPrivateOrHasTwoPossibleMeanings() throws {
        let names = [
            "Door code 4732", "clave de acceso ８６１５", "Mail me at no@example.invalid",
            "https://example.invalid/door", "GPS 47.6321", "Box 7", "123 NW Fiction Way",
            "Drop\nhere", "\u{202E}Invoice", "Hid\u{200D}den", "=SUM(1)", "Sign here", "Firme aquí", "SIGN NOW",
            "firma abajo",
            "2 × Stool", String(repeating: "A", count: 121),
        ]
        for name in names {
            let a = line(name)
            var list = PhoneList(board([a, line("Pillow", room: second)], a: name))
            list.names(rooms: true, items: true)
            list.confirm(true)
            let shown = list.summary.selected.first { $0.id == a.id }
            #expect(
                shown == nil || (shown?.maskedRoom == true && shown?.maskedName == true),
                "Case \(names.firstIndex(of: name) ?? -1)")
            let text = String(decoding: try list.approvedData(), as: UTF8.self)
            #expect(!text.contains(name))
        }
    }

    @Test func comparePhoneAndGuideLabelsAgainstRoomListsAndQuickPicks() throws {
        let original = board([line("Item 09 · Chair")], [box(summary: "Phone carton 3 · Café")])
        let values = try RoomList.parse(
            "Comedor:\nSilla\nKitchen:\nCafé\nPhone carton 3 · Lamp\nPhone carton 8 · Side table")
        let review = try RoomListReview(values, on: original)
        #expect(review.summary.alreadyListed == [2, 4, 5])
        #expect(review.summary.selected.map(\.label) == values.map(\.label))
        let target = try #require(original.rooms.first { $0.id == second })
        var draft = QuickRoom(target)
        try draft.add(.init("Café"))
        try draft.add(.init("Chair"))
        try draft.add(.init("Phone carton 3"))
        var quick = try QuickRoomReview(draft, on: original)
        #expect(quick.existing == [draft.lines[0].id, draft.lines[2].id])
        quick.confirmCounts(true)
        #expect(!quick.ready)
        quick.confirmDuplicates(true)
        #expect(quick.ready && quick.pieces == 3 && quick.lines.count == 3)
    }

    @Test func spotLateChangesIncludingABoxLinkAndCount() {
        let a = line("Tea set")
        let boxID = UUID()
        let start = board([a], [box(id: boxID)])
        let list = PhoneList(start)
        #expect(list.matches(start))
        #expect(!list.matches(board([a], [box([a], id: boxID)])))
        #expect(!list.matches(board([line("Tea set", id: a.id, count: 3)], start.boxes)))
        #expect(!list.matches(board([a], start.boxes, a: "Elsewhere")))
        #expect(!list.matches(board([], start.boxes)))
        #expect(!list.matches(board([a])))
    }

    @Test func noPartialFileAtEitherLimit() throws {
        let pieces = (1...301).map { line("Chair \($0)") }
        var list = PhoneList(board(pieces))
        #expect(list.summary.selected.count == 301 && list.summary.problem == .size)
        list.confirm(true)
        #expect(throws: PhoneListError.size) { try list.approvedData() }
        list.include(pieces[0].id, false)
        list.confirm(true)
        #expect(try PhoneListFile.read(list.approvedData()).count == 300)
        let label = String(repeating: "本", count: 120)
        let large = RoomListRow(
            line: 2, room: String(repeating: "字", count: 60), label: label, quantity: 1, fragile: false,
            disposition: .move, type: .item)
        #expect(throws: PhoneListError.size) { try PhoneListFile.data(Array(repeating: large, count: 300)) }
    }

    @Test func onlyExactReviewedColumnsAndCompleteLines() throws {
        var base = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { base.deleteLastPathComponent() }
        let bytes = try Data(contentsOf: base.appendingPathComponent("schemas/vectors/phone-list.csv"))
        let text = String(decoding: bytes, as: UTF8.self)
        let rows = try PhoneListFile.read(bytes)
        #expect(rows.map(\.quantity) == [6, 1, 2, 1] && rows[1].label == "Table, \"Maple\"")
        #expect(rows.last?.type == .box && rows.last?.fragile == true)
        for bad in [
            String(text.dropLast()), text + "\n", text + "x\n", text.replacingOccurrences(of: "Item,", with: "Name,"),
            text.replacingOccurrences(of: ",6,", with: ",,"), text.replacingOccurrences(of: ",1,box", with: ",2,box"),
            text.replacingOccurrences(of: "Chair", with: "=1"),
            text.replacingOccurrences(of: "Kitchen", with: "XX") + "\u{0}",
            text.replacingOccurrences(of: "Café", with: "Cafe\u{301}"),
            text.replacingOccurrences(of: "Comedor", with: "código de acceso 2332"),
        ] {
            #expect(throws: PhoneListError.format) { try PhoneListFile.read(Data(bad.utf8)) }
        }
    }
}
