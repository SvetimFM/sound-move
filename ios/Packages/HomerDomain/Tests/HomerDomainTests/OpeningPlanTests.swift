import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct OpeningPlanTests {
    private let day = CalendarDate(year: 2028, month: 2, day: 29)
    private var pickup: DateWindow { .init(earliestOn: day, latestOn: day, flexibility: .exact) }

    private func make(
        _ start: MoveOpening.Start, _ date: DateWindow? = nil, unload: CalendarDate? = nil,
        to: String = "Seattle, WA"
    ) throws -> MoveBoard {
        let first = try MoveAddress.locality(city: "Seattle, WA")
        let last = try MoveAddress.locality(city: to)
        let household = UUID()
        let cmd = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        let opening = try MoveOpening(
            household: household, origin: first, destination: last, date: date,
            sameDay: unload, start: start, context: cmd)
        let again = try MoveOpening(
            household: household, origin: first, destination: last, date: date,
            sameDay: unload, start: start, context: cmd)
        let ids = opening.events.map(\.id)
        #expect(ids == again.events.map(\.id) && Set(ids).count == ids.count)
        #expect(Set(opening.events.map(\.hlc)).count == ids.count)
        guard case .moveCreated(let move) = opening.events[2].event else { throw MoveInputError.invalid }
        let trip = MoveProjection(
            id: opening.id, householdId: household, originHomeId: move.originHomeId,
            destinationHomeId: move.destinationHomeId, dateWindow: move.dateWindow,
            captureIntent: move.captureIntent)
        let homes = [
            HomeProjection(id: move.originHomeId, householdId: household, address: first, kind: nil),
            HomeProjection(id: move.destinationHomeId, householdId: household, address: last, kind: nil),
        ]
        return .init(move: trip, homes: homes, events: opening.events.reversed())
    }

    @Test func planRequiresExplicitMethodAndRespectsTheOtherChoices() throws {
        var answer = OpeningPlan()
        #expect(throws: MethodError.select) { try answer.start() }
        #expect(answer.packing == .household && answer.priority == .cost)
        for method in MovePlanSelectedMethod.allKnown {
            for packing in MovePlanSelectedPacking.allKnown {
                for priority in MovePlanSelectedPriority.allKnown {
                    answer.method = method
                    answer.packing = packing
                    answer.priority = priority
                    let board = try make(answer.start())
                    #expect(board.plan?.method == method && board.plan?.priority == priority)
                    #expect(board.plan?.packing == packing && board.plan?.preferences == nil)
                    #expect(board.move.captureIntent == nil && board.pickup == nil && board.delivery == nil)
                    #expect(board.offers.isEmpty && board.reservations.isEmpty && board.charges.isEmpty)
                    #expect(board.items.isEmpty && board.rooms.isEmpty && board.done.isEmpty)
                    let prompt = board.nextStep(today: day)
                    #expect(prompt.destination == (method == .professional ? .movers : .transport))
                    #expect(board.schedule(today: day).contains { $0.id == "check-shortlist" } == board.usesMover)
                    #expect(board.schedule(today: day).contains { $0.id == "supplies" } == (packing != .mover))
                }
            }
        }
        for bad in [
            MoveOpening.Start.plan(.unrecognized("test"), .household, .cost),
            .plan(.rental, .unrecognized("unknown"), .timing), .plan(.container, .shared, .unrecognized("unknown")),
        ] {
            #expect(throws: MethodError.blocked) { try make(bad) }
        }
    }

    @Test func allFirstStepsLeaveDeliveryOpenUnlessConfirmed() throws {
        let report = ReleaseReport(
            kind: .noReply, company: nil, basis: .unknown, demanded: nil, offered: nil, paid: nil, note: nil)
        let stamp = try CrewStamp.capture(.work, now: day.noon(), zone: .gmt)
        let options: [MoveOpening.Start] = [
            .reviewMover, .plan(.professional, .shared, .convenience),
            .extra(.init(amountCents: 15000, currency: "USD"), reason: nil), .release(report), .crew(stamp),
        ]
        for choice in options + CaptureIntent.allKnown.map(MoveOpening.Start.inventory) {
            for confirmation in [nil, day] {
                let b = try make(choice, pickup, unload: confirmation, to: "Portland, OR")
                #expect(b.route == .interstate && b.pickup == pickup && b.delivery?.earliestOn == confirmation)
                #expect(b.bookings.count == (confirmation == nil ? 0 : 1))
                #expect(b.stage == .planning && b.done.isEmpty && MoveBalance(b).paidCents == 0)
                let now = day.shifted(-4)
                let focus = b.nextStep(today: now)
                switch choice {
                case .inventory(let intent):
                    #expect(b.move.captureIntent == intent && focus.inventory != nil)
                case .reviewMover: #expect(focus.destination == .movers)
                case .plan: #expect(focus.title == b.route.title && focus.destination == .movers)
                case .extra: #expect(focus.destination == .money && b.charges.count == 1)
                case .release: #expect(focus.destination == .issues && b.releases.count == 1)
                case .crew: #expect(b.crewLogs.count == 1)
                }
                if case .plan = choice { #expect(b.plan?.method == .professional) } else { #expect(b.plan == nil) }
            }
        }
    }

    @Test func shortMoveSameDayIsTwoDatesAndDoesNotBookAnything() throws {
        let today = day.shifted(-4)
        for same in [nil, day] {
            let b = try make(.plan(.rental, .household, .timing), pickup, unload: same)
            let rows = b.schedule(today: today)
            #expect(b.nextStep(today: today).destination == .transport)
            // A saved date on iPhone has its own editable time check,
            // separate from inspecting the goods and reconciling receipts.
            let basic = rows.filter { $0.bookingID == nil }
            #expect(basic.count == 16)
            let open = Set(basic.filter { $0.due == nil }.map(\.id))
            let deliveryTasks: Set<String> = ["curb-delivery", "post-delivery", "delivery", "receipts", "services-new"]
            #expect(open == (same == nil ? deliveryTasks : []))
            let whenDue = Set(basic.filter { $0.due == day }.map(\.id))
            #expect(whenDue == (same == nil ? ["pickup"] : ["pickup", "delivery", "receipts"]))
            let appointments = rows.filter { $0.bookingID != nil }
            #expect(appointments.map(\.title) == (same == nil ? [] : ["Check the delivery time"]))
            #expect(appointments.allSatisfy { $0.due == day && !$0.done })
            let calendar = MoveCalendar(board: b, today: today)
            #expect(calendar.excludedUndated == open.count)
            let due = calendar.events.filter { $0.start == day }
            #expect(due.count == whenDue.count + appointments.count)
            #expect(due.allSatisfy { $0.last == day && !$0.title.contains("Seattle") })
            #expect(due.contains { $0.title == "Move · Delivery" } == (same != nil))
            #expect(b.reservations.isEmpty && b.entries.count == (same == nil ? 1 : 2))
            let later = day.shifted(1)
            let edit = try b.record(
                .book(.delivery, "New day", later, later),
                context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
            let changed = MoveBoard(move: b.move, events: b.entries + [edit])
            #expect(changed.pickup == pickup && changed.delivery?.earliestOn == later)
        }
    }

    @Test func readBackTheDatesSeparatelyUnlessBothAreExact() throws {
        let next = day.shifted(1)
        let later = DateWindow(earliestOn: next, latestOn: next, flexibility: .exact)
        let rough = DateWindow(earliestOn: day, latestOn: day, flexibility: .flexible)
        let open = DateWindow(earliestOn: day, latestOn: next, flexibility: .unknown)
        #expect(
            OpeningDays.summary(pickup: pickup, delivery: later) == "Pickup · Feb 29, 2028 · Delivery · Mar 1, 2028")
        #expect(OpeningDays.summary(pickup: nil, delivery: later) == "Pickup open · Delivery · Mar 1, 2028")
        #expect(
            OpeningDays.summary(pickup: rough, delivery: rough)
                == "Pickup around Feb 29, 2028 · Delivery around Feb 29, 2028")
        #expect(OpeningDays.summary(pickup: open, delivery: nil)?.contains("check dates") == true)
        #expect(open.planningLabel.hasSuffix("Check dates"))
        #expect(later.planningLabel == "Mar 1, 2028" && rough.planningLabel == "Around Feb 29, 2028")
    }

    @Test func onlyOneExactDaySurvives() throws {
        var chosen = OpeningDays(today: day)
        chosen.sameDay = true
        #expect(chosen.summary == nil && chosen.delivery == nil)
        chosen.hasDate = true
        chosen.sameDay = true
        #expect(chosen.summary == "Pickup around Feb 29, 2028 · Delivery open")
        chosen.flexibility = .exact
        #expect(chosen.summary == "Pickup · Feb 29, 2028 · Delivery open")
        chosen.sameDay = true
        #expect(chosen.summary == "Pickup and delivery · Feb 29, 2028")
        chosen.selected = day
        #expect(chosen.delivery == day)
        chosen.selected = day.shifted(1)
        chosen.selected = day
        #expect(!chosen.sameDay && chosen.delivery == nil)
        chosen.sameDay = true
        chosen.flexibility = .flexible
        chosen.flexibility = .exact
        #expect(!chosen.sameDay)
        chosen.sameDay = true
        chosen.hasDate = false
        chosen.hasDate = true
        #expect(!chosen.sameDay)
        let bad = CalendarDate(year: 2027, month: 2, day: 29)
        for invalid in [
            nil, DateWindow(earliestOn: day, latestOn: day, flexibility: .flexible),
            .init(earliestOn: day, latestOn: day, flexibility: .unknown),
            .init(earliestOn: day, latestOn: day, flexibility: .unrecognized("later")),
            .init(earliestOn: day, latestOn: day.shifted(1), flexibility: .exact),
            .init(earliestOn: bad, latestOn: bad, flexibility: .exact),
        ] {
            #expect(throws: MoveInputError.dates) { try make(.reviewMover, invalid, unload: day) }
        }
        #expect(throws: MoveInputError.dates) { try make(.reviewMover, pickup, unload: day.shifted(-1)) }
        chosen.selected = bad
        chosen.sameDay = true
        #expect(chosen.delivery == nil)
        #expect(throws: MoveInputError.dates) { try make(.reviewMover, chosen.pickup) }
    }

    @Test func localEveningAndBothClockChangesStayCivil() throws {
        let zone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        for value in [
            CalendarDate(year: 2026, month: 12, day: 31), .init(year: 2027, month: 3, day: 14),
            .init(year: 2027, month: 11, day: 7), day,
        ] {
            let instant = value.noon(zone: zone).addingTimeInterval(11 * 3600 + 59 * 60)
            let nearMidnight = CalendarDate.civil(instant, zone: zone)
            #expect(nearMidnight == value && CalendarDate.civil(instant, zone: .gmt) != value)
            var setup = OpeningDays(today: nearMidnight)
            setup.hasDate = true
            setup.flexibility = .exact
            setup.sameDay = true
            let result = try make(.plan(.rental, .household, .cost), setup.pickup, unload: setup.delivery)
            #expect(result.delivery == setup.pickup && result.pickup?.earliestOn == value)
        }
    }
}
