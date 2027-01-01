import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

extension SeattleTestMove {
    @discardableResult func measured(_ action: MoveAction, feet: String, pounds: String = "") throws -> UUID {
        let value = try ShipmentReading.parse(volume: feet, weight: pounds)
        let events = try board.batch(action, context: command(), custody: command(), measurement: value)
        try store.append(events)
        return events[0].streamId
    }

    func estimate(_ vendor: String = "Example carrier", basis: String = "1240") throws -> UUID {
        let terms = MoveTerms(vendor: vendor, role: .carrier, carrier: nil, identifier: nil, quoteType: .nonbinding,
            total: .init(amountCents: 485000, currency: "USD"), deposit: nil, pickup: nil, delivery: nil,
            valuation: .unknown, cancellationOn: nil, terms: nil, written: true, surveyed: true, cashOnly: false, blankFields: false)
        let id = try measured(.offer(terms, kind: .agreed, baseline: nil, document: nil), feet: basis)
        try act(.plan(.professional, .household, .cost, offer: id))
        return id
    }

    func demand() throws -> UUID {
        try measured(.money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "Volume changed"), feet: "1,700")
    }

    @discardableResult func addVolume(_ name: String, _ low: Double, _ high: Double) throws -> UUID {
        let item = try ItemCommands.confirmItem(householdId: householdID, homeId: board.move.originHomeId, roomId: roomID,
            label: name, category: .other, quantity: 1, quantityIsEstimate: false,
            volume: .init(lowCuFt: low, highCuFt: high, confidence: 0.5, method: "survey"),
            weight: .init(lowLb: 10, highLb: 50, confidence: 0.5, method: "survey"), dimensionRange: nil,
            fragile: false, disassemblyNotes: nil, modelProvenance: [], proposalId: UUID(), context: command())
        try store.append([item.envelope])
        return item.itemId
    }

    func comparison(_ id: UUID) throws -> ShipmentComparison {
        try store.compareShipment(moveID: moveID, chargeID: id)
    }
}

@Suite struct SeattleProtectionTests {
    @Test func theJourneyExampleUsesSavedOrderAndKeepsTheCorrectOffer() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.addVolume("Private survey", 1190, 1310)
        let base = try h.estimate()
        try h.addVolume("Additional household items", 85, 85)
        let request = try h.demand()
        try h.addVolume("Later entry", 20, 30)
        _ = try h.estimate("Unrelated company", basis: "2700")
        let b = try h.board
        let comparison = try h.comparison(request)
        #expect(comparison.offer?.id == base && comparison.offer?.id != b.selected?.id)
        #expect(comparison.charge.value.amount.amountCents == 240000)
        #expect(comparison.original?.label == "1,240 ft³")
        #expect(comparison.reported?.label == "1,700 ft³")
        #expect(comparison.change == "+460 ft³")
        #expect(comparison.before?.volume == .init(lowCuFt: 1190, highCuFt: 1310))
        #expect(comparison.before?.confidence == 0.5)
        #expect(comparison.after?.volume == .init(lowCuFt: 1275, highCuFt: 1395))
        #expect(comparison.additions?.volume == .init(lowCuFt: 85, highCuFt: 85))
        #expect(comparison.unavailable == nil)
        let text = comparison.requestText(b, includeRanges: true)
        for fact in ["$2,400.00", "$4,850.00", "1,240 ft³", "1,700 ft³", "1,190–1,310", "85 ft³"] {
            #expect(text.contains(fact))
        }
        #expect(text.hasSuffix("Thank you."))
        #expect(!text.contains("Private survey") && !text.contains("Unrelated company"))
        let short = comparison.requestText(b, includeRanges: false)
        #expect(!short.contains("1,310"))
        let claim = try ClaimDraft(board: b, incidentID: request)
        #expect(claim.text.contains("1,700 ft³") && claim.text.contains("1,240 ft³"))
        #expect(!claim.text.contains("Unrelated company"))
        let other = try HouseholdStore()
        let original = try h.store.pendingEnvelopes()
        try other.append(Array(original.reversed()))
        try other.append(original)
        let synced = try other.compareShipment(moveID: h.moveID, chargeID: request)
        #expect(synced == comparison)
        let measurementID = try #require(b.measurements[base]?.id)
        try h.act(.delete(base))
        let remaining = try h.comparison(request)
        #expect(remaining.original == nil && remaining.reported != nil && remaining.unavailable != nil)
        #expect(try h.board.measurements[base] == nil)
        let deleted = try h.store.envelopes(streamId: measurementID)
        #expect(deleted.count == 1)
        if case .subjectDeleted = deleted.first?.event {} else { Issue.record("Measurement must be purged") }
    }

    @Test func anUnknownBaselineDoesNotImplyEveryLaterEntryWasAdded() throws {
        let h = try SeattleTestMove(HouseholdStore())
        _ = try h.estimate()
        try h.add("Table\nChair")
        let id = try h.demand()
        let missing = try h.comparison(id)
        #expect(missing.additions == nil && missing.before == nil && missing.unavailable != nil)
        let partial = try ShipmentComparison(board: h.board, chargeID: id, history: [])
        #expect(partial.unavailable?.contains("incomplete") == true)
        let payment = try h.act(.money(.payment, .init(amountCents: 30000, currency: "USD"), reason: "Paid"))
        #expect(throws: MoveInputError.reference) { try h.comparison(payment) }
        let reading = try #require(try ShipmentReading.parse(volume: "", weight: "1000"))
        #expect(throws: MoveInputError.reference) { try h.act(.measurement(payment, reading)) }
    }

    @Test func setAsideAndCorrectedQuantityAreNotExtraLoad() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let donated = try h.addVolume("Desk", 15, 30)
        let fixed = try h.addVolume("Chair", 5, 20)
        _ = try h.estimate()
        let disposition = try ItemCommands.setDisposition(householdId: h.householdID, itemId: donated,
                                                        disposition: .donate, context: h.command())
        let change = try ItemCommands.correctItem(householdId: h.householdID, itemId: fixed, field: .quantity,
                                                 value: "2", previousValue: "1", context: h.command())
        try h.store.append([disposition, change])
        let comparison = try h.comparison(h.demand())
        #expect(comparison.additions == nil && comparison.before != nil)
        #expect(comparison.setAside?.volume.lowCuFt == 15)
        #expect(comparison.after == nil && comparison.quantityEdits == 1)
        #expect(comparison.unavailable?.contains("quantity") == true)
    }

    @Test func reportedUnitsAreOptionalButNeverGuessedOrConverted() throws {
        #expect(try ShipmentReading.parse(volume: "", weight: "") == nil)
        for text in ["01-4", "1.222", "2.4 ft", "999,99", "0", "2e4", "-2", "1,200,000", "NaN"] {
            #expect(throws: MeasurementError.invalid) { try ShipmentReading.parse(volume: text, weight: "") }
        }
        let volume = try #require(try ShipmentReading.parse(volume: "32.55", weight: ""))
        let weight = try #require(try ShipmentReading.parse(volume: "", weight: "812"))
        #expect(volume.change(since: weight) == nil)
        #expect(weight.label == "812 lb")
    }

    @Test func homeDetailsKeepIdentityRespectReceiptAndEraseAllRevisions() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Washer")
        let item = try #require(try h.board.items.first)
        let start = CalendarDate(year: 2026, month: 1, day: 18)
        let check = CalendarDate(year: 2027, month: 6, day: 3)
        func card(_ label: String, serial: String = "Sample serial", end: CalendarDate? = nil) -> MoveAction {
            .homeItem(.init(type: "move.home_item_recorded", moveId: h.moveID, itemId: item.id, roomLabel: label,
                manufacturer: "Example", model: "Example-13", serial: serial, purchasedOn: start, paid: nil, receipt: "Folder B",
                warrantyEndsOn: end ?? check, careOn: check.shifted(-2), careNote: "Check filter"))
        }
        #expect(throws: MoveInputError.reference) { try h.act(card("Pantry")) }
        try h.act(.stage(.delivery))
        try h.act(.condition(item.id, .item, .received, detail: nil, capture: nil))
        #expect(throws: MoveInputError.access) { try h.act(card("Pantry", serial: "Door code 8675")) }
        #expect(throws: MoveInputError.dates) { try h.act(card("Pantry", end: start.shifted(-1))) }
        let old = try h.act(card("Pantry"))
        let current = try h.act(card("Laundry"))
        try h.act(.stage(.closed))
        let b = try h.board
        #expect(b.settledRooms.first?.name == "Laundry")
        #expect(b.settledRooms(matching: "EXAMPLE-13").first?.items.first?.id == item.id)
        #expect(b.settledRooms(matching: "Pantry").isEmpty)
        #expect(b.items.first?.roomId == h.roomID)
        #expect(b.schedule(today: start).contains { $0.id.hasPrefix("care-") })
        #expect(b.schedule(today: start).contains { $0.id.hasPrefix("warranty-") })
        let ics = String(decoding: MoveCalendar(board: b, today: start).export(now: Date()), as: UTF8.self)
        #expect(ics.contains("Check a warranty"))
        #expect(!ics.contains("Washer") && !ics.contains("Sample serial") && !ics.contains("Laundry"))
        #expect(!b.activity.contains { $0.detail?.contains("Sample serial") == true })
        #expect(throws: MoveInputError.reference) { try b.removeHomeDetails(item: item.id, expected: old, context: h.command()) }
        try h.act(.stage(.delivery))
        try h.act(.condition(item.id, .item, .missing, detail: nil, capture: nil))
        #expect(try h.board.settledRooms.isEmpty)
        let report = try #require(try h.board.openIncidents.first)
        let claim = try ClaimDraft(board: h.board, incidentID: report.id)
        #expect(!claim.text.contains("Sample serial"))
        try h.act(.condition(item.id, .item, .received, detail: nil, capture: nil))
        #expect(try h.board.settledRooms.first?.name == "Laundry")
        let purge = try h.board.removeHomeDetails(item: item.id, expected: current, context: h.command())
        try h.store.append(purge)
        #expect(try h.board.settledRooms.first?.name == "Kitchen")
        #expect(try h.board.homeRecords.isEmpty)
        for id in [old, current] {
            let rows = try h.store.envelopes(streamId: id)
            #expect(rows.count == 1)
            if case .subjectDeleted = rows.first?.event {} else { Issue.record("Private card should be purged") }
        }
    }
}
