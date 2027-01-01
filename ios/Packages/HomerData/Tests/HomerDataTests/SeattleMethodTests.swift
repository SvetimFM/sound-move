import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SeattleMethodTests {
    private let day = CalendarDate(year: 2027, month: 4, day: 24)

    private func save(_ h: SeattleTestMove, _ draft: MethodChoice) throws {
        try h.store.saveMoveAction(
            .chooseMethod(draft), moveID: h.moveID, householdID: h.householdID,
            context: h.command(), custody: h.command())
    }

    private func selectedMove(_ h: SeattleTestMove) throws -> UUID {
        func window(_ n: Int) -> DateWindow {
            .init(earliestOn: day.shifted(n), latestOn: day.shifted(n), flexibility: .exact)
        }
        let offer = MoveTerms(
            vendor: "Illustration Movers", role: .carrier, carrier: nil, identifier: "HG123456",
            quoteType: .binding, total: .init(amountCents: 200000, currency: "USD"),
            deposit: nil, pickup: window(0), delivery: window(1), valuation: .fullValue,
            cancellationOn: day.shifted(-7), terms: nil, written: true,
            surveyed: true, cashOnly: false, blankFields: false)
        let id = try h.act(.offer(offer, kind: .agreed, baseline: nil, document: nil))
        try h.act(.plan(.professional, .household, .cost, offer: id))
        try h.act(.money(.payment, .init(amountCents: 12500, currency: "USD"), reason: "Receipt"))
        let help = ReservationTerms(
            vendor: "Sample help", kind: .labor, equipment: nil, fromCity: "Seattle", toCity: nil,
            startWindow: window(0), endWindow: nil, coverage: nil, hours: 2, workers: 2,
            total: .init(amountCents: 13500, currency: "USD"))
        try h.act(.reservation(help, supersedes: nil, document: nil))
        return id
    }

    @Test func rejectedMethodAndSwitchWithDatesAcknowledgedPreserveTheAgreement() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Reading chair")
        let id = try selectedMove(h)
        let original = try h.board
        var draft = MethodChoice(original, now: Date())
        #expect(draft.hasReservations && !draft.dropsOffer)
        #expect(!draft.comparison.priorWarnings.isEmpty)
        draft.answers = .init(
            priority: .timing, packing: .shared, canDrive: false, vehicle: nil, placement: false,
            hiredLoading: true, firmDays: true, budgetText: "$1,450.10")
        draft.method = .selfMove
        #expect(!draft.canApply)
        #expect(throws: MethodError.blocked) { try save(h, draft) }
        draft.method = .rental
        draft.answers.canDrive = true
        #expect(draft.newDates?.contains("Delivery · Open") == true)
        #expect(draft.comparison.hasOpenDays)
        #expect(throws: MethodError.release) { try save(h, draft) }
        draft.releaseOffer = true
        draft.method = .container
        #expect(!draft.canApply && !draft.releaseOffer)
        draft.method = .rental
        #expect(!draft.canApply)
        #expect(try h.board.entries == original.entries)
        draft.releaseOffer = true
        try save(h, draft)
        let result = try h.board
        #expect(result.selected == nil && result.delivery == nil && result.plan?.method == .rental)
        #expect(result.plan?.preferences?.budget?.amountCents == 145010)
        #expect(result.plan?.packing == .shared && result.plan?.priority == .timing)
        #expect(result.items == original.items && result.offers == original.offers)
        #expect(result.reservations == original.reservations && result.charges == original.charges)
        #expect(result.charges.first?.value.offerId == id)
        #expect(result.schedule(today: day).filter { $0.id.hasPrefix("plan-") }.count == 3)
        let backup = try HouseholdStore()
        try backup.append(h.store.pendingEnvelopes().reversed())
        let second = try #require(try backup.moveBoard(id: h.moveID))
        #expect(second.plan == result.plan)
        #expect(second.methodAnswers.budgetText == "1450.10")
        #expect(second.charges.first?.value.offerId == id)
        let body = String(decoding: try HomerJSON.encoder.encode(result.plan), as: UTF8.self)
        #expect(!body.contains("Bellevue") && !body.contains("123 Example Road"))
        let export = MoveCalendar(board: second, today: day.shifted(-30)).export(now: Date())
        let calendar = String(decoding: export, as: UTF8.self)
        #expect(!calendar.contains("1450.10") && !calendar.contains("Illustration") && !calendar.contains("$125.00"))
        let restored = MethodChoice(second, now: Date())
        #expect(throws: MethodError.stale) { try save(h, draft) }
        #expect(restored.canApply && !restored.dropsOffer)
    }

    @Test func aNewAddressEvenInTheSameCityRequiresNewPermission() throws {
        let h = try SeattleTestMove(HouseholdStore())
        var draft = try MethodChoice(h.board, now: Date())
        #expect(!draft.canApply)
        #expect(throws: MethodError.select) { try save(h, draft) }
        draft.method = .container
        draft.answers.placement = true
        draft.answers.hiredLoading = true
        draft.answers.budgetText = "0"
        try save(h, draft)
        let before = try h.board
        #expect(before.methodAnswers.placement == true && before.methodAnswers.budgetText == "0.00")
        #expect(!before.needsPlacementReview)
        let original = try #require(before.schedule(today: day).first { $0.id.hasPrefix("plan-load-") })
        try h.act(.task(original.id, done: true))
        let pending = try MethodChoice(h.board, now: Date())
        let home = try #require(before.destination)
        let updated = Address(
            line1: "46 Example Court", line2: nil, city: home.address.city, region: "WA",
            postalCode: "98101", country: "US", latitude: nil, longitude: nil)
        try h.store.append([Commands.setAddress(for: home, address: updated, context: h.command())])
        #expect(throws: MethodError.stale) { try save(h, pending) }
        let changed = try h.board
        #expect(changed.needsPlacementReview)
        #expect(changed.methodAnswers.placement == nil)
        let tasks = changed.schedule(today: day)
        #expect(tasks.contains { $0.id.hasPrefix("plan-place-") && !$0.done })
        #expect(tasks.contains { $0.id.hasPrefix("plan-load-") && !$0.done && $0.id != original.id })
        var review = MethodChoice(changed, now: Date())
        #expect(review.recheckPlacement)
        review.answers.placement = false
        #expect(!review.canApply)
        #expect(throws: MethodError.blocked) { try save(h, review) }
        review.method = .professional
        try save(h, review)
        #expect(throws: MethodError.blocked) { try h.act(.plan(.container, .shared, .cost, offer: nil)) }
    }

    @Test func failuresOrEditsDuringReviewCannotSaveHalfAPlan() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("plan.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        var draft = try MethodChoice(h.board, now: Date())
        draft.answers = .init(canDrive: true, vehicle: true, placement: false, budgetText: "300.00")
        draft.method = .selfMove
        let queue = try DatabaseQueue(path: path)
        try queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER noRoom BEFORE INSERT ON events WHEN NEW.type = 'move.plan_selected'
                    BEGIN SELECT RAISE(ABORT, 'No room'); END
                    """)
        }
        #expect(throws: DatabaseError.self) { try save(h, draft) }
        #expect(try h.board.plan == nil)
        try queue.write { db in try db.execute(sql: "DROP TRIGGER noRoom") }
        try h.add("Lamp")
        #expect(throws: MethodError.stale) { try save(h, draft) }
        var next = try MethodChoice(h.board, now: Date())
        next.method = .rental
        var review = try RequirementsDraft(h.board)
        review.pickup.truck = .limited
        try h.act(.requirements(review))
        #expect(throws: MethodError.stale) { try save(h, next) }
        next = try MethodChoice(h.board, now: Date())
        next.method = .rental
        next.answers.budgetText = "$500.005"
        #expect(!next.canApply)
        #expect(throws: MoveInputError.price) { try save(h, next) }
        next.answers.budgetText = "500"
        try save(h, next)
        let cold = try HouseholdStore(path: path)
        let restored = try #require(try cold.moveBoard(id: h.moveID))
        #expect(restored.plan?.method == .rental && restored.methodAnswers.budgetText == "500.00")
        #expect(restored.schedule(today: day).contains { $0.id.hasPrefix("plan-driver-") })
    }

    @Test func changingOnlyALimitPreservesTaskProgressButANewDateReopensIt() throws {
        let h = try SeattleTestMove(HouseholdStore())
        var draft = try MethodChoice(h.board, now: Date())
        draft.method = .rental
        draft.answers.hiredLoading = true
        try save(h, draft)
        func loading() throws -> String {
            let schedule = try h.board.schedule(today: day)
            return try #require(schedule.first { $0.id.hasPrefix("plan-load-") }).id
        }
        let first = try loading()
        try h.act(.task(first, done: true))
        draft = try MethodChoice(h.board, now: Date())
        draft.answers.budgetText = "499.99"
        try save(h, draft)
        try h.act(.book(.reminder, "Other paperwork", day, day))
        #expect(try loading() == first)
        #expect(try h.board.schedule(today: day).contains { $0.id == first && $0.done })
        try h.act(.book(.pickup, "New pickup", day.shifted(1), day.shifted(1)))
        let second = try loading()
        #expect(second != first)
        #expect(throws: MethodError.stale) { try h.act(.task(first, done: true)) }
        try h.act(.task(second, done: true))
        draft = try MethodChoice(h.board, now: Date())
        draft.answers.packing = .shared
        try save(h, draft)
        draft = try MethodChoice(h.board, now: Date())
        draft.answers.packing = .household
        try save(h, draft)
        let third = try loading()
        #expect(third != first && third != second)
        let replica = try HouseholdStore()
        try replica.append(Array(try h.store.pendingEnvelopes().reversed()))
        let cold = try #require(try replica.moveBoard(id: h.moveID))
        #expect(cold.schedule(today: day).contains { $0.id == third && !$0.done })
    }

    @Test func packingChangeReopensPricesWhileBudgetOnlyDoesNot() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp")
        let lamp = try #require(try h.board.items.first)
        try h.store.append([
            ItemCommands.setDisposition(
                householdId: h.householdID, itemId: lamp.id,
                disposition: .move, context: h.command())
        ])
        var choice = try MethodChoice(h.board, now: Date())
        choice.method = .rental
        choice.answers.canDrive = true
        try save(h, choice)
        var sheet = try CostDraft(h.board, method: .rental)
        var input = CostLineInput()
        input.rate.low = "60"
        sheet.title = "Weekend"
        sheet.lines = [try input.calculate().line]
        sheet.checked = Set(MoveCostCategory.allKnown)
        sheet.aligned = true
        try h.act(.saveCost(sheet))
        let first = try #require(try h.board.costReviews(now: Date()).first)
        #expect(first.changes.isEmpty && first.open.isEmpty)
        #expect(first.comparable == 6000...6000)
        choice = try MethodChoice(h.board, now: Date())
        choice.answers.budgetText = "50.00"
        #expect(choice.comparison.options.first { $0.id == .rental }?.limit == .above)
        try save(h, choice)
        #expect(try h.board.costReviews(now: Date()).first?.comparable == first.comparable)
        choice = try MethodChoice(h.board, now: Date())
        choice.answers.packing = .mover
        #expect(choice.comparison.reason == .changed)
        #expect(choice.comparison.options.allSatisfy { $0.range == nil })
        try save(h, choice)
        #expect(try h.board.costReviews(now: Date()).first?.comparable == nil)
        try h.act(.money(.extraRequested, .init(amountCents: 19400, currency: "USD"), reason: "Review"))
        #expect(try !h.board.openIncidents.isEmpty)
        try h.act(.stage(.delivery))
        #expect(try h.board.nextStep(today: day).destination == .truck)
    }
}
