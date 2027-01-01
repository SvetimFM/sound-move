import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct StickerTests {
    private struct Run {
        let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                                  dateWindow: nil, captureIntent: nil)
        let room = UUID(), item = UUID(), other = UUID(), box = UUID()
        var quantity = 3
        var events = [EventEnvelope]()
        let clock = HLCGenerator()
        var board: MoveBoard {
            func make(_ id: UUID, _ label: String, _ count: Int) -> ItemProjection {
                let l = InventoryLine(label, quantity: count)
                return .init(id: id, householdId: move.householdId, homeId: move.originHomeId, roomId: room,
                             label: label, category: .furniture, quantity: count, quantityIsEstimate: false,
                             volumeRange: l.volume, weightRange: l.weight, dimensionRange: nil, fragile: false,
                             disassemblyNotes: "Private", disposition: .move, highValue: true)
            }
            let carton = BoxProjection(id: box, householdId: move.householdId, homeId: move.originHomeId,
                                       roomId: room, number: 142, contentsSummary: "Private", fragile: false,
                                       captureIds: [], itemIds: [], custodyByPoint: [:])
            return MoveBoard(move: move, rooms: [.init(id: room, householdId: move.householdId, homeId: move.originHomeId, name: "Private", kind: .other)],
                             items: [make(item, "Chair", quantity), make(other, "Desk", 1)], boxes: [carton],
                             events: Array(events.reversed()) + events)
        }
        var index: StickerIndex { StickerIndex(board) }
        func context() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: clock) }
        func edit(_ id: UUID, _ text: String) throws -> StickerReview {
            let table = index
            let line = try #require(table.lines.first { $0.id.id == id })
            var edit = StickerReview(line, index: table)
            edit.text = text
            edit.checked = true
            return edit
        }
        func assignment(_ id: UUID, _ text: String) throws -> EventEnvelope {
            try board.record(.stickers(edit(id, text)), context: context())
        }
    }

    @Test func exactNumbersOnlyAndNeverFreeText() throws {
        for (input, canonical) in [("001","001"), ("a-0003","A0003"), ("A 003","A003"),
                                   ("RED-1","RED1"), ("00","00"), (" 4 ","4"), ("ab012345","AB012345")] {
            #expect(try MoverSticker.read(input) == canonical)
        }
        for input in ["", "-1", "#456", "1,200", "B101.00", "001ABC", "A--003", "A -3", "1-2", "AB",
                      "0 1", "６", "Ⅰ2", "A١", "Ж04", "A\u{202E}5", "A\n003", "111\u{0000}", "gate 123",
                      "Key-001", "PIN1234", "pwd 500", "OTP-401", "2065550114", "https://example.org/1",
                      "homer:box:4", String(repeating: "0", count: 2000)] {
            #expect(throws: StickerError.invalid) { try MoverSticker.read(input) }
        }
        #expect(throws: StickerError.repeated) { try MoverSticker.list("ab-043, AB043", quantity: 2) }
        #expect(throws: StickerError.excess) { try MoverSticker.list("14,15", quantity: 1) }
        #expect(throws: StickerError.empty) { try MoverSticker.list("\n ,", quantity: 3) }
        #expect(try MoverSticker.list(" 001, 02\r\nB-12 \n", quantity: 3) == ["001","02","B12"])
    }

    @Test func paperTagLookupNeitherDisclosesHomeDetailsNorMarksCustody() throws {
        var run = Run()
        let tag = try run.assignment(run.item, "R-001, 002")
        run.events.append(tag)
        run.events.append(try run.assignment(run.box, "000142"))
        let index = run.index
        #expect(index.lookup("abc.invalid/3") == .invalid)
        #expect(index.lookup("R1") == .unknown("R1"))
        #expect(index.lookup("142") == .unknown("142"))
        guard case .match(let code, let line) = index.lookup("r 001"),
              case .match(_, let carton) = index.lookup("000142") else { Issue.record("Missing sticker"); return }
        #expect(code == "R001" && line.id.id == run.item && carton.id.id == run.box)
        #expect(line.summary == "2 of 3 pieces tagged" && carton.name == "Box 142")
        #expect(!String(describing: line).contains("Private") && !String(describing: carton).contains("Private"))
        #expect(run.board.observations.isEmpty && run.board.boxes.first?.custodyByPoint.isEmpty == true)
        #expect(Reconciliation(run.board).unchecked == 3 && run.board.stickers.count == 2)
        #expect(!run.board.activity.contains { ($0.detail ?? "").contains(code) })
        #expect(throws: StickerError.collision) { try run.assignment(run.other, "R001") }
        #expect(throws: StickerError.excess) { try run.assignment(run.box, "101,111") }
        #expect(throws: StickerError.unchanged) { try run.assignment(run.item, "R001, 002") }
        var next = try run.edit(run.item, "003")
        next.text = "004"
        #expect(!next.checked)
        #expect(throws: StickerError.confirm) { try run.board.record(.stickers(next), context: run.context()) }
        let current = run.board
        let before = try #require(Reconciliation(current).lines.first { $0.id == run.item })
        let observation = ConditionReview(before, on: current)
        next.checked = true
        run.events.append(try run.board.record(.stickers(next), context: run.context()))
        #expect(throws: CountError.stale) { try observation.check(on: run.board) }
        #expect(throws: StickerError.stale) { try run.board.record(.stickers(next), context: run.context()) }
        #expect(run.index.lookup("002") == .unknown("002"))
    }

    @Test func offlineDuplicatesStayAmbiguousUntilBothSidesAreChecked() throws {
        var run = Run()
        let a = try run.assignment(run.box, "001")
        let b = try run.assignment(run.item, "001,002")
        run.events = [a,b]
        let index = run.index
        guard case .ambiguous(_, let matches) = index.lookup("001"),
              case .ambiguous(_, let related) = index.lookup("002") else { Issue.record("Collision hidden"); return }
        #expect(Set(matches.map(\.id.id)) == [run.item, run.box] && related.count == 1)
        #expect(index.conflicts.count == 2)
        let otherMove = MoveBoard(move: run.move, boxes: run.board.boxes, events: run.events)
        guard case .ambiguous = StickerIndex(otherMove).lookup("001") else {
            Issue.record("Must reserve numbers during partial sync"); return
        }
        var clear = try run.edit(run.box, "001")
        clear.clear = true
        #expect(!clear.checked)
        clear.checked = true
        run.events.append(try run.board.record(.stickers(clear), context: run.context()))
        guard case .match(_, let item) = run.index.lookup("001") else { Issue.record("Missing reviewed match"); return }
        #expect(item.id.id == run.item && !item.needsReview)
        #expect(run.index.conflicts.isEmpty)
    }

    @Test func parallelCorrectionsAndAThirdLateDevice() throws {
        var run = Run()
        let base = try run.assignment(run.item, "1")
        run.events.append(base)
        let a = try run.assignment(run.item, "2")
        let b = try run.assignment(run.item, "3")
        let c = try run.assignment(run.item, "4")
        run.events = [b,a,base]
        let revision = try run.edit(run.item, "5")
        #expect(revision.line.needsReview && revision.line.versions.count == 2)
        #expect(run.index.lookup("1") == .unknown("1"))
        let decision = try run.board.record(.stickers(revision), context: run.context())
        run.events.insert(decision, at: 0)
        #expect(run.index.conflicts.isEmpty)
        #expect(run.index.lookup("3") == .unknown("3"))
        run.events.append(c)
        guard case .ambiguous(_, let result) = run.index.lookup("5") else { Issue.record("Late device hidden"); return }
        #expect(Set(result.flatMap(\.versions).map(\.id)) == [c.streamId,decision.streamId])
        #expect(throws: StickerError.stale) { try revision.eraseHistory(in: run.board, context: run.context()) }
        let reviewed = try run.edit(run.item, "5")
        run.events.append(try run.board.record(.stickers(reviewed), context: run.context()))
        #expect(run.index.conflicts.isEmpty)
        run.quantity = 1
        guard case .ambiguous = run.index.lookup("5") else { Issue.record("Stale quantity"); return }
        run.events.append(try run.assignment(run.item, "5"))
        #expect(run.index.conflicts.isEmpty)
        let erase = try run.edit(run.item, "")
        run.events += try erase.eraseHistory(in: run.board, context: run.context())
        #expect(run.board.stickers.isEmpty)
        #expect(run.index.lookup("5") == .unknown("5"))
    }
}
