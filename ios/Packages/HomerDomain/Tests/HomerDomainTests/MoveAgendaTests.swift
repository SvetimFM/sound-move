import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private let jan6 = CalendarDate(year: 2027, month: 1, day: 6)
private struct Apartment {
    let move: MoveProjection
    let homes: [HomeProjection]
    let generator = HLCGenerator()
    let device = UUID()
    var events: [EventEnvelope] = []

    init(_ method: MovePlanSelectedMethod = .rental, day: CalendarDate? = jan6.shifted(4), intent: CaptureIntent? = nil)
        throws
    {
        let start = day.map { DateWindow(earliestOn: $0, latestOn: $0, flexibility: .exact) }
        let trip = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
            dateWindow: start, captureIntent: intent)
        let city = try MoveAddress.locality(city: "Seattle", state: "WA")
        move = trip
        homes = [trip.originHomeId, trip.destinationHomeId].map {
            HomeProjection(id: $0, householdId: trip.householdId, address: city, kind: nil)
        }
        try save(.plan(method, .household, .timing, offer: nil))
        if let day { try save(.book(.delivery, "Unload", day, day)) }
    }
    var board: MoveBoard { .init(move: move, homes: homes, events: events) }
    var agenda: MoveAgenda { board.agenda(today: jan6) }
    @discardableResult mutating func save(_ action: MoveAction) throws -> UUID {
        let event = try board.record(action, context: .init(deviceId: device, hlcGenerator: generator))
        events.append(event)
        return event.streamId
    }
    @discardableResult mutating func review(_ key: String, done: Bool = true) throws -> MoveTask {
        let task = try #require(board.schedule(today: jan6).first { $0.id == key })
        try save(.task(task.completionKey, done: done))
        return task
    }
}

extension MoveAgenda {
    fileprivate func inGroup(_ section: AgendaSection) -> [MoveTask] {
        groups(chronological: false).first { $0.id == section }?.rows ?? []
    }
    fileprivate var top: [String] { inGroup(.first).map(\.id) }
}

@Suite struct MoveAgendaTests {
    private struct Example: Decodable {
        let method: MovePlanSelectedMethod
        let pickup: CalendarDate?
        let today: CalendarDate
        let caption: String?
        let first: [String]
        let done: [String]
    }

    @Test func sameFourMovesCalendarBoundariesAndParkingAsTheGuide() throws {
        let fixtures = try VectorFixtures.decode([Example].self, fromVector: "agenda.json")
        #expect(fixtures.count == 16)
        for ex in fixtures {
            var home = try Apartment(ex.method, day: ex.pickup)
            for key in ex.done { try home.review(key) }
            let board = home.board
            let rows = board.schedule(today: ex.today)
            let agenda = board.agenda(today: ex.today)
            #expect(agenda.caption == ex.caption)
            #expect(agenda.top == ex.first)
            #expect(agenda.top.count <= 3)
            #expect(Set(agenda.completed.map(\.id)) == Set(ex.done))
            let all = agenda.groups(chronological: false).flatMap(\.rows)
            #expect(Set(rows) == Set(all) && rows.count == all.count)
            #expect(agenda.groups(chronological: true).flatMap(\.rows) == rows)
            #expect(board.stage == .planning)
        }
    }

    @Test func rentalCheckUndoReplanAndKeepTheActualDates() throws {
        var home = try Apartment()
        let frozen = home.board
        let before = home.agenda
        #expect(before.top == ["transport", "access", "curb-pickup"])
        #expect(frozen.nextStep(today: jan6).destination == .transport)
        let calendar = MoveCalendar(board: frozen, today: jan6)
        #expect(calendar.excludedPast == 9)
        #expect(!calendar.events.contains { $0.title.contains("Unload") })
        let earlier = before.dated.filter { ($0.due?.description ?? "z") < jan6.description }
        #expect(earlier.count == 9 && earlier.allSatisfy { $0.suggested })
        for task in earlier {
            #expect(task.timelineTiming(today: jan6) == "Start now")
            #expect(task.timelineTiming(today: jan6, reference: true).hasPrefix("Suggested · "))
        }
        #expect(calendar.events == MoveCalendar(board: frozen, today: jan6).events)
        let checked = try home.review("transport")
        let after = home.agenda
        #expect(after.top == ["access", "curb-pickup", "supplies"])
        #expect(after.focus(after: checked, previous: before, chronological: false) == "access")
        #expect(after.completed.count == 1)
        for chronological in [false, true] {
            #expect(before.place("transport", chronological: chronological) != after.place("transport", chronological: chronological))
            let places = after.groups(chronological: chronological).flatMap { group in group.rows.map { group.place($0.id) } }
            #expect(Set(places).count == before.dated.count && places.count == before.dated.count)
        }
        #expect(after.place("no such task", chronological: false) == nil)
        let opened = try home.review("transport", done: false)
        #expect(home.agenda.focus(after: opened, previous: after, chronological: false) == "transport")
        #expect(home.agenda.top == before.top)
        try home.save(.plan(.professional, .household, .timing, offer: nil))
        #expect(home.agenda.top == ["check-shortlist", "compare", "access"])
        #expect(home.board.nextStep(today: jan6).destination == .movers)
        try home.save(.plan(.rental, .household, .timing, offer: nil))
        let later = jan6.shifted(12)
        try home.save(.book(.delivery, "Unload", later, later))
        try home.save(.book(.pickup, "Load", later, later))
        #expect(!home.agenda.active)
        #expect(home.board.stage == .planning)
    }

    @Test func sameDayOverlappingAndEarlierCommitmentsWithoutAMoveDate() throws {
        var home = try Apartment(day: nil)
        #expect(!home.agenda.active)
        let past = jan6.shifted(-1)
        let tomorrow = jan6.shifted(1)
        try home.save(.book(.reminder, "Earlier", past, past))
        try home.save(.book(.reminder, "Open window", past, tomorrow))
        try home.save(.book(.reminder, "Call building", tomorrow, tomorrow))
        try home.save(.utilityDay(.init(home.board, home: .new), jan6))
        let agenda = home.agenda
        #expect(agenda.active && agenda.caption == nil && agenda.top.isEmpty)
        let near = agenda.inGroup(.near)
        #expect(near.count == 3)
        #expect(near.first?.timelineTiming(today: jan6).hasPrefix("Window open · ") == true)
        #expect(near.last?.timelineTiming(today: jan6).contains("Jan 7, 2027") == true)
        let expired = try #require(agenda.inGroup(.earlier).first)
        #expect(expired.timelineTiming(today: jan6) == "Check date · Jan 5, 2027")
        #expect(home.board.nextStep(today: jan6).title == "Open window")
        #expect(agenda.inGroup(.open).contains { $0.id == "transport" })
        try home.save(.stage(.closed))
        #expect(!home.agenda.active && home.board.nextStep(today: jan6).destination == .household)
    }

    @Test func aBuildingConflictInterruptsPreparationAndDoesNotMarkAnything() throws {
        var home = try Apartment()
        var draft = RequirementsDraft(home.board)
        draft.pickup.elevator = true
        draft.delivery.elevator = true
        draft.delivery.truck = .limited
        try home.save(.requirements(draft))
        let checks = home.agenda.inGroup(.first)
        #expect(checks.count == 3)
        #expect(checks[1].elevator == .elevatorOrigin)
        #expect(home.agenda.inGroup(.more).contains { $0.elevator == .elevatorDestination })
        let id = try home.save(.book(.elevatorOrigin, "Lift", jan6, jan6))
        #expect(home.agenda.caption == "Check the dates first")
        #expect(home.agenda.top.isEmpty && !home.board.conflicts.isEmpty)
        let actual = jan6.shifted(4)
        try home.save(.book(.elevatorOrigin, "Lift", actual, actual, replaces: id))
        #expect(home.agenda.caption == "Pickup in 4 days")
        #expect(home.agenda.top[1].hasPrefix("lift-delivery-"))
        #expect(home.board.done.isEmpty)
    }

    @Test func anElevatorConflictAfterTomorrowLeadsBeforeTheInventory() throws {
        var home = try Apartment()
        let day = jan6.shifted(2)
        try home.save(.book(.elevatorOrigin, "Practice lift", day, day))
        let board = home.board
        let primary = board.nextStep(today: jan6)
        #expect(primary.destination == .schedule && primary.id == "timeline.conflict")
        #expect(primary.detail.contains("Practice lift") && primary.detail.contains("2027"))
        #expect(board.prompts(now: jan6.noon(), primary: primary).isEmpty)
        #expect(!board.agenda(today: jan6).inGroup(.more).isEmpty)
        #expect(
            board.agenda(today: jan6).inGroup(.later).allSatisfy { row in
                guard let day = row.due else { return false }
                return CalendarDateMath.daysBetween(jan6, day) > 1
            })
        #expect(board.nextStep(today: jan6.shifted(1)).title == "Practice lift")
    }

    @Test func deliberateStartsEmergenciesAndTruckStayInFront() throws {
        for intent in CaptureIntent.allKnown {
            let home = try Apartment(intent: intent)
            #expect(home.board.nextStep(today: jan6).inventory != nil)
            #expect(home.board.nextStep(today: jan6.shifted(4)).destination == .truck)
        }
        var home = try Apartment()
        let request = try home.save(
            .money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "Extra"))
        #expect(home.board.nextStep(today: jan6).destination == .money)
        #expect(home.board.prompts(now: jan6.noon()).isEmpty)
        try home.save(.issue(request, .submitted, remedy: nil, amount: nil))
        #expect(home.board.firstRequest == nil)
        #expect(home.board.nextStep(today: jan6).destination == .transport)
        #expect(home.board.prompts(now: jan6.noon()).count == 1)
        try home.save(.issue(request, .open, remedy: nil, amount: nil))
        #expect(home.board.firstRequest?.id == request)
        let held = ReleaseReport(
            kind: .noReply, company: nil, basis: .unknown, demanded: nil, offered: nil, paid: nil, note: nil)
        try home.save(.release(held))
        #expect(home.board.nextStep(today: jan6).destination == .issues)
        #expect(home.board.prompts(now: jan6.noon()).count <= 3)
        #expect(home.board.done.isEmpty)
    }

    @Test func protectABrokersCancellationDateAndIndependentChecks() throws {
        var home = try Apartment(.professional)
        let terms = MoveTerms(
            vendor: "Sample Broker", role: .broker, carrier: nil, identifier: nil, quoteType: .binding, total: nil,
            deposit: nil, pickup: nil, delivery: nil, valuation: .unknown, cancellationOn: jan6.shifted(2), terms: nil,
            written: true, surveyed: false, cashOnly: false, blankFields: false)
        let id = try home.save(.offer(terms, kind: .estimate, baseline: nil, document: nil))
        try home.save(.plan(.professional, .household, .timing, offer: id))
        let step = home.board.nextStep(today: jan6)
        #expect(step.title == "Check the cancellation terms")
        #expect(step.detail.contains("Jan 8, 2027") && step.destination == .movers)
        #expect(home.agenda.top == ["check-" + id.uuidString, "agreement-" + id.uuidString, "access"])
        try home.review("cancel-" + id.uuidString)
        #expect(home.board.nextStep(today: jan6).title == home.board.route.title)
        try home.review("check-" + id.uuidString)
        #expect(home.board.nextStep(today: jan6).title.contains("final terms"))
        #expect(!home.board.prompts(now: jan6.noon()).isEmpty)
        try home.save(.money(.extraRequested, .init(amountCents: 5500, currency: "USD"), reason: "Stairs"))
        #expect(home.board.firstRequest != nil)
        #expect(home.board.nextStep(today: jan6).destination == .money)
        #expect(home.board.prompts(now: jan6.noon()).count <= 3)
    }

    @Test func anOpenWindowNeverChoosesADayOrCompletesACheck() throws {
        let cases: [(Int, Int, String?)] = [
            (1, 3, "First possible pickup tomorrow"), (0, 4, "First possible pickup today"),
            (-1, 2, "Inside the pickup window"), (-2, -1, nil),
        ]
        for (start, end, label) in cases {
            var home = try Apartment(day: nil)
            try home.save(.book(.pickup, "Possible pickup", jan6.shifted(start), jan6.shifted(end)))
            #expect(home.agenda.caption == label)
            #expect(home.board.stage == .planning && home.board.done.isEmpty)
            #expect(home.board.pickup?.latestOn == jan6.shifted(end))
        }
    }
}
