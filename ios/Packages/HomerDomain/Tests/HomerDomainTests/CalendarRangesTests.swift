import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private struct RangeCase: Decodable {
    let first: CalendarDate
    let last: CalendarDate
    let today: CalendarDate
    let dtend: String
    let visible: Bool
    var window: DateWindow { .init(earliestOn: first, latestOn: last, flexibility: .unknown) }
    var expected: String {
        let start = first.description.replacingOccurrences(of: "-", with: "")
        return "DTSTART;VALUE=DATE:" + start + "\r\nDTEND;VALUE=DATE:" + dtend + "\r\n"
    }
}

private struct CalendarTrip {
    let clock = HLCGenerator()
    let device = UUID()
    let move: MoveProjection
    var records: [EventEnvelope] = []
    init(_ first: DateWindow? = nil) {
        move = .init(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
            dateWindow: first, captureIntent: nil)
    }
    func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    var board: MoveBoard { .init(move: move, events: records) }
    @discardableResult mutating func add(_ action: MoveAction) throws -> UUID {
        let result = try board.record(action, context: context())
        records.append(result)
        return result.streamId
    }
    mutating func select(_ pickup: DateWindow?, _ delivery: DateWindow?) throws {
        let terms = MoveTerms(
            vendor: "Test carrier", role: .carrier, carrier: nil, identifier: "555001", quoteType: .nonbinding,
            total: .init(amountCents: 234569, currency: "USD"), deposit: nil, pickup: pickup, delivery: delivery,
            valuation: .fullValue, cancellationOn: nil, terms: "Private terms", written: true, surveyed: true,
            cashOnly: false, blankFields: false)
        let offer = try add(.offer(terms, kind: .agreed, baseline: nil, document: nil))
        try add(.plan(.professional, .shared, .cost, offer: offer))
    }
    func service(_ start: DateWindow?, _ end: DateWindow?, kind: ReservationTermsKind = .truck) -> ReservationTerms {
        .init(
            vendor: "Test equipment", kind: kind, equipment: "Furniture dolly", fromCity: "Issaquah", toCity: "Tacoma",
            startWindow: start, endWindow: end, coverage: "Optional", hours: nil, workers: nil, total: nil)
    }
}

private let firstMarch = CalendarDate(year: 2027, month: 3, day: 13)
private let arrival = DateWindow(
    earliestOn: firstMarch.shifted(3), latestOn: firstMarch.shifted(6), flexibility: .unknown)
private let collection = DateWindow(earliestOn: firstMarch, latestOn: firstMarch.shifted(2), flexibility: .unknown)

@Suite struct CalendarRangesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func text(_ calendar: MoveCalendar) -> String {
        String(decoding: calendar.export(now: now), as: UTF8.self)
    }

    /// A private all-day export made with the same review path as the app.
    /// The independent reader expects every range, including repeated ones.
    @Test func exportFictionalRemindersForBothClients() throws {
        let spans = try VectorFixtures.decode([RangeCase].self, fromVector: "calendar-ranges.json")
        var trip = CalendarTrip()
        for span in spans {
            try trip.add(.book(.reminder, "Fictional room, 桌子\nATTENDEE: example", span.first, span.last))
        }
        let calendar = MoveCalendar(
            board: trip.board, today: .init(year: 2027, month: 3, day: 14), includeEarlier: true)
        let data = calendar.export(now: now)
        let body = String(decoding: data, as: UTF8.self)
        #expect(calendar.events.count == 14)
        #expect(Set(calendar.events.map(\.id)).count == spans.count)
        #expect(body.components(separatedBy: "BEGIN:VEVENT\r\n").count == 15)
        #expect(!body.contains("Fictional") && !body.contains("ATTENDEE") && !body.contains("桌子"))
        if let path = ProcessInfo.processInfo.environment["HOMER_TEST_CALENDAR"], !path.isEmpty {
            let folder = URL(fileURLWithPath: path, isDirectory: true)
            try data.write(to: folder.appendingPathComponent("phone.ics"), options: .withoutOverwriting)
        }
    }

    @Test func sharedCivilBoundariesApplyToTheWholeWindow() throws {
        let cases = try VectorFixtures.decode([RangeCase].self, fromVector: "calendar-ranges.json")
        #expect(cases.count == 14)
        for c in cases {
            let b = CalendarTrip(c.window).board
            let defaultFile = MoveCalendar(board: b, today: c.today)
            let all = MoveCalendar(board: b, today: c.today, includeEarlier: true)
            let start = try #require(all.events.first { $0.title.contains("loaded items") })
            #expect(start.start == c.first && start.last == c.last)
            #expect(defaultFile.events.contains(start) == c.visible)
            #expect(text(defaultFile).contains(c.expected) == c.visible)
            #expect(text(all).contains(c.expected))
            #expect(all.excludedPast == 0 && all.earlier == defaultFile.excludedPast)
            #expect(all.events.count == defaultFile.events.count + defaultFile.excludedPast)
            #expect(Set(all.events.map(\.id)).count == all.events.count)
        }
    }

    @Test func insideTheSelectedOfferAndAfterOneEndChanges() throws {
        var trip = CalendarTrip()
        try trip.select(collection, arrival)
        let today = firstMarch.shifted(1)
        let old = MoveCalendar(board: trip.board, today: today)
        let found = try #require(old.events.first { $0.title.contains("loaded items") })
        let delivery = try #require(old.events.first { $0.title.contains("at delivery") })
        #expect(found.start == firstMarch && found.last == collection.latestOn)
        #expect(delivery.start == arrival.earliestOn && delivery.last == arrival.latestOn)
        #expect(text(old).contains("DTSTART;VALUE=DATE:20270316\r\nDTEND;VALUE=DATE:20270320"))
        let receipt = try #require(old.events.first { $0.title.contains("receipts") })
        #expect(receipt.start == receipt.last && receipt.last == arrival.latestOn)
        let booked = try trip.add(.book(.pickup, "Our time", today, today))
        let changed = MoveCalendar(board: trip.board, today: today)
        let pickup = try #require(changed.events.first { $0.id == found.id })
        #expect(pickup.start == today && pickup.last == today)
        #expect(changed.events.contains(delivery))
        try trip.add(.delete(booked))
        let restored = MoveCalendar(board: trip.board, today: today)
        #expect(restored.events == old.events)
        try trip.add(.book(.pickup, "Changed", today.shifted(2), today.shifted(2)))
        let check = MoveCalendar(board: trip.board, today: today)
        #expect(check.hasConflicts && !check.blocked)
        #expect(!text(check).contains("Test carrier"))
        try trip.add(.task("pickup", done: true))
        #expect(
            !MoveCalendar(board: trip.board, today: today, includeEarlier: true).events.contains { $0.id == found.id })
        #expect(trip.board.stage == .planning && trip.board.delivery == arrival)
    }

    @Test func bookedLiftsAndCurrentEquipmentKeepTheirEndWithoutLeakingLabels() throws {
        for kind in ReservationTermsKind.allKnown {
            var trip = CalendarTrip(collection)
            let old = try trip.add(
                .reservation(trip.service(collection, nil, kind: kind), supersedes: nil, document: nil))
            let next = trip.service(collection, arrival, kind: kind)
            try trip.add(.reservation(next, supersedes: old, document: nil))
            let lift = try trip.add(.book(.elevatorOrigin, "Test building", firstMarch.shifted(-2), firstMarch))
            let line = "Fictional suite\nATTENDEE: 555" + String(repeating: "ó", count: 51)
            try trip.add(.book(.elevatorOrigin, line, firstMarch, firstMarch.shifted(3), replaces: lift))
            let before = trip.board
            let today = firstMarch.shifted(1)
            let calendar = MoveCalendar(board: before, today: today)
            let service = calendar.events.filter {
                $0.title == "Move · " + kind.startLabel || $0.title == "Move · " + kind.endLabel
            }
            #expect(service.first?.title != service.last?.title)
            #expect(service.count == 2)
            #expect(service.first?.start == firstMarch && service.first?.last == firstMarch.shifted(2))
            #expect(service.last?.start == arrival.earliestOn && service.last?.last == arrival.latestOn)
            let file = text(calendar)
            #expect(file.contains("DTSTART;VALUE=DATE:20270313\r\nDTEND;VALUE=DATE:20270317"))
            for secret in [
                "Test", "Fictional", "ATTENDEE", "Issaquah", "Tacoma", "Furniture", old.uuidString,
                before.move.id.uuidString,
            ] {
                #expect(!file.contains(secret))
            }
            let labeled = MoveCalendar(board: before, today: today, includeLabels: true)
            let visible = text(labeled)
            #expect(visible.contains("Test equipment") && visible.contains("Fictional suite"))
            #expect(!visible.contains("\r\nATTENDEE:") && !visible.contains("Test building"))
            #expect(visible.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })
            #expect(calendar.events.map(\.id) == labeled.events.map(\.id))
            #expect(trip.board.done == before.done && trip.board.entries == before.entries)
        }
    }

    @Test func noFileFromAConflictOrAnEmptySelection() throws {
        var trip = CalendarTrip()
        let noDates = MoveCalendar(board: trip.board, today: firstMarch)
        #expect(noDates.excludedUndated > 0 && noDates.events.isEmpty)
        #expect(text(noDates).isEmpty)
        let id = try trip.add(.book(.parkingOrigin, "Initial", firstMarch, firstMarch))
        let before = trip.board
        try trip.add(.book(.parkingOrigin, "Revision", firstMarch, firstMarch.shifted(1), replaces: id))
        trip.records.append(
            try before.record(
                .book(.parkingOrigin, "Other", firstMarch, firstMarch.shifted(2), replaces: id), context: trip.context()
            ))
        let conflict = MoveCalendar(board: trip.board, today: firstMarch, includeLabels: true, includeEarlier: true)
        #expect(conflict.blocked && conflict.hasConflicts && text(conflict).isEmpty)
        let options = try #require(trip.board.competingDates.first)
        try trip.add(.chooseBooking(options, keeping: trip.records[1].streamId))
        let later = MoveCalendar(board: trip.board, today: firstMarch.shifted(3))
        #expect(!later.blocked && later.earlier == 1 && later.events.isEmpty && text(later).isEmpty)
        let all = MoveCalendar(board: trip.board, today: firstMarch.shifted(3), includeEarlier: true)
        #expect(!all.blocked && all.events.count == 1 && all.events.first?.last == firstMarch.shifted(1))
    }

    @Test func aReviewedCalendarBelongsToOneHouseholdOneDayAndOneSetOfVisibleOptions() throws {
        var trip = CalendarTrip(collection)
        try trip.select(collection, arrival)
        let board = trip.board
        let original = MoveCalendar.Review(board: board, today: firstMarch)
        #expect(original == MoveCalendar.Review(board: trip.board, today: firstMarch))
        #expect(original != MoveCalendar.Review(board: trip.board, today: firstMarch.shifted(1)))
        #expect(original != MoveCalendar.Review(board: CalendarTrip(collection).board, today: firstMarch))
        let id = try trip.add(.book(.reminder, "Fictional inspection", firstMarch, firstMarch.shifted(1)))
        let second = MoveCalendar.Review(board: trip.board, today: firstMarch)
        #expect(second != original)
        let saved = MoveCalendar(review: second, includeLabels: true)
        #expect(text(saved).contains("Fictional inspection"))
        #expect(!text(MoveCalendar(review: second)).contains("Fictional inspection"))
        #expect(!text(MoveCalendar(review: original, includeLabels: true)).contains("Fictional inspection"))
        try trip.add(.book(.reminder, "Next review", firstMarch, firstMarch.shifted(1), replaces: id))
        let current = MoveCalendar.Review(board: trip.board, today: firstMarch)
        #expect(current != second)
        #expect(!text(saved).contains("Next review"))
        #expect(!text(MoveCalendar(review: current)).contains("Next review"))
        #expect(text(MoveCalendar(review: current, includeLabels: true)).contains("Next review"))
        try trip.add(.task("delivery", done: true))
        #expect(current != MoveCalendar.Review(board: trip.board, today: firstMarch))
    }

    @Test func unrepresentableEndIsNeverWrittenAndCalendarDoesNotRequestNotifications() {
        let far = CalendarDate(year: 9999, month: 12, day: 31)
        let final = CalendarTrip(.init(earliestOn: far, latestOn: far, flexibility: .exact)).board
        let filtered = MoveCalendar(board: final, today: firstMarch)
        #expect(filtered.excludedInvalid == 1)
        #expect(!text(filtered).contains("100000101"))
        let board = CalendarTrip(collection).board
        let options = PhoneReminderOptions(timeline: true)
        let before = PhoneReminderDates(board, options: options, today: firstMarch)
        let day = MoveCalendar(board: board, today: firstMarch)
        let file = text(day)
        #expect(file.contains("CLASS:PRIVATE\r\nTRANSP:TRANSPARENT"))
        for key in [
            "BEGIN:VALARM", "ATTENDEE:", "METHOD:", "LOCATION:", "DESCRIPTION:", "RRULE:", "ORGANIZER:", "TZID=",
        ] {
            #expect(!file.contains(key))
        }
        #expect(before == PhoneReminderDates(board, options: options, today: firstMarch))
    }
}
