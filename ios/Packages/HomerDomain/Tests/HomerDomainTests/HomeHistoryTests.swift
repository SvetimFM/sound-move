import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

struct SmallHousehold {
    let clock = HLCGenerator()
    let device = UUID()
    let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                              dateWindow: nil, captureIntent: nil)
    let today = CalendarDate(year: 2028, month: 1, day: 31)
    let room = UUID()
    var events: [EventEnvelope] = []
    var items: [ItemProjection] = []
    var board: MoveBoard {
        .init(move: move, items: items, events: events.reversed() + events)
    }
    var context: CommandContext { .init(deviceId: device, hlcGenerator: clock, occurredAt: today.noon()) }
    @discardableResult mutating func possession(_ text: String, _ count: Int = 1, later: Bool = true) -> UUID {
        let shape = InventoryLine(text, quantity: count)
        let id = UUID()
        items.append(.init(id: id, householdId: move.householdId, homeId: later ? move.destinationHomeId : move.originHomeId,
            roomId: room, label: text, category: .appliance, quantity: count, quantityIsEstimate: false,
            volumeRange: shape.volume, weightRange: shape.weight, dimensionRange: nil, fragile: false,
            disassemblyNotes: nil, disposition: .move))
        return id
    }
    func snapshot(_ id: UUID) throws -> HomeSnapshot { try #require(board.homeSnapshot(id)) }
    mutating func record(_ action: MoveAction) throws {
        events.append(try board.record(action, context: context))
    }
    mutating func commit(_ change: HomeChange) throws {
        events += try change.entries(on: board, context: context)
    }
    mutating func raw(_ event: HomerEvent) throws {
        events.append(try board.privateEntry(event, context: context))
    }
    mutating func info(_ id: UUID, room: String = "Kitchen", warranty: CalendarDate? = nil, care: CalendarDate? = nil,
                       every: Int? = nil, serial: String = "PRIVATE-01", model: String = "Element 4") throws {
        var edit = try HomeCardEdit(snapshot(id))
        edit.fields.room = room
        edit.fields.model = model
        edit.fields.manufacturer = "Example"
        edit.fields.serial = serial
        edit.fields.warranty = warranty
        edit.fields.care = care
        edit.fields.intervalMonths = every
        edit.fields.note = "Private care note"
        edit.fields.receipt = "Private drawer"
        edit.fields.purchased = today.shifted(-100)
        edit.fields.price = "1234.57"
        try commit(.edit(edit))
    }
}

@Suite struct HomeHistoryTests {
    @Test(arguments: [(1900, 28), (2000, 29), (2027, 28), (2028, 29), (2100, 28)])
    func endOfJanuaryClampsToFebruary(_ year: Int, _ last: Int) throws {
        let start = CalendarDate(year: year, month: 1, day: 31)
        let result = try CalendarDateMath.addingMonths(1, to: start)
        #expect(result == CalendarDate(year: year, month: 2, day: last))
        #expect(try CalendarDateMath.addingMonths(12, to: start) == CalendarDate(year: year+1, month: 1, day: 31))
    }

    @Test func longIntervalsAndInvalidDates() throws {
        let day = CalendarDate(year: 2028, month: 2, day: 29)
        #expect(try CalendarDateMath.addingMonths(120, to: day) == CalendarDate(year: 2038, month: 2, day: 28))
        #expect(try CalendarDateMath.addingMonths(3, to: day) == CalendarDate(year: 2028, month: 5, day: 29))
        for period in [-1, 0, 121] {
            #expect(throws: HomeRecordError.invalidDate) { try CalendarDateMath.addingMonths(period, to: day) }
        }
        for bad in [CalendarDate(year: 9999, month: 12, day: 1), .init(year: 2028, month: 4, day: 31)] {
            #expect(throws: HomeRecordError.invalidDate) { try CalendarDateMath.addingMonths(1, to: bad) }
        }
    }

    @Test func oldRecordsAndChecklistMarksUpgradeWithoutLosingAnUnrelatedEdit() throws {
        var h = SmallHousehold()
        let id = h.possession("Heater")
        try h.record(.stage(.closed))
        for label in ["Laundry", "Kitchen"] {
            let card = MoveHomeItemRecorded(type: "move.home_item_recorded", moveId: h.move.id, itemId: id,
                roomLabel: label, manufacturer: nil, model: nil, serial: nil, purchasedOn: nil, paid: nil,
                receipt: nil, warrantyEndsOn: nil, careOn: h.today, careNote: nil)
            let data = try HomerJSON.encoder.encode(card)
            var bytes = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            for name in ["seriesId", "previousIds", "intervalMonths"] { bytes.removeValue(forKey: name) }
            let decoded = try HomerJSON.decoder.decode(MoveHomeItemRecorded.self, from: JSONSerialization.data(withJSONObject: bytes))
            #expect(decoded == card)
            try h.raw(.moveHomeItemRecorded(decoded))
        }
        try h.raw(.moveTaskChanged(.init(type: "move.task_changed", moveId: h.move.id,
                                        key: "care-\(id.uuidString)-\(h.today)", done: true)))
        let first = try h.snapshot(id)
        #expect(first.history.versions.count == 1 && first.room == "Kitchen" && first.careChecked)
        let task = try #require(h.board.schedule(today: h.today).first { $0.id.hasPrefix("care-") })
        #expect(task.done)
        var change = HomeCardEdit(first)
        change.fields.model = "Kit B"
        try h.commit(.edit(change))
        let preserved = try h.snapshot(id)
        #expect(preserved.careChecked && preserved.history.cards.count == 3)
        try h.record(.task(task.id, done: false))
        let unchecked = try h.snapshot(id)
        #expect(!unchecked.careChecked && !preserved.matches(h.board))
        var next = HomeCardEdit(unchecked)
        next.fields.care = h.today.shifted(3)
        try h.commit(.edit(next))
        #expect(throws: HomeRecordError.stale) { try h.record(.task(task.id, done: true)) }
        let beforeErase = try h.snapshot(id)
        try h.commit(.erase(beforeErase))
        #expect(h.board.homeRecords.isEmpty)
        try h.info(id, care: h.today)
        #expect(try !h.snapshot(id).careChecked)
    }

    @Test func pendingWorkOnlyCountsCompleteGroupsAndNeverCountsABoxTwice() throws {
        var h = SmallHousehold()
        let pair = h.possession("Small appliances", 3, later: false)
        let item = h.possession("One fridge", 1, later: false)
        try h.record(.stage(.delivery))
        try h.record(.condition(pair, .item, .countedDelivery, detail: "Check again", capture: nil,
                                tally: .init(expected: 3, present: 2, damaged: 1, missing: 0)))
        try h.record(.condition(item, .item, .received, detail: nil, capture: nil))
        try h.record(.stage(.closed))
        let other = h.possession("Dishwasher")
        let spare = h.possession("Spare")
        try h.info(item, room: "Kitchen", warranty: h.today.shifted(30), care: h.today.shifted(-1))
        try h.info(other, room: "kitchen", warranty: h.today.shifted(31), care: h.today)
        try h.info(spare, room: "Office", care: h.today.shifted(8))
        let digest = HomeOverview(h.board, today: h.today)
        #expect(digest.total == 3 && digest.delivered == 1 && digest.acquired == 2 && digest.rooms == 2)
        #expect(digest.hasWarrantyDate == 2 && digest.needsWarrantyReview == 1 && digest.carePlans == 3)
        #expect(digest.pending.map(\.needsAttention) == [true, true, false, true, false])
        #expect(digest.pending.map(\.title).prefix(2) == ["Service overdue", "Service due today"])
        #expect(h.board.prompts(now: h.today.noon()).count <= 3)
        #expect(try !h.snapshot(pair).atHome)
        try h.record(.task(digest.pending[0].id, done: true))
        #expect(HomeOverview(h.board, today: h.today).pending.count == 4)
        let fridge = try h.snapshot(item)
        #expect(fridge.careChecked && fridge.history.jobs.isEmpty)
    }

    @Test func identicallyNamedPossessionsHaveDifferentRemindersAndOpenTheirOwnHistory() throws {
        var h = SmallHousehold()
        try h.record(.stage(.closed))
        let ids = [h.possession("Speaker"), h.possession("Speaker")]
        for id in ids { try h.info(id, care: h.today) }
        let prompts = h.board.prompts(now: h.today.noon())
        #expect(prompts.count == 2 && Set(prompts.map(\.id)).count == 2)
        let reminders = h.board.schedule(today: h.today).filter { $0.id.hasPrefix("care-") }
        #expect(Set(reminders.compactMap(\.homeItemID)) == Set(ids))
        let mark = try #require(reminders.first { $0.homeItemID == ids[0] })
        try h.record(.task(mark.id, done: true))
        #expect(try h.snapshot(ids[0]).careChecked)
        #expect(try !h.snapshot(ids[1]).careChecked)
    }

    @Test func moveAgainIsAvailableWithOnlyLaterPossessions() throws {
        var h = SmallHousehold()
        try h.record(.stage(.closed))
        h.possession("Unconfirmed", later: false)
        #expect(!h.board.canReviewNextMove)
        let later = h.possession("New chair")
        #expect(h.board.canReviewNextMove)
        let copy = NextMoveReview(h.board)
        #expect(copy.lines.map(\.id) == [later] && copy.lines[0].afterMove)
        try h.record(.stage(.planning))
        #expect(!h.board.canReviewNextMove)
    }

    @Test func missingPredecessorDoesNotLetAnyoneSupersedeOrRepeatPhantomWork() throws {
        var h = SmallHousehold()
        let item = h.possession("Washer")
        try h.record(.stage(.closed))
        try h.info(item, care: h.today, every: 1)
        var service = try HomeWork(h.snapshot(item), today: h.today)
        service.care = .repeatInterval
        service.confirmed = true
        try h.commit(.service(service))
        let original = h.events
        h.events.remove(at: 2)
        let incomplete = try h.snapshot(item)
        #expect(incomplete.history.incomplete && incomplete.history.current == nil)
        #expect(throws: HomeRecordError.incomplete) { try h.info(item) }
        #expect(NextMoveReview(h.board).lines.isEmpty)
        h.events = original.reversed()
        #expect(try !h.snapshot(item).history.unsettled)
    }
}
