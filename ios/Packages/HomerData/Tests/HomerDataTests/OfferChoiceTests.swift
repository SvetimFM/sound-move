import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct OfferChoiceTests {
    private let day = CalendarDate(year: 2027, month: 8, day: 1)
    private let deposit = Money(amountCents: 48_789, currency: "USD")

    private func add(_ h: SeattleTestMove, _ price: Int, kind: MoveOfferRecordedKind = .estimate, prior: UUID? = nil)
        throws -> UUID
    {
        let text = "Company: Example Rainier\nTotal: $\(price)\nPickup: 06/17/2027\nDelivery: 6/22/2027 to 6/25/2027"
        let terms = try OfferReading(pasted: text).terms
        return try h.act(.offer(terms, kind: kind, baseline: prior, document: nil))
    }

    private func save(_ h: SeattleTestMove, _ choice: OfferChoice) throws {
        try h.store.saveMoveAction(
            .chooseReference(choice), moveID: h.moveID, householdID: h.householdID,
            context: h.command(), custody: h.command())
    }

    @Test func theSaveReturnsTheOfferEvenWithFollowUpEventsAndALaterArrival() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let initial = try add(h, 4200)
        try h.act(.plan(.professional, .shared, .timing, offer: initial))
        let before = try h.board
        let first = try #require(before.selected)
        let action = MoveAction.offer(first.value.terms, kind: .proposed, baseline: first.id, document: nil)
        let size = try #require(try ShipmentReading.parse(volume: "1420", weight: ""))
        let review = try TermsReview(action, measurement: size, on: before)
        let recorded = try h.store.saveMoveAction(
            action, moveID: h.moveID, householdID: h.householdID, context: h.command(),
            custody: h.command(), measurement: size, review: review)
        let later = try add(h, 4200)
        let after = try h.board
        #expect(after.offers.map(\.id) == [initial, recorded, later])
        #expect(after.offers[1].value.kind == .proposed && after.offers[1].value.baselineId == initial)
        #expect(after.reading(for: recorded) == size)
        #expect(after.reading(for: later) == nil && after.selected?.id == initial)
        #expect(OfferIndex(after).matches("#2").first?.id == recorded)
    }

    @Test func thePreviewUsesTheRealDatesReceiptsAndPlanAndJustOneCommand() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.act(.plan(.rental, .shared, .timing, offer: nil))
        let a = try add(h, 4800)
        try h.act(.book(.pickup, "Earlier arrangement", day, day))
        let start = try h.board
        let choosing = try OfferChoice(start, using: a, now: Date())
        #expect(choosing.changesMethod && choosing.current.method == .rental)
        #expect(choosing.preview.pickup?.earliestOn == day)
        #expect(choosing.preview.delivery?.latestOn.day == 25)
        #expect(choosing.preview.pickupText.hasSuffix("Timeline"))
        #expect(choosing.preview.deliveryText.hasSuffix("Offer"))
        #expect(choosing.current.deliveryText == "Open")
        #expect(choosing.conflicts.contains { $0.contains("outside") })
        #expect(try h.board.selected == nil)
        try h.add("Kitchen chair")
        try save(h, choosing)
        let selected = try h.board
        #expect(
            selected.plan?.method == .professional && selected.plan?.priority == .timing
                && selected.plan?.packing == .shared)
        #expect(selected.selected?.id == a && selected.charges.isEmpty)
        #expect(selected.entries.count == start.entries.count + 1)
        #expect(selected.conflicts == choosing.conflicts)
        #expect(selected.pickup == choosing.preview.pickup && selected.delivery == choosing.preview.delivery)
        #expect(throws: MoveInputError.reference) { try save(h, choosing) }
        try h.act(.money(.payment, deposit, reason: "Deposit"))
        let b = try add(h, 4800)
        let before = try h.board
        let choice = try OfferChoice(before, using: b, now: Date())
        #expect(choice.current.net == "$487.89")
        #expect(choice.preview.receipts.included == 0)
        #expect(choice.preview.reference.contains("#2") && choice.current.reference.contains("#1"))
        try save(h, choice)
        let switched = try h.board
        #expect(switched.selected?.id == b && switched.charges == before.charges)
        let clear = try OfferChoice(switched, using: nil, now: Date())
        #expect(clear.clearing && !clear.changesMethod)
        #expect(clear.preview.delivery == nil && clear.preview.pickup?.earliestOn == day)
        try save(h, clear)
        let after = try h.board
        #expect(after.plan?.method == .professional && after.selected == nil)
        #expect(after.offers == switched.offers && after.charges == before.charges && after.bookings == before.bookings)
        #expect(after.pickup == clear.preview.pickup && after.delivery == clear.preview.delivery)
        #expect(throws: MoveInputError.reference) { try save(h, clear) }
    }

    @Test func aLatePaymentCallBookingOrPlanChangeStopsTheWriteInSQLite() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let a = try add(h, 4600)
        try h.act(.plan(.professional, .household, .cost, offer: a))
        let b = try add(h, 4950, kind: .agreed, prior: a)
        for late in [
            MoveAction.money(.payment, deposit, reason: "First payment"),
            .check(b, .discrepancy, name: "Example Rainier", number: nil),
            .book(.delivery, "Earlier delivery", day, day),
            .plan(.professional, .shared, .timing, offer: a),
        ] {
            let request = try OfferChoice(h.board, using: b, now: Date())
            try h.act(late)
            let before = try h.board
            #expect(!request.matches(before, now: Date()))
            #expect(throws: MoveInputError.reference) { try save(h, request) }
            #expect(try h.board.entries.count == before.entries.count)
            #expect(try h.board.selected?.id == a)
        }
        let latest = try OfferChoice(h.board, using: b, now: Date())
        #expect(latest.preview.handoff?.alerts.first != nil)
        #expect(latest.preview.receipts.held == 1)
        #expect(latest.preview.delivery?.earliestOn == day)
        try save(h, latest)
        #expect(try h.board.selected?.id == b)
        #expect(try h.board.charges.first?.value.offerId == a)
    }

    @Test func aDeletedOrRenumberedResultAndProposalsAreNeverSubstituted() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let a = try add(h, 4550)
        let b = try add(h, 4550)
        let pending = try add(h, 4550, kind: .proposed, prior: b)
        #expect(throws: MoveInputError.reference) { try OfferChoice(h.board, using: pending, now: Date()) }
        #expect(throws: MoveInputError.reference) { try OfferChoice(h.board, using: UUID(), now: Date()) }
        #expect(throws: MoveInputError.reference) { try OfferChoice(h.board, using: nil, now: Date()) }
        let choice = try OfferChoice(h.board, using: b, now: Date())
        let other = try SeattleTestMove(HouseholdStore())
        #expect(throws: MoveInputError.reference) { try save(other, choice) }
        try h.act(.delete(a))
        #expect(throws: MoveInputError.reference) { try save(h, choice) }
        let retry = try OfferChoice(h.board, using: b, now: Date())
        try h.act(.delete(b))
        #expect(throws: MoveInputError.reference) { try save(h, retry) }
        #expect(try h.board.selected == nil)
    }
}
