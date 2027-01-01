import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct PhoneReminderTests {
    private let seattle = TimeZone(identifier: "America/Los_Angeles")!
    private let springDay = CalendarDate(year: 2028, month: 3, day: 12)
    private let household = UUID()

    @Test func explicitCategoriesCompletionAndDateChange() throws {
        var h = SmallHousehold()
        try h.record(.stage(.closed))
        let id = h.possession("Private item")
        let service = h.today.shifted(7), end = h.today.shifted(55)
        try h.info(id, warranty: end, care: service, every: 1)
        let manual = h.today.shifted(25), meeting = h.today.shifted(9)
        try h.record(.book(.homeCare, "Private appointment", manual, manual))
        try h.record(.book(.utility, "Other name", meeting, meeting))
        func days(_ options: PhoneReminderOptions) -> Set<CalendarDate> {
            PhoneReminderDates(h.board, options: options, today: h.today).days
        }
        #expect(days(.init()).isEmpty)
        #expect(days(.init(service: true)) == [service, manual])
        #expect(days(.init(warranty: true)) == [manual, end])
        #expect(days(.init(timeline: true)) == [meeting])
        let both = PhoneReminderOptions(service: true, warranty: true)
        #expect(days(both) == [service, manual, end])
        let care = try #require(h.board.schedule(today: h.today).first { $0.id.hasPrefix("care-") })
        try h.record(.task(care.id, done: true))
        #expect(days(both) == [manual, end])
        let warranty = try #require(h.board.schedule(today: h.today).first { $0.id.hasPrefix("warranty-") })
        try h.record(.task(warranty.id, done: true))
        #expect(days(both) == [manual])
        try h.info(id, care: h.today.shifted(10))
        #expect(days(both) == [manual, h.today.shifted(10)])
        let old = try h.snapshot(id)
        try h.commit(.erase(old))
        #expect(days(both) == [manual])
    }

    @Test func differentBookingEditsSuspendMoveDatesWithoutLosingIndependentCarePlans() throws {
        var h = SmallHousehold()
        try h.record(.stage(.closed))
        let item = h.possession("Dryer")
        try h.info(item, care: h.today.shifted(15))
        try h.record(.stage(.delivery))
        let date = h.today.shifted(20)
        try h.record(.book(.pickup, "First day", date, date))
        let original = try #require(h.board.bookings.first)
        let before = h.board
        let left = try before.record(.book(.pickup, "A", date.shifted(1), date.shifted(1), replaces: original.id), context: h.context)
        let right = try before.record(.book(.pickup, "B", date.shifted(3), date.shifted(3), replaces: original.id), context: h.context)
        h.events += [right, left]
        let choices = PhoneReminderOptions(service: true, timeline: true)
        let paused = PhoneReminderDates(h.board, options: choices, today: h.today)
        #expect(paused.waitingForDates && paused.days == [h.today.shifted(15)])
        let group = try #require(h.board.competingDates.first)
        try h.record(.chooseBooking(group, keeping: right.streamId))
        let ready = PhoneReminderDates(h.board, options: choices, today: h.today)
        #expect(!ready.waitingForDates && ready.days.contains(date.shifted(3)))
    }

    @Test func atNineInTheSelectedZoneAcrossDSTAndDateLine() throws {
        for name in ["America/Los_Angeles", "America/New_York", "Europe/London", "Asia/Kathmandu", "Pacific/Kiritimati"] {
            let zone = try #require(TimeZone(identifier: name))
            let today = springDay
            let limit = today.noon(zone: zone).addingTimeInterval(-3 * 3600)
            let days: Set = [today.shifted(-1), today, today.shifted(1)]
            let before = PhoneReminderPlan(days: days, household: household, now: limit.addingTimeInterval(-1), zone: zone)
            let after = PhoneReminderPlan(days: days, household: household, now: limit, zone: zone)
            #expect(before.next.map(\.day) == [today, today.shifted(1)])
            #expect(after.next.map(\.day) == [today.shifted(1)] && after.elapsed == 2)
            let first = try #require(before.next.first)
            #expect(first.components.date == limit && first.components.hour == 9 && first.components.timeZone == zone)
            #expect(first.id.hasPrefix(PhoneNotice.prefix) && !first.id.contains(household.uuidString))
            #expect(!first.id.contains(today.description) && before.next.last == after.next.first)
        }
        let start = springDay.shifted(-2).noon(zone: seattle)
        let dates = Set([springDay, springDay.shifted(-1)])
        let a = PhoneReminderPlan(days: dates, household: household, now: start, zone: seattle)
        let other = PhoneReminderPlan(days: dates, household: household, now: start, zone: TimeZone(identifier: "America/New_York")!)
        #expect(a.next[0].id != other.next[0].id)
        #expect(a.next[1].components.date!.timeIntervalSince(a.next[0].components.date!) == 23 * 3600)
        #expect(PhoneNotice.body == "Open your checklist to see what’s coming up." && PhoneNotice.title == "Sound Move")
    }

    @Test func earliestFortyFiveDaysShareOneDeviceBudget() {
        let dates = Set((0..<80).map { springDay.shifted($0) })
        func plan(_ other: Int, _ actor: UUID) -> PhoneReminderPlan {
            .init(days: dates, household: actor, now: springDay.noon(zone: seattle), zone: seattle, otherPending: other)
        }
        let a = plan(0, household)
        let b = plan(25, household)
        #expect(a.next.count == 45 && a.deferred == 34 && a.elapsed == 1)
        #expect(b.next.count == 20 && b.deferred == 59 && Array(a.next.prefix(20)) == b.next)
        #expect(a.next.map(\.day) == (1...45).map { springDay.shifted($0) })
        #expect(Set(a.next.map(\.id)).count == 45)
        #expect(plan(99, household).next.isEmpty)
        #expect(plan(-1, UUID()).next.first?.id != a.next.first?.id)
    }
}
