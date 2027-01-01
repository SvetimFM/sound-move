#if DEBUG
import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite struct SeattleDemoTests {
    private let day = CalendarDate(year: 2027, month: 6, day: 17)

    private func setup(_ route: SeattleDemo.Route) throws -> (HouseholdStore, MoveBoard) {
        let database = try HouseholdStore(), clock = HLCGenerator(), device = UUID()
        func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        try database.append(Commands.createHousehold(context: command()))
        let move = try SeattleDemo.seed(route, store: database, today: day, context: command)
        #expect(throws: MoveInputError.reference) { try SeattleDemo.seed(route, store: database, today: day, context: command) }
        return (database, try #require(try database.moveBoard(id: move)))
    }

    @Test func thePartialShipmentHasCompleteVolumeButNoHouseholdWeightForTheRequest() throws {
        let (store, move) = try setup(.partialShipment)
        let bill = try #require(move.charges.first { $0.value.kind == .extraRequested })
        let report = try store.compareShipment(moveID: move.move.id, chargeID: bill.id)
        let history = try #require(report.history)
        #expect(report.change == "+460 ft³" && report.figures.missing == .requestWeight)
        #expect(report.charge.value.amount.amountCents == 240_000)
        #expect(history.later.volume.range == "1,285–1,407 ft³")
        #expect(history.later.weight.recorded == 2 && history.later.weight.range == nil)
        #expect(history.included.lines == 2 && history.sharedUnits == [.volume])
        let draft = try store.shipmentDraft(report, includeRanges: true)
        #expect(draft.contains("1,285–1,407 ft³") && draft.contains("4,200.29 lb"))
        #expect(!draft.contains("4,150") && !draft.contains("Three private bags"))
        #expect(try !store.shipmentDraft(report, includeRanges: false).contains("1,285"))
    }

    @Test func offLoadRehearsalShowsTheTwoListsAndKeepsOneOlderReportForReview() throws {
        let (_, pickup) = try setup(.keptPickup)
        let cargo = Reconciliation(pickup)
        let camera = try #require(cargo.lines.first { $0.label == "Camera" })
        #expect(SeparateReview(camera, on: pickup).options == [.shipment])
        #expect(cargo.itemCount.total == 1 && cargo.itemCount.withheld == 4 && cargo.itemCount.loaded == 1)
        let (store, board) = try setup(.keptHome)
        let screen = HomeScreenIndex(board, today: day)
        #expect(screen.search("Camera").offLoad)
        #expect(screen.search("Camera").pending == 1)
        #expect(screen.unpacking.find("B-003", sticker: true).hasHiddenSeparate)
        let tagged = try #require(screen.unpacking.find("B-003", filter: .separate, sticker: true).rows.first)
        var review = try screen.unpacking.separateReview(tagged, on: board)
        #expect(review.options == [.here, .shipment] && review.line.quantity == 2)
        let incident = try #require(board.openIncidents.first)
        #expect(incident.title.contains("Received damaged") && incident.title.contains("disagree"))
        #expect(LossLetter(in: board, day: day).reports.first?.blocked == true)
        review.choice = .here
        review.count = "2"
        review.confirmed = true
        let clock = HLCGenerator(), device = UUID()
        let id = try store.saveSeparate(review, context: .init(deviceId: device, hlcGenerator: clock))
        let live = try #require(try store.moveBoard(id: board.move.id))
        let updated = HomeScreenIndex(live, today: day)
        #expect(updated.overview.personal == 2 && updated.overview.delivered == 0)
        #expect(updated.unpacking.isPersonal(item: review.line.id))
        #expect(updated.search("Reading lamps").rooms.first?.items.count == 1)
        #expect(updated.cargo.itemCount.total == screen.cargo.itemCount.total)
        #expect(updated.cargo.itemCount.received == screen.cargo.itemCount.received)
        let row = try #require(live.activity.first { $0.id == id })
        guard case .pickup(let source, let related)? = row.householdCheck else {
            Issue.record("Missing link to the pickup")
            return
        }
        #expect(source == review.line.pickupNote?.id && related?.personal == true)
        #expect(live.openIncidents.map(\.id) == [incident.id])
    }

    @Test func letterPracticeCoversAMixedGroupOneUnknownADifferentLossAndAnExtraCharge() throws {
        let (store, board) = try setup(.letter)
        #expect(board.openIncidents.count == 3)
        var session = LossSession(in: board, practice: true, day: day)
        #expect(session.letter.service == .washington)
        #expect(session.letter.available.count == 2)
        #expect(session.letter.available.allSatisfy { !$0.blocked && $0.carrier == "Sample Movers" })
        let set = try #require(session.letter.reports.first { $0.name == "Dining chair" })
        #expect(set.damaged == 1 && set.missing == 2 && set.requested == "42.13")
        try session.advance(in: board)
        session.write(.to, "Sample Movers")
        session.write(.from, "Rosa Ejemplo")
        session.write(.reference, "BOL-205-A")
        try session.advance(in: board)
        for report in session.letter.available {
            try session.include(report.id)
            session.write(.piece, try #require(report.suggestedName))
            if report.damaged > 0 { session.write(.detail, "One back split") }
            session.write(.money, try #require(report.requested))
            try session.advance(in: board)
        }
        #expect(session.letter.total == 14217)
        try session.advance(in: board)
        session.confirm(.privateCopy, true)
        session.confirm(.intent, true)
        let current = try store.helperBoard(id: board.move.id, household: board.move.householdId)
        let letter = try session.approved(in: current, owner: board.move.householdId)
        for expected in ["Practice only", "$142.17", "Dining chair", "One back split", "Oak table"] {
            #expect(letter.text.contains(expected))
        }
        for excluded in ["$250", "Private condition", "One group request", "$150", "$225", "$20.75", "$4,850"] {
            #expect(!letter.text.contains(excluded))
        }
        #expect(try store.moveBoard(id: board.move.id)?.openIncidents.map(\.id) == board.openIncidents.map(\.id))
    }

    @Test func theCartonExerciseStartsWithOneWholeGroupAndNoCheckmarks() throws {
        let (_, board) = try setup(.carton)
        let package = try #require(board.boxes.first)
        let session = try BoxPackingSession(board: board, boxID: package.id)
        #expect(session.planPreview.entries.first?.quantity == 6)
        #expect(session.planned.count == 1 && session.canRequest && session.sentPlan.isEmpty)
        #expect(session.startReview().extra.isEmpty && session.startReview().itemIDs.isEmpty)
        #expect(package.number == 8 && !package.hasReached(.packed) && package.captureIds.isEmpty)
    }

    @Test func fourDaysIsAViewOverTheRealCheckmarksAndBookings() throws {
        let (store, board) = try setup(.fourDays)
        func agenda(_ b: MoveBoard) -> [String] {
            b.agenda(today: day).groups(chronological: false).first { $0.id == .first }?.rows.map(\.id) ?? []
        }
        let before = board.schedule(today: day)
        #expect(board.items.count == 2 && !board.usesMover)
        #expect(board.nextStep(today: day).destination == .transport)
        #expect(agenda(board) == ["transport", "access", "curb-pickup"])
        #expect(board.agenda(today: day).groups(chronological: true).flatMap(\.rows) == before)
        let device = UUID(), clock = HLCGenerator()
        func save(_ key: String, done: Bool) throws -> MoveBoard {
            try store.saveMoveAction(.task(key, done: done), moveID: board.move.id, householdID: board.move.householdId,
                context: .init(deviceId: device, hlcGenerator: clock), custody: .init(deviceId: device, hlcGenerator: clock),
                measurement: nil)
            return try #require(try store.moveBoard(id: board.move.id))
        }
        let checked = try save("transport", done: true)
        #expect(agenda(checked) == ["access", "curb-pickup", "supplies"])
        #expect(checked.nextStep(today: day).destination == .schedule)
        let delivery = try #require(checked.schedule(today: day).first { $0.id == "curb-delivery" })
        let street = try save(delivery.completionKey, done: true)
        #expect(street.agenda(today: day).completed.count == 2)
        #expect(agenda(street).contains("curb-pickup"))
        _ = try save(delivery.completionKey, done: false)
        let reopened = try save("transport", done: false)
        #expect(reopened.schedule(today: day) == before)
        #expect(MoveCalendar(board: board, today: day).events == MoveCalendar(board: reopened, today: day).events)
        #expect(reopened.bookings.count == 1 && reopened.items.count == 2)
        #expect(reopened.boxes.isEmpty && reopened.stage == .planning)
    }

    @Test func aRepeatedPaperLabelAndRepeatedContentsAreIndependent() throws {
        let (db, initial) = try setup(.labels)
        let lookup = BoxFinder(initial)
        #expect(lookup.truck("Box 7", arrival: true, pendingOnly: true).count == 2)
        #expect(lookup.cargo.lines.count == 5 && lookup.cargo.itemCount.unchecked == 8)
        let blue = try #require(lookup.find("Blue tape").boxes.first)
        #expect(blue.pieces.first(where: { $0.disputed })?.name == "Mug")
        let choice = try BoxRelabel(on: initial, boxID: blue.id)
        #expect(choice.original == 7 && choice.replacement == 8)
        let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        _ = try db.relabelBox(choice, matched: true, context: context)
        let after = try #require(try db.moveBoard(id: initial.move.id))
        let now = BoxFinder(after)
        #expect(now.truck("Box 7", arrival: true, pendingOnly: true).count == 1)
        #expect(now.find("8").boxes.first?.note == "Blue tape")
        #expect(now.find("mug").items.first?.links.map(\.number) == [7, 8])
        #expect(now.cargo.itemCount.unchecked == 8 && now.cargo.boxCount.unchecked == 2)
    }

    @Test func weekdayRehearsalUsesTheActualLeapDayAndTheWrongCurbDay() throws {
        let (_, board) = try setup(.weekday)
        var edit = DateChange(board)
        edit.use(try edit.read("We need to shift pickup from Tuesday to Wednesday.\nChange delivery from Tuesday to Thursday."))
        let pickup = try #require(edit.questions.first)
        let options = try edit.alternatives(for: pickup, on: board)
        #expect(options.map(\.id) == ["2028-02-23", "2028-03-01"])
        #expect(options.allSatisfy { $0.continuing.count == 1 && $0.continuing[0].contains("Practice curb") })
        let march = try #require(options.last)
        #expect(march.conflicts.contains { $0.contains("Practice elevator") })
        #expect(march.conflicts.contains { $0.contains("before pickup") })
        #expect(board.move.dateWindow?.earliestOn.description == "2028-02-29")
    }

    @Test func aLateSubstitutionStillShowsWhatTheEarlierOfficeSaid() throws {
        let (_, board) = try setup(.bids)
        #expect(board.route == .interstate && board.offers.count == 4)
        let selected = try #require(BidPair.start(board))
        let pair = try #require(BidPair(board, selected, now: Date()))
        #expect(pair.next.first?.detail.contains("payee") == true && pair.next.first?.label == "B · #2")
        #expect(pair.difference.quoted == -57000 && pair.difference.known == 8000...53000)
        #expect(pair.lines.count == 4 && pair.b.access.count == 1)
        #expect(pair.providers.groups.count == 2)
        #expect(!pair.b.draft.contains("Fictional") && pair.b.draft.contains("$650.00"))
        let change = try #require(BidPair(board, .init(selected.a, board.offers[3].id), now: Date()))
        #expect(change.next.first?.source == selected.b && change.b.omission == .proposed)
    }

    @Test func threeOffersFromTheRehearsalStayAnchoredAcrossNavigationAndReadback() throws {
        let (store, board) = try setup(.bids)
        let first = try #require(BidPair.Display.start(board))
        let start = try #require(first.addingThird(on: board))
        let review = try #require(BidTrio(board, start, now: Date()))
        #expect(start.rows.map(\.number) == [1, 2, 3])
        #expect(review.versions.map(\.deposit) == ["$0.00", "$900.00", "$900.00"])
        #expect(review.versions.map(\.checkAccess) == [false, true, true])
        #expect(review.versions.map(\.subtotal) == ["$4,850.00", "$4,930.00–$5,380.00", "$4,020.00"])
        #expect(review.applicable == 2 && review.comparisons[2].common == .carrier)
        #expect(review.comparisons.compactMap(\.reversal) == ["BA"])
        #expect(review.services.count == 3 && review.cartons == .differentPlans)
        #expect(review.coverage.total == 4 && review.coverage.different == 3 && review.coverage.unchecked == 1)
        #expect(review.versions[1].missing.count == 2)
        #expect(review.versions[1].missing.joined().contains("Elevator"))
        let revised = try #require(start.alternatives(.b, on: board).first { $0.number == 4 })
        let new = try #require(start.replacing(.b, with: revised, on: board))
        let changed = try #require(BidTrio(board, new, now: Date()))
        #expect(changed.notices.count == 1)
        let alert = try #require(changed.notices.first?.alert)
        #expect(alert.offerID == first.b.id && alert.contextID == revised.id && alert.subject == .carrier)
        let current = try #require(try store.moveBoard(id: board.move.id))
        #expect(alert.evidence(in: current, now: Date())?.record?.value.subject == .carrier)
        #expect(new.current(current) && first.current(current))
        #expect(current.entries.map(\.id) == board.entries.map(\.id) && current.selected?.id == first.a.id)
        let turn = try #require(first.swapped(on: current)?.addingThird(on: current))
        #expect(turn.rows.map(\.number) == [2, 1, 3])
        let child = try #require(BidTrio(current, turn, now: Date())?.comparisons.first { $0.id == "AC" })
        let both = try #require(turn.display(child, on: current))
        let pair = try #require(BidPair(current, both.selection, now: Date()))
        #expect(pair.a.label == "A · #2" && pair.b.label == "B · #3")
        #expect(turn.explanation(for: pair) == "Offer #3 is B here and C in the three-offer review.")
        #expect(pair.a.draft.contains("$4,280.00"))
        #expect(!pair.a.draft.contains("4,020") && !pair.a.draft.contains("4,850") && !pair.a.draft.contains("Fictional"))
    }

    @Test func reviewInventoryFromBothPagesOfAPracticeEstimate() throws {
        let (store, initial) = try setup(.counts)
        let device = UUID(), clock = HLCGenerator()
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let record = try DocumentCommands.recordDocumentReceived(
            householdId: initial.move.householdId, moveId: initial.move.id, sha256: String(repeating: "5", count: 64),
            pageCount: 2, byteCount: 2000, channel: .fileImport, receivedAt: Date(), context: context())
        try store.append([record])
        try SeattleDemo.attachCountOffer(to: initial.move.id, document: record.streamId, store: store, context: context)
        let b = try #require(try store.moveBoard(id: initial.move.id))
        let offer = try #require(b.offers.first)
        #expect(offer.value.terms.vendor == "Practice Movers" && offer.value.terms.total?.amountCents == 485000)
        let draft = OfferScopeDraft(b, offer: offer)
        let pages = DocumentText(text: SpanNormalization.joinPages(SeattleDemo.offerPages), pageCount: 2)
        let list = try OfferListReview(pdf: pages, original: #require(draft.originalList), draft: draft)
        #expect(list.summary.gaps.count == 2 && list.summary.open.count == 3 && list.summary.unused.count == 3)
        #expect(list.summary.open.map(\.label).sorted() == ["Lamp", "Lamp", "Sectional"])
        #expect(list.summary.unused.map(\.reason) == [.unknown, .room, .hold])
    }

    @Test func previewOnlyLaborRateForACompletedShift() throws {
        let (_, b) = try setup(.rates)
        let log = try #require(b.crewLogs.first?.current?.value.shift)
        let source = try #require(b.crewRates(for: log).first)
        #expect(source.optionNumber == 1 && source.lineNumber == 1)
        #expect(source.minimum == 65 && source.basis == .worker && source.rate.amountCents == 5537)
        #expect(log.bill == .blank && log.finished)
        #expect(try CrewReview(log).observed.work == 61)
        #expect(b.charges.isEmpty)
    }

    @Test func reviewTheFictionalCompetingCrewLogs() throws {
        let (_, board) = try setup(.crew)
        let series = try #require(board.crewLogs.first)
        #expect(series.current == nil && series.versions.count == 10)
        let comparison = CrewResolution(series, in: board)
        #expect(comparison.differences == ["Time marks", "Earlier readings", "Waiting"])
        let checks = try series.heads.map { try CrewReview($0.value.shift) }
        #expect(checks.count == 2)
        let corrected = try #require(checks.first)
        #expect(corrected.observed.elapsed == 205)
        #expect(corrected.priceDifference?.delta == 4500...9000)
        #expect(corrected.timeDifference?.delta == 15...30)
        #expect(checks.last?.observed.elapsed == 203)
        #expect(board.charges.isEmpty)
    }

    @Test func closedMoveWithOverdueCareAndADifferentPurchase() throws {
        let (db, b) = try setup(.home)
        let home = HomeOverview(b, today: day)
        #expect(b.stage == .closed && home.delivered == 7 && home.acquired == 1 && home.rooms == 2)
        #expect(home.pending.map(\.title) == ["Service overdue", "Check warranty", "Check warranty"])
        let fridge = try #require(home.pending.first?.item.id)
        var job = try HomeWork(#require(b.homeSnapshot(fridge)), today: day)
        job.fields.provider = "Example Repair"
        job.fields.paid = "107.98"
        job.care = .repeatInterval
        job.confirmed = true
        let command = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator(), occurredAt: day.noon())
        try db.saveHomeChange(.service(job), context: command)
        let current = try #require(try db.moveBoard(id: b.move.id))
        #expect(current.homeHistory[fridge]?.serviceCost == 10798 && current.charges.isEmpty)
        #expect(HomeOverview(current, today: day).pending.map(\.title) == ["Check warranty", "Planned service", "Check warranty"])
        #expect(current.homeRecords[fridge]?.value.careOn == CalendarDate(year: 2027, month: 12, day: 17))
    }

    @Test func handoffStartsWithOneCartonAndOneSeparatePieceToReview() throws {
        let (db, b) = try setup(.handoff)
        let plan = BoxPlanner(b)
        #expect(b.stage == .planning && !b.usesMover)
        #expect(plan.cartons.count == 1)
        #expect(plan.cartons.first?.contents.map(\.label) == ["Blue mug"])
        #expect(plan.loose.map(\.label) == ["Reading chair"])
        let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        try db.append(plan.commit(to: b, reviewedWarnings: true, context: context))
        let board = try #require(try db.moveBoard(id: b.move.id))
        #expect(board.boxes.count == 1)
        #expect(Reconciliation(board).unchecked == 3)
        let box = try #require(board.boxes.first)
        let device = UUID(), clock = HLCGenerator()
        func send(_ action: MoveAction) throws -> MoveBoard {
            try db.saveMoveAction(action, moveID: board.move.id, householdID: board.move.householdId,
                                  context: .init(deviceId: device, hlcGenerator: clock),
                                  custody: .init(deviceId: device, hlcGenerator: clock), measurement: nil)
            return try #require(try db.moveBoard(id: board.move.id))
        }
        _ = try send(.stage(.pickup))
        let picked = try send(.condition(box.id, .box, .loaded, detail: nil, capture: nil))
        #expect(Reconciliation(picked).loaded == 1)
        let arrived = try send(.stage(.delivery))
        #expect(Reconciliation(arrived).received == 0)
        let received = try send(.condition(box.id, .box, .received, detail: nil, capture: nil))
        #expect(Reconciliation(received).received == 1)
        let closed = try send(.stage(.closed))
        #expect(Reconciliation(closed).unchecked == 2)
        #expect(closed.settledRooms.flatMap(\.boxes).map(\.id) == [box.id])
        #expect(closed.settledRooms.flatMap(\.items).isEmpty)
        _ = try send(.stage(.delivery))
        let mug = try #require(board.items.first { $0.label == "Blue mug" })
        let missing = try send(.condition(mug.id, .item, .missing, detail: nil, capture: nil))
        #expect(Reconciliation(missing).missing == 1 && missing.openIncidents.count == 1)
        let recovered = try send(.condition(mug.id, .item, .received, detail: nil, capture: nil))
        #expect(Reconciliation(recovered).received == 2 && recovered.openIncidents.isEmpty)
        #expect(recovered.settledRooms.flatMap(\.items).map(\.id) == [mug.id])
    }

    @Test func transportSeedOpensOnAnActualExclusionQuestion() throws {
        let (_, b) = try setup(.transport)
        let review = CoverageReview(.safeHaul, board: b)
        #expect(review.questions.first?.affected == ["Paintings"])
        #expect(b.prompts(now: day.noon()).contains { $0.title.contains("exclusions") })
        #expect(b.reservations.first?.value.terms.total?.amountCents == 72000)
        #expect(b.pickup?.earliestOn == day.shifted(21))
        #expect(EquipmentSizing(b).band?.count == 5)
    }

    @Test func disputeSeedPreservesOriginalBalanceAndRecord() throws {
        let (db, b) = try setup(.dispute)
        let extra = try #require(b.charges.first { $0.value.kind == .extraRequested })
        let breakdown = try db.compareShipment(moveID: b.move.id, chargeID: extra.id)
        #expect(b.route == .interstate && b.stage == .pickup)
        #expect(breakdown.change == "+460 ft³")
        #expect(breakdown.additions?.volume.lowCuFt == 85)
        #expect(breakdown.before?.volume.lowCuFt == 1190 && breakdown.after?.volume.highCuFt == 1395)
        #expect(MoveBalance(b).paidCents == 25000)
        #expect(breakdown.requestText(b, includeRanges: true).contains("$2,400.00"))
    }

    @Test func costWorksheetRequiresKnownInputsAndNeverCountsACreditedDepositAgain() throws {
        let (_, b) = try setup(.dispute)
        var sheet = TransportBudget()
        sheet.offerID = b.selected?.id
        let open = try sheet.compare(on: b)
        #expect(open.open.count == 7 && open.difference == nil)
        #expect(open.mover == 485000...485000)
        for key in TransportBudget.Expense.allCases { sheet.costs[key] = CostInput(low: "0") }
        sheet.costs[.rental] = .init(low: "4,500.55", high: "$4,650.75")
        sheet.costs[.coverage] = .init(low: "25")
        sheet.moverExtras = .init(low: "0", high: "100")
        let diy = try sheet.compare(on: b)
        #expect(diy.open.isEmpty && diy.selfMove == 452555...467575)
        #expect(diy.mover == 485000...495000)
        #expect(diy.difference?.contains("$174.25") == true)
        sheet.costs[.storage] = .init(low: "200")
        #expect(try sheet.compare(on: b).difference?.contains("overlap") == true)
        sheet.costs[.storage] = .init(low: "600")
        #expect(try sheet.compare(on: b).difference?.contains("mover range is lower") == true)
        sheet.costs[.storage] = .init(high: "1")
        #expect(throws: BudgetError.missingLower) { try sheet.compare(on: b) }
        sheet.costs[.storage] = .init(low: "1.01", high: "1")
        #expect(throws: BudgetError.reversed) { try sheet.compare(on: b) }
    }

    @Test func selectedBookingOnlyCountsOnceAndStaleWorksheetsFailClosed() throws {
        let (_, b) = try setup(.transport)
        let id = try #require(b.reservations.first?.id)
        var sheet = TransportBudget()
        sheet.selected = [id]
        let result = try sheet.compare(on: b)
        #expect(result.selfMove == 72000...72000 && result.difference == nil)
        sheet.selected.insert(UUID())
        #expect(throws: BudgetError.revised) { try sheet.compare(on: b) }
    }
}
#endif
