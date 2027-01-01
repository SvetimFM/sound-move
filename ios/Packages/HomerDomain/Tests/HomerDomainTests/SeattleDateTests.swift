import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct SeattleDateTests {
    let june = CalendarDate(year: 2027, month: 6, day: 17)

    private func day(_ date: CalendarDate) -> DateWindow { .init(earliestOn: date, latestOn: date, flexibility: .exact) }

    @Test func clearAndAmbiguousDateLinesHaveDifferentPaths() throws {
        let original = day(june)
        for text in ["Pickup: 2027-06-18", "Pick-up date 6/18/2027", "New pickup is now Friday, June 18, 2027.",
                     "Your pickup window: June 18, 2027", "Move pickup from June 17, 2027 to June 18, 2027"] {
            let result = try DateMessage(text, pickup: original, delivery: nil)
            #expect(result.hints.first?.window.earliestOn == june.shifted(1), "\(text)")
            #expect(result.hints.first?.inferredYear == false && result.warnings.isEmpty)
        }
        for text in ["Pickup: 6/7/2027", "Pickup: May 0, 2027", "No pickup 2027-06-18",
                     "Pickup June 18 or 19", "Pickup: 2027-06-18\nPickup 2027-06-17",
                     "Move pickup from June 14 to June 18", "Pickup 2027-06-18 pending",
                     "Pickup: 2027-02-29", "Pickup: 2027-06-1\u{202e}8", "Pickup: Sunday, June 18, 2027",
                     "Pickup: June 18, 2027 with gate code 1245", "Delivery: 2027-06-17 to 2027-06-10",
                     "Pickup canceled\nPickup: 2027-06-18", "Pickup: 2027-06-18 Delivery: 2027-06-22",
                     "Pickup: June 18 instead of June 19", "No date yet", "Delivery September 22"] {
            let result = try DateMessage(text, pickup: original, delivery: nil)
            #expect(result.hints.isEmpty && !result.warnings.isEmpty, "\(text)")
        }
        #expect(throws: DateChangeError.message) { try DateMessage(String(repeating: "x", count: 40_001), pickup: nil, delivery: nil) }
    }

    @Test func nearbyDayNeedsAYearHintAndCanCrossTheNewYear() throws {
        let december = CalendarDate(year: 2027, month: 12, day: 30)
        let date = try DateMessage("Can we move your pickup from Dec 30 to Jan 2?", pickup: day(december), delivery: nil)
        #expect(date.hints.first?.window.earliestOn == december.shifted(3))
        #expect(date.hints.first?.inferredYear == true)
        #expect(try DateMessage("Pickup: Jan 2", pickup: nil, delivery: nil).hints.isEmpty)
        #expect(try DateMessage("Pickup: Jan 2", pickup: day(june), delivery: nil).hints.isEmpty)
        let wedding = try DateMessage("Pickup: June 18 instead of June 17.\r\nDelivery: 2027-06-22 through 2027-06-25",
                                      pickup: day(june), delivery: nil)
        #expect(wedding.hints.count == 2)
        #expect(wedding.hints.first?.inferredYear == true)
        #expect(wedding.hints.last?.window.latestOn == june.shifted(8))
        #expect(wedding.hints.last?.window.flexibility == .flexible)
    }

    @Test func differentMessagesDoNotBlendAndCorrectedDatesLoseTheirHint() throws {
        let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                                  dateWindow: day(june), captureIntent: nil)
        let board = MoveBoard(move: move)
        var proposal = DateChange(board)
        proposal.use(try proposal.read("Pickup: June 18"))
        #expect(proposal.pickup?.earliestOn == june.shifted(1))
        proposal.use(try proposal.read("Delivery: 2027-06-23"))
        #expect(proposal.pickup == nil && proposal.delivery == day(june.shifted(6)))
        let preview = try proposal.preview(board)
        #expect(preview.changes.count == 1 && preview.changes[0].hint?.line == 1)
        proposal.delivery = day(june.shifted(5))
        let updated = try proposal.preview(board)
        #expect(updated.changes[0].hint == nil)
        let written = try proposal.events(on: board, reviewed: updated, context: .init(deviceId: UUID(), hlcGenerator: .init()))
        #expect(written.count == 1)
        #expect(!written[0].provenance.contains { $0.extractor.task == "date_message" })
        let changed = MoveBoard(move: move, events: written)
        #expect(changed.pickup == board.pickup && changed.delivery == proposal.delivery)
        proposal.delivery = day(june.shifted(-1))
        #expect(throws: MoveInputError.dates) { try proposal.preview(board) }
        proposal.delivery = nil
        #expect(throws: DateChangeError.unchanged) { try proposal.preview(board) }
    }

    @Test func competingRevisionsOfOnePermitAreDifferentFromTwoIndependentPermits() throws {
        let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                                  dateWindow: day(june), captureIntent: nil)
        let clock = HLCGenerator()
        func context() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: clock) }
        let board = MoveBoard(move: move)
        let a = try board.record(.book(.parkingOrigin, "Curb", june, june), context: context())
        let b = try board.record(.book(.parkingOrigin, "Side street", june, june), context: context())
        let base = MoveBoard(move: move, events: [a,b])
        #expect(base.competingDates.isEmpty && base.bookings.count == 2)
        let c = try base.record(.book(.parkingOrigin, "One", june, june, replaces: a.streamId), context: context())
        let d = try base.record(.book(.parkingOrigin, "Two", june, june, replaces: a.streamId), context: context())
        let e = try MoveBoard(move: move, events: [a,b,d]).record(.book(.parkingOrigin, "Later", june, june, replaces: d.streamId), context: context())
        let partial = MoveBoard(move: move, events: [e,d,c,b])
        #expect(Set(partial.competingDates.first?.ids ?? []) == [c.streamId,e.streamId])
        let now = MoveBoard(move: move, events: [e,d,a,c,b])
        let options = try #require(now.competingDates.first)
        #expect(Set(options.ids) == [c.streamId,e.streamId])
        #expect(throws: MoveInputError.reference) { try now.record(.chooseBooking(options, keeping: b.streamId), context: context()) }
        let decision = try now.record(.chooseBooking(options, keeping: e.streamId), context: context())
        let chosen = MoveBoard(move: move, events: [decision,e,c,b,a,d])
        #expect(chosen.competingDates.isEmpty)
        #expect(Set(chosen.bookings.map(\.id)) == [b.streamId,e.streamId])
    }
}
