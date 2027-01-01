import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct RoomListTests {
    @Test func B3021NamesAndDimensionsStayTogetherInTheLegacyReader() throws {
        let text = "2 Xbox controllers\n18 XL boxes\n8 x 10 rug\n4×6 frame\n12 xylophones\n2 x Xbox controllers\n3×XL shirts\n2x Plates"
        let rows = try InventoryLine.parse(text)
        #expect(rows.map(\.label) == ["2 Xbox controllers", "18 XL boxes", "8 x 10 rug", "4×6 frame",
                                      "12 xylophones", "Xbox controllers", "XL shirts", "Plates"])
        #expect(rows.map(\.quantity) == [1, 1, 1, 1, 1, 2, 3, 2])
        #expect(rows[0].size != .carton)
    }

    @Test func B3023KeepXWordsAndMeasurementsAtDifferentSpaceWidths() throws {
        for name in ["Xbox controllers", "Xylophones", "XL shirts", "X-ray prints", "xilófonos", "XLR cables"] {
            let literal = try #require(try RoomList.parse("12 " + name, room: "Entry").first)
            #expect(literal.label == "12 " + name && literal.quantity == 1 && literal.countHint != nil)
            for gap in [" ", "\u{00A0}", "\u{2007}", "\u{202F}", "\u{2009}"] {
                for symbol in ["x", "X", "×"] {
                    let join = gap + symbol + gap
                    let rows = try RoomList.parse("12\(join)\(name)\n8\(join)10 rug", room: "Entry")
                    #expect(rows.map(\.label) == [name, "8\(join)10 rug"])
                    #expect(rows.map(\.quantity) == [12, 1])
                    #expect(rows[0].countHint == nil)
                }
            }
        }
    }

    @Test func B3024AnAttachedXCannotHideACredential() throws {
        for label in ["2xGate code 7163", "2 xAlarm code 7163", "12 XDoor code 7163",
                      "8 xAccess 7163", "2 xGate PIN", "2 × Gate code 7163"] {
            #expect(throws: RoomListError(.privateText, 2)) {
                try RoomList.parse("Lamp\n" + label, room: "Hall")
            }
            #expect(throws: MoveInputError.access) { try InventoryLine.parse(label) }
            #expect(throws: RoomListError.self) { try RoomList.parse("Item,Qty\n" + label + ",2", room: "Hall") }
            var row = try #require(try RoomList.parse("Lamp", room: "Hall").first)
            row.label = label
            #expect(throws: RoomListError.self) { try RoomList.validate(row) }
        }
    }

    private struct Cases: Decodable {
        struct Input: Decodable {
            var source, room: String
            var format: RoomList.Format
            var type: RoomListRow.Kind
            var rows: [RoomListRow]?
            var code: String?
            var line: Int?
        }
        let good, bad: [Input]
    }
    @Test func parseSharedLists() throws {
        let c = try VectorFixtures.decode(Cases.self, fromVector: "room-lists.json")
        #expect(c.good.count >= 13 && c.bad.count >= 69)
        for v in c.good {
            let rows = try RoomList.parse(v.source, format: v.format, room: v.room, type: v.type)
            #expect(rows == v.rows)
        }
        for (i, v) in c.bad.enumerated() {
            do {
                _ = try RoomList.parse(v.source, format: v.format, room: v.room, type: v.type)
                Issue.record("Accepted invalid row group \(i)")
            } catch let error as RoomListError {
                #expect(error.problem.rawValue == v.code, "Case \(i)")
                #expect(error.line == v.line, "Case \(i)")
                #expect(!error.localizedDescription.contains("3444"))
            }
        }
    }

    @Test func consistentStartingRangesWithoutMarkingAnUnconfirmedCartonOrFlag() throws {
        for (word, label) in [
            ("Silla", "Chair"), ("Mesa", "Table"), ("Sofá", "Sofa"), ("Vasos", "Glasses"), ("Ropa", "Clothes"),
            ("Lavadora", "Washer"), ("Cama", "Bed"), ("Libros", "Books"), ("Espejo", "Mirror"),
        ] {
            let row = try #require(try RoomList.parse("Sala:\n4 × " + word).first)
            #expect(row.sizeSummary == (try RoomList.parse("Room:\n4 × " + label)).first?.sizeSummary)
            #expect(!row.fragile && row.type == .item)
        }
    }

    @Test func separateFileBytesAndInputLimits() throws {
        let full = "Sofá\n" + String(repeating: "\n", count: RoomList.limit - 6)
        #expect(full.utf8.count == RoomList.limit)
        #expect(try RoomList.parse(full, room: "Sala").first?.label == "Sofá")
        #expect(throws: RoomListError(.size)) { try RoomList.decode(Data((full + "\n").utf8)) }
        #expect(throws: RoomListError(.size)) { try RoomList.parse(full + "\n", room: "Sala") }
        #expect(throws: RoomListError(.encoding)) { try RoomList.decode(Data([0x80])) }
        #expect(throws: RoomListError(.long, 1)) {
            try RoomList.parse(String(repeating: "A", count: 2049), room: "Study")
        }
        let pages = String(repeating: "Book\n", count: 300)
        #expect(try RoomList.parse(pages, room: "Study").count == 300)
        #expect(throws: RoomListError(.rows, 301)) { try RoomList.parse(pages + "Lamp", room: "Study") }
        #expect(throws: RoomListError(.privateText, 2)) { try RoomList.parse("Lamp\nShelf\u{0}", room: "Study") }
        #expect(try RoomList.parse(RoomList.sample).map(\.quantity) == [6, 1, 1])
    }
}

@Suite struct RoomListReviewTests {
    let h = UUID(), id = UUID(), home = UUID(), end = UUID()
    private func board(_ names: [String] = []) throws -> MoveBoard {
        let move = MoveProjection(
            id: id, householdId: h, originHomeId: home, destinationHomeId: end, dateWindow: nil,
            captureIntent: .haveInventory)
        let origin = HomeProjection(
            id: home, householdId: h, address: try MoveAddress.locality(city: "Seattle", state: "WA"), kind: nil)
        let rooms = names.map { RoomProjection(id: UUID(), householdId: h, homeId: home, name: $0, kind: .other) }
        return .init(move: move, homes: [origin], rooms: rooms)
    }
    @Test func B3022CountHintTracksTheCurrentReviewWithoutApprovingAnEdit() throws {
        let input = try RoomList.parse("Entry:\n2 Xbox controllers\n8 × 10 rug\n3x Lamps")
        var review = try RoomListReview(input, on: board())
        #expect(review.summary.pieces == 5)
        #expect(input.compactMap(\.countHint).count == 2)
        #expect(input[0].countHint == RoomListWords.numberHint)
        var edit = input[0]
        edit.type = .box
        #expect(edit.countHint == nil)
        edit.type = .item
        review.confirmCounts(true)
        #expect(review.ready)
        edit.label = "Xbox controllers"
        edit.quantity = 2
        try review.replace(edit)
        #expect(!review.ready && !review.checked && review.summary.pieces == 6)
        #expect(review.rows.map(\.label) == ["Xbox controllers", "8 × 10 rug", "Lamps"])
        #expect(review.rows[0].countHint == nil && review.rows[1].countHint != nil)
        review.confirmCounts(true)
        #expect(review.ready)
    }

    @Test func keepTwoLampsOrMoveOneToADifferentRoom() throws {
        let existing = try board(["Café"])
        let input = try RoomList.parse("CAFÉ:\nLamp\nlamp\nOffice:\nLamp")
        var review = try RoomListReview(input, on: existing)
        #expect(review.summary.rooms == 2 && review.summary.newRooms == 1)
        #expect(review.summary.duplicates == [2, 3])
        #expect(review.summary.roomNames[2] == "Café")
        review.confirmCounts(true)
        review.confirmDuplicates(true)
        #expect(review.ready)
        var edit = input[1]
        edit.room = "Den"
        edit.quantity = 6
        try review.replace(edit)
        #expect(!review.checked && !review.keepDuplicates && !review.ready)
        #expect(review.summary.pieces == 8 && review.summary.duplicates.isEmpty)
        try review.include(2, false)
        #expect(review.summary.pieces == 7 && review.summary.rooms == 2)
        try review.include(2, true)
        try review.replace(input[1])
        #expect(review.summary.duplicates == [2, 3] && !review.ready)
        try review.include(3, false)
        review.confirmCounts(true)
        #expect(review.ready && review.summary.duplicates.isEmpty)
        try review.include(3, true)
        #expect(!review.ready && review.summary.duplicates == [2, 3])
        for line in input.map(\.line) { try review.include(line, false) }
        review.confirmCounts(true)
        #expect(!review.ready && review.summary.selected.isEmpty)
    }

    @Test func refreshKeepsEditsButHasToReconcileNewRooms() throws {
        let original = try board()
        #expect(original.nextStep(today: .civil(Date())).title == "Bring in your list")
        var review = try RoomListReview(RoomList.parse("Library:\nBook\nKitchen:\nPlate"), on: original)
        var row = review.rows[0]
        try row.setQuantity("12")
        for text in ["", "+2", "-1", "1.5", "０", "0001", "501"] {
            #expect(throws: RoomListError(.quantity, 2)) { try row.setQuantity(text) }
        }
        try review.replace(row)
        try review.include(4, false)
        review.confirmCounts(true)
        #expect(review.ready && review.summary.pieces == 12)
        let another = try board(["LIBRARY", "Kitchen", "KITCHEN"])
        #expect(!review.isCurrent(on: another))
        var updated = try review.refreshed(on: another)
        #expect(updated.isCurrent(on: another) && !updated.checked && !updated.ready)
        #expect(updated.summary.roomNames[2] == "LIBRARY" && updated.summary.newRooms == 0)
        #expect(updated.summary.pieces == 12 && updated.skipped == [4])
        #expect(throws: RoomListError(.ambiguous, 4)) { try updated.include(4, true) }
        #expect(updated.summary.pieces == 12 && updated.skipped == [4])
        let otherMove = try RoomListReviewTests().board()
        #expect(throws: RoomListError(.stale)) { try updated.refreshed(on: otherMove) }
    }

    @Test func ambiguousRoomsAndEditsNeverSilentlyChangeCounts() throws {
        let input = try RoomList.parse("CAFÉ:\nChair")
        let duplicate = try board(["Cafe\u{301}", "Café"])
        #expect(throws: RoomListError(.ambiguous, 2)) { try RoomListReview(input, on: duplicate) }
        let clean = try board()
        var review = try RoomListReview(input, on: clean)
        var row = input[0]
        row.label = "4 x Lamp"
        #expect(throws: RoomListError(.twoCounts, 2)) { try review.replace(row) }
        row.label = "Intercom code 4123"
        #expect(throws: RoomListError(.privateText, 2)) { try review.replace(row) }
        row.label = "Chair"
        row.type = .box
        row.quantity = 2
        #expect(throws: RoomListError(.box, 2)) { try review.replace(row) }
        #expect(review.rows == input && review.summary.boxes == 0)
        #expect(throws: RoomListError(.stale)) { try RoomListReview(input + input, on: clean) }
        row.quantity = 1
        try review.replace(row)
        #expect(review.summary.boxes == 1 && review.summary.boxNumbers[2] == 1)
        #expect(review.rows.first?.sizeSummary == nil)
    }
}
