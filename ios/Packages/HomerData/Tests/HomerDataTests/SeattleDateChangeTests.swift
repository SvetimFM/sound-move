import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite struct SeattleDateChangeTests {
    let day = CalendarDate(year: 2027, month: 4, day: 24)

    private func window(_ n: Int) -> DateWindow {
        .init(earliestOn: day.shifted(n), latestOn: day.shifted(n), flexibility: .exact)
    }

    @Test func realStoreRetainsOriginalAndOnlyTheReviewedDays() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let lift = try h.act(.book(.elevatorOrigin, "Private building", day, day))
        try h.act(.task("booking-" + lift.uuidString, done: true))
        let original = try h.board
        var edit = DateChange(original)
        let message = try edit.read("Hello from Example Company\nWe need to move pickup from April 24 to April 25.\nDelivery: 2027-04-30")
        #expect(message.hints.count == 2)
        edit.use(message)
        let preview = try edit.preview(original)
        #expect(preview.changes.count == 2 && preview.conflicts.contains { $0.contains("Private building") })
        #expect(!preview.reply.contains("Private building") && preview.reply.contains("2027-04-24"))
        let unchanged = try h.board
        #expect(unchanged.pickup?.earliestOn == day && unchanged.delivery == nil)
        edit.delivery = nil
        #expect(throws: DateChangeError.review) { try h.store.saveDates(edit, reviewed: preview, context: h.command()) }
        #expect(try h.board.pickup?.earliestOn == day)
        let revised = try edit.preview(original)
        try h.act(.task("utilities", done: true))
        try h.store.saveDates(edit, reviewed: revised, context: h.command())
        let result = try h.board
        #expect(result.move.dateWindow == window(0))
        #expect(result.plannedMove.dateWindow == window(1) && result.delivery == nil)
        #expect(result.done.contains("utilities") && result.done.contains("booking-" + lift.uuidString))
        #expect(result.conflicts.contains { $0.contains("Private building") })
        let last = try #require(result.entries.last)
        #expect(last.provenance.contains { $0.extractor.task == "date_message" && $0.source.locator?.section?.contains("Line 2") == true })
        #expect(!String(decoding: try JSONEncoder().encode(last), as: UTF8.self).contains("Example Company"))
        #expect(throws: DateChangeError.stale) { try h.store.saveDates(edit, reviewed: revised, context: h.command()) }
    }

    @Test func interveningReservationOrAccountWillPreventAPartialSave() throws {
        let h = try SeattleTestMove(HouseholdStore())
        var edit = try DateChange(h.board)
        edit.pickup = window(3)
        edit.delivery = window(6)
        let preview = try edit.preview(h.board)
        try h.act(.book(.parkingDestination, "Curb permit", day.shifted(5), day.shifted(5)))
        #expect(throws: DateChangeError.stale) { try h.store.saveDates(edit, reviewed: preview, context: h.command()) }
        let retained = try h.board
        #expect(retained.pickup == window(0) && retained.delivery == nil)
        #expect(throws: MoveInputError.reference) {
            try h.store.saveMoveAction(.task("access", done: true), moveID: h.moveID,
                                       householdID: UUID(), context: h.command(), custody: h.command())
        }
        #expect(try !h.board.done.contains("access"))
    }

    @Test func independentUpdatesNeedExplicitChoiceAndKeepTheirHistory() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let original = try h.act(.book(.pickup, "Pickup", day, day))
        let offline = try h.board
        let secondDevice = CommandContext(deviceId: UUID(), hlcGenerator: .init())
        let first = try offline.record(.book(.pickup, "One", day.shifted(1), day.shifted(1), replaces: original), context: h.command())
        let second = try offline.record(.book(.pickup, "Two", day.shifted(2), day.shifted(2), replaces: original), context: secondDevice)
        try h.store.append([second, first, first])
        let both = try h.board
        let choice = try #require(both.competingDates.first)
        #expect(Set(choice.ids) == [first.streamId,second.streamId])
        #expect(both.conflicts.first?.contains("competing") == true)
        #expect(throws: DateChangeError.conflict) {
            try h.act(.book(.pickup, "Which?", day.shifted(3), day.shifted(3)))
        }
        try h.store.saveMoveAction(.chooseBooking(choice, keeping: first.streamId), moveID: h.moveID,
                                   householdID: h.householdID, context: h.command(), custody: h.command())
        let settled = try h.board
        #expect(settled.competingDates.isEmpty && settled.pickup == window(1))
        #expect(settled.activity.contains { $0.id == second.streamId })
        #expect(throws: MoveInputError.reference) { try h.act(.chooseBooking(choice, keeping: second.streamId)) }
        try h.act(.book(.pickup, "After decision", day.shifted(3), day.shifted(3)))
        let updated = try h.board
        #expect(updated.competingDates.isEmpty && updated.pickup == window(3))
    }

    @Test func scopeAndInquirySaveAtomicallyAndDeletionRetiresAnswers() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("2 x Desk\nChair")
        func record(_ action: MoveAction) throws {
            try h.store.saveMoveAction(action, moveID: h.moveID, householdID: h.householdID,
                                       context: h.command(), custody: h.command())
        }
        let t = MoveTerms(vendor: "Example", role: .carrier, carrier: nil, identifier: "HG000001",
                          quoteType: .binding, total: .init(amountCents: 95000, currency: "USD"), deposit: nil,
                          pickup: nil, delivery: nil, valuation: .unknown, cancellationOn: nil, terms: nil,
                          written: true, surveyed: true, cashOnly: false, blankFields: false)
        try record(.offer(t, kind: .agreed, baseline: nil, document: nil))
        let board = try h.board
        let offer = try #require(board.offers.first)
        let old = OfferScopeDraft(board, offer: offer)
        var needs = RequirementsDraft(board)
        needs.pickup.elevator = true
        try record(.requirements(needs))
        #expect(throws: MoveInputError.reference) { try record(.scope(old)) }
        var draft = try OfferScopeDraft(h.board, offer: offer)
        draft.markUncheckedLinesListed()
        try record(.scope(draft))
        try record(.check(offer.id, .discrepancy, name: t.vendor, number: t.identifier,
                          inquiry: .init(authority: .carrierActive, phone: .different, callback: .denied)))
        let received = try h.board
        #expect(received.scopes.count == 1 && received.checks.count == 1)
        #expect(received.schedule(today: day).contains { $0.title.contains("elevator at pickup") })
        #expect(ScopeReview(received, offer: offer).includedLines == 2)
        try record(.delete(offer.id))
        let removed = try h.board
        #expect(removed.checks.isEmpty && removed.scopes.isEmpty && removed.requirements != nil)
        #expect(removed.items.count == 2)
    }
}
