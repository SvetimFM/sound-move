import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct BoxFinderStorageTests {
    private func carton(
        _ h: SeattleTestMove, _ number: Int, _ ids: [UUID], _ note: String? = nil,
        on other: HouseholdStore? = nil
    ) throws -> (id: UUID, event: EventEnvelope) {
        let context = other == nil ? h.command() : CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        let pair = try BoxCommands.addBox(
            householdId: h.householdID, homeId: h.board.move.originHomeId,
            roomId: h.roomID, number: number, contentsSummary: note, fragile: false, captureIds: [],
            itemIds: ids, context: context)
        try (other ?? h.store).append([pair.envelope])
        return (pair.boxId, pair.envelope)
    }
    private func snapshot(_ db: HouseholdStore, _ move: UUID) throws -> BoxFinder {
        let board = try #require(try db.moveBoard(id: move))
        return BoxFinder(board)
    }
    @Test func twoPhonesChooseTheSameNumberAndBothRememberOneSetOfCups() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("find.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("6 x Teacup\nKettle\nSaucer")
        let base = try h.board
        let cups = try #require(base.items.first { $0.quantity == 6 })
        let kettle = try #require(base.items.first { $0.label == "Kettle" })
        let other = try HouseholdStore()
        try other.append(h.store.allEnvelopes(householdId: h.householdID))
        let first = try carton(h, 7, [cups.id, kettle.id])
        let second = try carton(h, 7, [cups.id], "Kitchen glass", on: other)
        #expect(try snapshot(other, h.moveID).item(cups.id)?.disputed == false)
        #expect(try BoxFinder(h.board).item(cups.id)?.disputed == false)
        try h.store.append([second.event, second.event])
        try other.append([first.event])
        let before = try snapshot(other, h.moveID)
        let all = try BoxFinder(h.board)
        #expect(all.boxes == before.boxes && all.items == before.items)
        #expect(all.find("Box 07").boxes.map(\.location.ordinal) == [1, 2])
        #expect(all.find("kettle", filter: .review).items.first?.links.first?.id == first.id)
        #expect(all.find("teacup").boxes.isEmpty)
        #expect(all.find("teacup").items.map(\.quantity) == [6])
        #expect(all.item(cups.id)?.links.count == 2 && all.item(cups.id)?.disputed == true)
        #expect(all.cargo.itemCount.total == 8 && all.cargo.boxCount.total == 2)
        #expect(all.scanned(BoxQRCode.encode(boxId: second.id)) == .recognized(boxId: second.id))
        #expect(try h.board.observations.isEmpty)
        #expect(try h.board.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        let rename = try ItemCommands.correctItem(
            householdId: h.householdID, itemId: cups.id, field: .label,
            value: "Café mug", previousValue: cups.label, context: h.command())
        try h.store.append([rename])
        _ = try h.store.correctBox(
            householdId: h.householdID, boxId: second.id, field: .number,
            value: "17", previousValue: "7", context: h.command())
        let log = try h.store.allEnvelopes(householdId: h.householdID)
        try other.append(Array(log.reversed()))
        let cold = try HouseholdStore(path: path)
        let right = try snapshot(cold, h.moveID)
        #expect(try snapshot(other, h.moveID).items == right.items)
        #expect(try snapshot(other, h.moveID).boxes == right.boxes)
        #expect(right.find("kitchen cafe").items.map(\.id) == [cups.id])
        #expect(right.find("Teacup").isEmpty)
        #expect(right.item(cups.id)?.links.map(\.number) == [7, 17])
        #expect(right.find("7").boxes.map(\.id) == [first.id])
        #expect(right.find("17").boxes.first?.pieces.first?.name == "Café mug")
        #expect(right.toReview == 2)
        #expect(right.find("kettle", filter: .review).isEmpty)
        #expect(try cold.allEnvelopes(householdId: h.householdID).map(\.id) == log.map(\.id))
    }

    @Test func aDeliveryCheckOnTheBoxDoesNotResolveTheMissingMug() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Mug")
        let mugs = try #require(try h.board.items.first)
        let box = try carton(h, 9, [mugs.id])
        try h.act(.stage(.pickup))
        try h.act(.condition(box.id, .box, .loaded, detail: nil, capture: nil))
        try h.act(.stage(.delivery))
        try h.act(.condition(box.id, .box, .received, detail: nil, capture: nil))
        let arrived = try h.board
        let a = BoxFinder(arrived)
        #expect(a.truck("9", arrival: true, pendingOnly: true).isEmpty)
        #expect(a.truck("mug", arrival: true, pendingOnly: true).map(\.id) == [mugs.id])
        #expect(a.cargo.itemCount.unchecked == 6 && a.cargo.boxCount.received == 1)
        let line = try #require(a.cargo.lines.first { $0.id == mugs.id })
        var edit = ConditionEdit(ConditionReview(line, on: arrived))
        edit.counts.present = "4"
        edit.counts.missing = "1"
        edit.counts.damaged = "1"
        try h.store.saveObservation(edit, context: h.command())
        let open = try h.board
        let b = BoxFinder(open)
        let current = try #require(b.box(box.id)?.pieces.first)
        #expect(current == b.find("mug").items.first)
        #expect(current.delivery == "4 of 6 received · 1 damaged · 1 missing · 1 unchecked")
        let left = try #require(b.truck("Mug", arrival: true, pendingOnly: true).first)
        var update = ConditionEdit(ConditionReview(left, on: open))
        update.counts.allPresent()
        update.correctionConfirmed = true
        try h.store.saveObservation(update, context: h.command())
        let final = try BoxFinder(h.board)
        #expect(final.truck("Mug", arrival: true, pendingOnly: true).isEmpty)
        #expect(final.cargo.itemCount.damaged == 1 && final.cargo.itemCount.received == 6)
        #expect(final.box(box.id)?.pieces.first?.delivery == "6 of 6 received · 1 damaged · 0 missing · 0 unchecked")
        #expect(try h.board.observations.count == 4)
    }
    @Test func settingAsideAndErasingMustReachLinkedSearchResultsEvenOnReplay() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Pestle\nTray")
        let base = try h.board
        let pestle = try #require(base.items.first { $0.label == "Pestle" })
        let tray = try #require(base.items.first { $0.label == "Tray" })
        let first = try carton(h, 2, [pestle.id, tray.id], "Pestle")
        let second = try carton(h, 3, [pestle.id], "Pestle and mortar")
        let give = try ItemCommands.setDisposition(
            householdId: h.householdID, itemId: tray.id, disposition: .donate, context: h.command())
        try h.store.append([give])
        let a = try BoxFinder(h.board)
        #expect(a.item(tray.id)?.needsReview == true)
        #expect(a.find("Pestle").items.count == 1 && a.find("Pestle").boxes.count == 2)
        let old = try h.store.pendingEnvelopes()
        let erased = try ItemCommands.deleteItem(householdId: h.householdID, itemId: pestle.id, context: h.command())
        let removed = try BoxCommands.deleteBox(householdId: h.householdID, boxId: second.id, context: h.command())
        try h.store.append(erased + [removed])
        let other = try HouseholdStore()
        try other.append([removed] + erased + Array(old.reversed()) + old)
        for copy in [h.store, other] {
            let b = try snapshot(copy, h.moveID)
            #expect(b.find("Pestle").isEmpty && b.item(pestle.id) == nil)
            #expect(b.box(first.id)?.pieces.map(\.id) == [tray.id])
            #expect(b.find("2").boxes.first?.note == nil)
            #expect(b.find("3").isEmpty && b.box(second.id) == nil)
            #expect(b.scanned(BoxQRCode.encode(boxId: second.id)) == .unknownBox(boxId: second.id))
        }
    }
}
