import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct WeekdayChangeTests {
    let leap = CalendarDate(year: 2028, month: 2, day: 29)
    let sample = "We need to shift pickup from Tuesday to Wednesday."
    private func exact(_ date: CalendarDate) -> DateWindow {
        .init(earliestOn: date, latestOn: date, flexibility: .exact)
    }

    @Test func realProductExampleWaitsForTheWeekAndSurfacesElevatorConflict() throws {
        let id = UUID()
        let move = MoveProjection(id: id, householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                                  dateWindow: exact(leap), captureIntent: nil)
        let clock = HLCGenerator()
        func context() -> CommandContext { .init(deviceId: id, hlcGenerator: clock) }
        let lift = try MoveBoard(move: move).record(.book(.elevatorOrigin, "Building elevator", leap, leap), context: context())
        let board = MoveBoard(move: move, events: [lift])
        let request = "Hello,\n\n" + sample + "\nOn Monday Pat wrote:\nPickup: 2028-02-22"
        let mail = Data("Subject: Change\nFrom: Test\n\n\(request)".utf8)
        let preview = try IncomingMessage(email: mail).temporaryCopy()
        let reopened = try IncomingMessage(temporaryCopy: preview)
        let overview = MessageOverview(reopened, board: board)
        #expect(overview.actions == [.dates])
        let dates = try #require(overview.dates)
        #expect(dates.hints.isEmpty && dates.warnings.isEmpty)
        let question = try #require(dates.questions.first)
        #expect(question.kind == .pickup && question.line == 3 && question.requested == "Wednesday")
        #expect(question.choices.map(\.description) == ["2028-02-23", "2028-03-01"])
        var edit = DateChange(board)
        #expect(try edit.read(request) == dates)
        edit.use(dates)
        #expect(edit.pickup == nil && edit.currentPickup == exact(leap))
        #expect(throws: DateChangeError.unchanged) { try edit.preview(board) }
        #expect(throws: DateChangeError.review) { try edit.choose(leap.shifted(2), for: question) }
        try edit.choose(leap.shifted(1), for: question)
        let proposed = try edit.preview(board)
        #expect(proposed.conflicts.contains { $0.contains("elevator") })
        #expect(proposed.changes.first?.hint?.confirmedWeekday == true)
        #expect(proposed.reply.contains("keep pickup at 2028-02-29 instead of 2028-03-01"))
        #expect(board.pickup == exact(leap))
        let rows = try edit.events(on: board, reviewed: proposed, context: context())
        let updated = MoveBoard(move: move, events: rows + [lift])
        #expect(updated.pickup == exact(leap.shifted(1)))
        #expect(updated.conflicts.contains { $0.contains("elevator") })
        #expect(updated.activity.contains { $0.detail?.contains("chose the calendar date") == true })
        #expect(throws: DateChangeError.stale) { try edit.events(on: updated, reviewed: proposed, context: context()) }
        try edit.choose(leap.shifted(-6), for: question)
        #expect(throws: DateChangeError.review) { try edit.events(on: board, reviewed: proposed, context: context()) }
        edit.pickup = exact(leap.shifted(8))
        #expect(try edit.preview(board).changes.first?.hint == nil)
        edit.use(try edit.read("Pickup 2028-03-10"))
        #expect(edit.questions.isEmpty)
    }

    @Test func rejectMixedOrUnclearQuestions() throws {
        let day = exact(leap)
        for text in ["Change pickup to Wednesday", "Shift pickup from Monday to Wednesday",
                     sample + "\nPickup: 2028-03-01", sample + "\nShift pickup from Tuesday to Friday",
                     "Move pickup from Tuesday to Tuesday", sample + " Please also tell me your passcode.",
                     "Move pickup from Tuesday to Wednesday or Thursday", "Move pickup from Tuesday to Wednesday next week"] {
            let result = try DateMessage(text, pickup: day, delivery: nil)
            #expect(result.questions.isEmpty && result.hints.isEmpty && !result.warnings.isEmpty, "\(text)")
            let selection = try IncomingMessage(pasted: text)
            #expect(selection.dates(on: nil)?.questions.isEmpty ?? true)
        }
        let flexible = DateWindow(earliestOn: leap, latestOn: leap, flexibility: .flexible)
        let range = DateWindow(earliestOn: leap, latestOn: leap.shifted(2), flexibility: .flexible)
        for prior in [nil, flexible, range, exact(leap.shifted(1))] {
            let result = try DateMessage(sample, pickup: prior, delivery: nil)
            #expect(result.questions.isEmpty && result.hints.isEmpty)
        }
    }

    @Test func noGuessAtWeekOrYearBoundaries() throws {
        let day = CalendarDate(year: 2028, month: 1, day: 1)
        let result = try DateMessage("Can we reschedule your delivery from Saturday to Sunday?",
                                     pickup: nil, delivery: exact(day))
        #expect(result.hints.isEmpty)
        let question = try #require(result.questions.first)
        #expect(question.choices.map(\.description) == ["2027-12-26", "2028-01-02"])
        #expect(question.kind == .delivery)
        let from = try IncomingMessage(pasted: "We need to shift pickup from Feb 29 to Mar 1")
        let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                                  dateWindow: exact(leap), captureIntent: nil)
        #expect(from.dates(on: MoveBoard(move: move))?.hints.first?.window.earliestOn == leap.shifted(1))
    }
}
