import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct OpeningStoreTests {
    private let clock = HLCGenerator()
    private let device = UUID()
    private let day = CalendarDate(year: 2027, month: 1, day: 10)
    private var date: DateWindow { .init(earliestOn: day, latestOn: day, flexibility: .exact) }
    private func cmd() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    private func seed(_ store: HouseholdStore) throws -> UUID {
        let create = try Commands.createHousehold(context: cmd())
        try store.append(create)
        return create[0].householdId
    }
    private func plan(
        _ h: UUID, _ context: CommandContext, _ sameDay: Bool = true,
        start: MoveOpening.Start = .plan(.rental, .shared, .timing),
        to: String = "Seattle, WA"
    ) throws -> MoveOpening {
        try MoveOpening(
            household: h, origin: MoveAddress.locality(city: "Seattle, WA"),
            destination: MoveAddress.locality(city: to),
            date: date, sameDay: sameDay ? day : nil, start: start, context: context)
    }

    @Test func failingTheLastWriteRollsBackEverythingAndRetrySurvivesRestart() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("test.sqlite").path
        let store = try HouseholdStore(path: path)
        let h = try seed(store)
        let probe = try DatabaseQueue(path: path)
        let context = cmd()
        let opening = try plan(h, context)
        try probe.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER failDate BEFORE INSERT ON events WHEN NEW.type='move.booking_recorded'
                    BEGIN SELECT RAISE(ABORT,'No delivery day'); END
                    """)
        }
        #expect(throws: DatabaseError.self) { try store.saveOpening(opening) }
        #expect(try store.eventCount() == 1)
        #expect(try store.moves().isEmpty)
        #expect(try store.homes().isEmpty)
        try probe.write { try $0.execute(sql: "DROP TRIGGER failDate") }
        try store.saveOpening(opening)
        try store.saveOpening(plan(h, context))
        let restart = try HouseholdStore(path: path)
        let board = try #require(try restart.moveBoard(id: opening.id))
        #expect(try restart.homes().count == 2)
        #expect(try restart.moves().count == 1)
        #expect(try restart.eventCount() == 6)
        #expect(board.plan?.packing == .shared && board.plan?.method == .rental && board.plan?.priority == .timing)
        #expect(board.pickup == date && board.delivery == date && board.bookings.count == 1)
        #expect(board.route == .washington && board.reservations.isEmpty && board.stage == .planning)
        #expect(board.nextStep(today: .init(year: 2027, month: 1, day: 6)).destination == .transport)
        let removal = try restart.reviewMoveRemoval(opening.id, in: h)
        try restart.removeMove(removal, context: cmd())
        let remaining = try restart.eventCount()
        #expect(throws: MoveInputError.reference) { try restart.saveOpening(opening) }
        #expect(try restart.eventCount() == remaining)
        #expect(try restart.moves().isEmpty)
        #expect(try restart.homes().isEmpty)
    }

    @Test func aRetryCannotAddAnUnreviewedDateRecordOrRouteToAnExistingMove() throws {
        let store = try HouseholdStore()
        let h = try seed(store)
        let context = cmd()
        let opening = try plan(h, context, false)
        try store.saveOpening(opening)
        try store.saveOpening(opening)
        let count = try store.eventCount()
        for changed in [
            try plan(h, context), try plan(h, context, false, to: "Portland, OR"),
            try plan(h, context, false, start: .plan(.professional, .mover, .cost)),
            try plan(h, context, false, start: .extra(.init(amountCents: 20000, currency: "USD"), reason: nil)),
            try plan(UUID(), cmd()),
        ] {
            #expect(throws: MoveInputError.reference) { try store.saveOpening(changed) }
        }
        #expect(try store.eventCount() == count)
        let board = try #require(try store.moveBoard(id: opening.id))
        #expect(board.delivery == nil && board.plan?.method == .rental)
        #expect(board.route == .washington && board.charges.isEmpty)
        let second = try plan(h, cmd(), false, start: .reviewMover)
        try store.saveOpening(second)
        #expect(throws: MoveInputError.reference) { try store.saveOpening(plan(h, context)) }
        #expect(try store.moves().count == 2)
    }

    @Test func changesAndRemovedDaysCannotReappearOnRetry() throws {
        for change in ["remove", "rebook", "plan"] {
            let store = try HouseholdStore()
            let h = try seed(store)
            let opening = try plan(h, cmd())
            try store.saveOpening(opening)
            let board = try #require(try store.moveBoard(id: opening.id))
            let booking = try #require(board.bookings.first)
            let tomorrow = CalendarDate(year: 2027, month: 1, day: 11)
            let action: MoveAction =
                switch change {
                case "remove": .delete(booking.id)
                case "rebook": .book(.delivery, "Later", tomorrow, tomorrow)
                default: .plan(.selfMove, .household, .cost, offer: nil)
                }
            try store.saveMoveAction(action, moveID: opening.id, householdID: h, context: cmd(), custody: cmd())
            let count = try store.eventCount()
            #expect(throws: MoveInputError.reference) { try store.saveOpening(opening) }
            #expect(try store.eventCount() == count)
            let newest = try #require(try store.moveBoard(id: opening.id))
            #expect(newest.pickup == date)
            switch change {
            case "remove": #expect(newest.delivery == nil)
            case "rebook": #expect(newest.delivery?.earliestOn == tomorrow)
            default: #expect(newest.plan?.method == .selfMove)
            }
        }
    }

    @Test func anUrgentReportOnlyKeepsTheTwoDatesAndItsOwnRecord() throws {
        let store = try HouseholdStore()
        let h = try seed(store)
        let report = ReleaseReport(
            kind: .noReply, company: nil, basis: .unknown, demanded: nil, offered: nil, paid: nil, note: nil)
        let first = try plan(h, cmd(), start: .release(report))
        try store.saveOpening(first)
        try store.saveOpening(first)
        let board = try #require(try store.moveBoard(id: first.id))
        #expect(board.plan == nil && board.releases.count == 1 && board.delivery == date && board.pickup == date)
        #expect(board.nextStep(today: day).destination == .issues)
        let row = try #require(board.releases.first)
        try store.saveMoveAction(.delete(row.id), moveID: first.id, householdID: h, context: cmd(), custody: cmd())
        #expect(throws: MoveInputError.reference) { try store.saveOpening(first) }
        #expect(try store.moveBoard(id: first.id)?.releases.isEmpty == true)
    }
}
