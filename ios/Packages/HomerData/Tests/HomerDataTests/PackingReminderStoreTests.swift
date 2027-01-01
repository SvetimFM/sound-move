import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct PackingReminderStoreTests {
    @Test func aCorrectionClearsALongNoteAndRecoveryDoesNotResurrectTheClue() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let home = try h.board.move.originHomeId
        let obj = InventoryLine("Cabinet")
        let longNote = "Lamp with a spare battery. " + String(repeating: "m", count: 400)
        let entry = try ItemCommands.confirmItem(
            householdId: h.householdID, homeId: home, roomId: h.roomID, label: "Cabinet", category: .furniture,
            quantity: 1, quantityIsEstimate: false, volume: obj.volume, weight: obj.weight, dimensionRange: nil,
            fragile: true, disassemblyNotes: longNote, modelProvenance: [], proposalId: UUID(), context: h.command())
        try h.store.append([entry.envelope])
        let b = try h.board
        let selected = try #require(b.items.first)
        #expect(selected.disassemblyNotes == longNote && selected.packingReasons == [.power])
        #expect(throws: PackingPlanError.reviewFirst) { try PackingRequest(b, role: .household) }
        #expect(throws: PackingPlanError.reviewFirst) { try PackingAdviceRequest(b,item:selected,role:.household) }
        var edit = InventoryCorrection(selected)
        #expect(try edit.review(in: b, context: h.command()).isEmpty)
        edit.notes = String(repeating: "y", count: 201)
        #expect(throws: SizingError.notes) { try edit.review(in: b, context: h.command()) }
        edit.notes = "Alarm code 7789"
        #expect(throws: MoveInputError.access) { try edit.review(in: b, context: h.command()) }
        edit.notes = "  Shelves slide out  "
        let corrected = try edit.review(in: b, context: h.command())
        #expect(corrected.count == 1 && corrected.first?.actor.kind == .user)
        if case .itemCorrected(let payload) = corrected.first?.event {
            #expect(payload.field == .disassemblyNotes && payload.value == "Shelves slide out")
            #expect(payload.previousValue == nil)
        } else {
            Issue.record("Expected an item correction")
        }
        try h.store.updateItem(selected, with: corrected)
        #expect(throws: MoveInputError.reference) { try h.store.updateItem(selected, with: corrected) }
        let after = try h.board
        let another = try #require(after.items.first)
        #expect(another.packingReasons.isEmpty && another.disassemblyNotes == "Shelves slide out")
        let request = try PackingRequest(after, role: .household)
        #expect(request.value.rooms[0].items[0].disassemblyNotes == nil)
        let wire = String(decoding: try HomerJSON.encoder.encode(request.value), as: UTF8.self)
        #expect(!wire.contains("Shelves slide out") && !wire.contains("spare battery"))
        var clear = InventoryCorrection(another)
        clear.notes = " \n"
        try h.store.updateItem(another, with: clear.review(in: after, context: h.command()))
        let final = try h.board
        #expect(final.items.first?.disassemblyNotes == nil && PackingAttention(final).lines.isEmpty)
        #expect(throws: PackingPlanError.stale) { try request.validate(against: final) }
        let other = try HouseholdStore()
        try other.append(Array(h.store.pendingEnvelopes().reversed()))
        #expect(try other.moveBoard(id: h.moveID)?.items == final.items)
    }

    @Test func correctingAWarningBeforeMeasuringKeepsTheSizeOutstanding() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Paint")
        let first = try #require(try h.board.items.first)
        try h.store.append([
            ItemCommands.correctItem(
                householdId: h.householdID, itemId: first.id, field: .quantity, value: "3", previousValue: "1",
                context: h.command())
        ])
        let b = try h.board
        let initial = try #require(b.items.first)
        #expect(initial.needsSizing && initial.packingReasons == [.chemical])
        var edit = InventoryCorrection(initial)
        edit.notes = "Soft bristles"
        edit.label = "Paint brushes"
        edit.lowWeight = "1"
        #expect(throws: SizingError.range) { try edit.review(in: b, context: h.command()) }
        edit.lowWeight = ""
        let events = try edit.review(in: b, context: h.command())
        #expect(events.count == 2)
        try h.store.updateItem(initial, with: events)
        let after = try h.board
        let last = try #require(after.items.first)
        #expect(last.packingReasons.isEmpty && last.needsSizing && last.quantity == 3 && last.rangeQuantity == 1)
        #expect(throws: PackingPlanError.sizing) { try PackingRequest(after, role: .household) }
    }
}
