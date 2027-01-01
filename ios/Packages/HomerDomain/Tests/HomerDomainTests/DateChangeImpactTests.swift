import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct DateChangeImpactTests {
    let tuesday = CalendarDate(year: 2028, month: 2, day: 29)
    func day(_ offset: Int) -> DateWindow {
        let value = tuesday.shifted(offset)
        return .init(earliestOn: value, latestOn: value, flexibility: .exact)
    }
    var move: MoveProjection {
        .init(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: day(0),
            captureIntent: nil)
    }

    @Test func compareEachWeekWithTheSameAccessAppointmentsAndOtherChoices() throws {
        let initial = MoveBoard(move: move)
        let device = UUID()
        let clock = HLCGenerator()
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let helper = ReservationTerms(
            vendor: "Fictional helpers", kind: .labor, equipment: nil, fromCity: nil, toCity: nil, startWindow: day(0),
            endWindow: nil, coverage: nil, hours: nil, workers: 2, total: nil)
        let truck = ReservationTerms(
            vendor: "Fictional truck", kind: .truck, equipment: nil, fromCity: nil, toCity: nil, startWindow: day(0),
            endWindow: day(0), coverage: nil, hours: nil, workers: nil, total: nil)
        let events = try [
            initial.record(.book(.delivery, "Delivery", tuesday, tuesday), context: context()),
            initial.record(.book(.elevatorOrigin, "Private elevator", tuesday, tuesday), context: context()),
            initial.record(
                .book(.parkingOrigin, "Private parking", tuesday.shifted(-1), tuesday.shifted(-1)), context: context()),
            initial.record(.reservation(helper, supersedes: nil, document: nil), context: context()),
            initial.record(.reservation(truck, supersedes: nil, document: nil), context: context()),
        ]
        let board = MoveBoard(move: initial.move, events: events)
        #expect(board.conflicts.count == 1)
        var edit = DateChange(board)
        edit.use(
            try edit.read(
                "Do not forward 998755\nWe need to shift pickup from Tuesday to Wednesday.\n¿Podemos cambiar la entrega del martes al jueves?"
            ))
        let change = try #require(edit.questions.first)
        let end = try #require(edit.questions.last)
        #expect(change.kind == .pickup && end.kind == .delivery)
        #expect(change.clarification.contains("Which Wednesday") && change.clarification.contains("unchanged"))
        for privateTerm in ["998755", "2028", "Private", "delivery", "jueves", "helpers", "truck"] {
            #expect(!change.clarification.contains(privateTerm))
        }
        let options = try edit.alternatives(for: change, on: board)
        #expect(options.map(\.offset) == [-6, 1])
        #expect(options.map(\.direction) == ["6 days earlier", "1 day later"])
        for alternative in options {
            #expect(!alternative.selected)
            #expect(alternative.continuing.count == 1 && alternative.continuing[0].contains("Private parking"))
            #expect(alternative.conflicts.contains { $0.contains("Private elevator") })
            #expect(alternative.conflicts.contains { $0.contains("Fictional truck") })
            #expect(alternative.conflicts.contains { $0.contains("Helpers") } == (alternative.offset > 0))
            #expect(alternative.conflicts.contains { $0.contains("before pickup") } == (alternative.offset > 0))
        }
        #expect(edit.pickup == nil && edit.delivery == nil)
        try edit.choose(tuesday.shifted(1), for: change)
        #expect(throws: MoveInputError.dates) { try edit.preview(board) }
        let optionsAfter = try edit.alternatives(for: end, on: board)
        #expect(optionsAfter[0].conflicts.contains { $0.contains("before pickup") })
        #expect(!optionsAfter[1].conflicts.contains { $0.contains("before pickup") })
        try edit.choose(tuesday.shifted(2), for: end)
        let reviewed = try edit.preview(board)
        #expect(reviewed.changes.count == 2 && reviewed.conflicts == optionsAfter[1].conflicts)
        #expect(reviewed.continuing == optionsAfter[1].continuing)
        #expect(reviewed.pickup == day(1) && reviewed.delivery == day(2))
        #expect(!reviewed.reply.contains("Private") && !reviewed.reply.contains("Fictional"))
        let selected = try edit.alternatives(for: change, on: board)
        #expect(selected.map(\.selected) == [false, true])
        let accepted = try edit.events(on: board, reviewed: reviewed, context: context())
        let after = MoveBoard(move: initial.move, events: events + accepted)
        #expect(after.pickup == day(1) && after.delivery == day(2))
        #expect(after.reservations.map(\.id) == board.reservations.map(\.id))
        #expect(throws: DateChangeError.stale) { try edit.alternatives(for: change, on: after) }
        #expect(throws: DateChangeError.stale) { try edit.events(on: after, reviewed: reviewed, context: context()) }
        edit.undoSuggestion(for: .pickup)
        #expect(edit.pickup == nil && edit.delivery == day(2))
        var discarded = edit
        #expect(discarded.hasMessage)
        discarded.discardMessage()
        #expect(!discarded.hasMessage && discarded.pickup == nil && discarded.delivery == nil)
        #expect(try edit.preview(board).changes.first?.hint?.line == 3)
        #expect(throws: DateChangeError.review) { try edit.events(on: board, reviewed: reviewed, context: context()) }
    }

    @Test func manualCorrectionsSurviveRetractionButMessageAttributionDoesNot() throws {
        let board = MoveBoard(move: move)
        var edit = DateChange(board)
        edit.delivery = day(10)
        edit.use(try edit.read("Pickup March 1\nDelivery March 3, 2028"))
        #expect(edit.delivery == day(3))
        let original = try edit.preview(board)
        #expect(original.changes.allSatisfy { $0.hint != nil })
        edit.undoSuggestion(for: .delivery)
        #expect(edit.delivery == day(10))
        edit.pickup = day(2)
        edit.pickup = day(1)
        #expect(!edit.usesSuggestion(for: .pickup))
        edit.delivery = day(3)
        let retyped = try edit.preview(board)
        #expect(retyped.changes.allSatisfy { $0.hint == nil && $0.offerID == nil })
        #expect(original != retyped)
        edit.use(try edit.read("Delivery March 4, 2028"))
        #expect(edit.pickup == day(1))
        edit.use(try edit.read("Pickup March 5, 2028\nPickup March 6, 2028"))
        #expect(edit.pickup == day(1) && edit.delivery == day(3))
        #expect(try edit.preview(board) != retyped)
        let context = CommandContext(deviceId: UUID(), hlcGenerator: .init())
        #expect(throws: DateChangeError.review) { try edit.events(on: board, reviewed: retyped, context: context) }
        let foreign = MoveBoard(move: move)
        var similar = DateChange(foreign)
        similar.pickup = day(1)
        similar.delivery = day(3)
        #expect(throws: DateChangeError.review) {
            try similar.events(on: foreign, reviewed: try edit.preview(board), context: context)
        }
    }

    @Test func methodChangeWithoutAnOfferInvalidatesEvenAnIdenticalDate() throws {
        let board = MoveBoard(move: move)
        var edit = DateChange(board)
        edit.use(try edit.read("Shift pickup from Tuesday to Wednesday."))
        let question = try #require(edit.questions.first)
        try edit.choose(tuesday.shifted(1), for: question)
        let preview = try edit.preview(board)
        let hint = try #require(preview.changes.first?.hint)
        let clock = HLCGenerator()
        func cmd() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: clock) }
        let method = try board.record(.plan(.selfMove, .household, .timing, offer: nil), context: cmd())
        let updated = MoveBoard(move: board.move, events: [method])
        #expect(throws: DateChangeError.stale) { try edit.events(on: updated, reviewed: preview, context: cmd()) }
        let revised = try updated.record(.book(.pickup, "Later", tuesday.shifted(2), tuesday.shifted(2)), context: cmd())
        let newer = MoveBoard(move: board.move, events: [method, revised])
        #expect(throws: MoveInputError.reference) {
            try newer.record(.book(.pickup, "Earlier", tuesday.shifted(1), tuesday.shifted(1), source: .message(hint)), context: cmd())
        }
    }

    @Test func deliveryWindowMayOpenBeforePickupButCannotCloseBeforeIt() throws {
        let board = MoveBoard(move: move)
        var edit = DateChange(board)
        edit.delivery = .init(earliestOn: tuesday.shifted(-1), latestOn: tuesday.shifted(1), flexibility: .flexible)
        let preview = try edit.preview(board)
        #expect(preview.conflicts.contains { $0.contains("opens before") })
        #expect(preview.pickup == day(0) && preview.changes.count == 1)
        edit.delivery = day(-1)
        #expect(throws: MoveInputError.dates) { try edit.preview(board) }
    }
}
