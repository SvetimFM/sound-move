import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

private func address(_ region: String, _ city: String = "Seattle", _ country: String = "US") -> Address {
    .init(line1: "111 Hidden Street", line2: nil, city: city, region: region, postalCode: "98101",
          country: country, latitude: nil, longitude: nil)
}
private let june = CalendarDate(year: 2027, month: 6, day: 17)
private func day(_ offset: Int) -> DateWindow {
    .init(earliestOn: june.shifted(offset), latestOn: june.shifted(offset), flexibility: .exact)
}
private func usd(_ cents: Int) -> Money { .init(amountCents: cents, currency: "USD") }
private func terms(_ price: Int = 485000, when: Int = 0, protection: ValuationType = .fullValue, vendor: String = "Sample Moving", identifier: String = "123") -> MoveTerms {
    .init(vendor: vendor, role: .broker, carrier: "Sample Truck", identifier: identifier, quoteType: .nonbinding,
          total: usd(price), deposit: usd(20000), pickup: day(when), delivery: day(6), valuation: protection,
          cancellationOn: june.shifted(-7), terms: nil, written: true, surveyed: true, cashOnly: true, blankFields: false)
}

private struct Trip {
    let generator = HLCGenerator()
    let device = UUID()
    let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: day(0), captureIntent: .quickEstimate)
    var events: [EventEnvelope] = []
    var boxes: [BoxProjection] = []
    var destination = address("WA", "Bellevue")
    var board: MoveBoard {
        let homes = [(move.originHomeId, address("WA")), (move.destinationHomeId, destination)].map {
            HomeProjection(id: $0.0, householdId: move.householdId, address: $0.1, kind: nil)
        }
        return MoveBoard(move: move, homes: homes, boxes: boxes, events: events)
    }
    func context() -> CommandContext { .init(deviceId: device, hlcGenerator: generator) }
    @discardableResult mutating func act(_ action: MoveAction) throws -> UUID {
        let row = try board.record(action, context: context())
        events.append(row)
        return row.streamId
    }
    mutating func box(_ id: UUID, delivered: Date? = nil) {
        boxes = [.init(id: id, householdId: move.householdId, homeId: move.originHomeId, roomId: UUID(),
                       number: 5, contentsSummary: "Private diary", fragile: true, captureIds: [], itemIds: [],
                       custodyByPoint: delivered.map { [.delivered: .init(occurredAt: $0, who: .me)] } ?? [:])]
    }
}

@Suite struct SeattleJourneyTests {
    @Test func aSizeChangeAtTheSamePriceAlsoAppearsInTheWrittenQuestions() throws {
        var trip = Trip()
        let first = try trip.act(.offer(terms(), kind: .estimate, baseline: nil, document: nil))
        let a = try #require(try ShipmentReading.parse(volume: "1,240", weight: ""))
        try trip.act(.measurement(first, a))
        let second = try trip.act(.offer(terms(), kind: .agreed, baseline: first, document: nil))
        let b = try #require(try ShipmentReading.parse(volume: "1,700", weight: ""))
        try trip.act(.measurement(second, b))
        let offer = try #require(trip.board.offers.last)
        let review = OfferReview(board: trip.board, offer: offer, now: Date())
        #expect(review.changes.map(\.field) == ["Shipment size"])
        #expect(review.changes.first?.before == "1,240 ft³" && review.changes.first?.after == "1,700 ft³")
        #expect(review.questions.contains("Shipment size"))
    }

    @Test func changedOfferFlagsAnExactDateUntilPickupIsSpecificallyRebooked() throws {
        var trip = Trip()
        let id = try trip.act(.offer(terms(when: 2), kind: .agreed, baseline: nil, document: nil))
        try trip.act(.plan(.professional, .mover, .timing, offer: id))
        #expect(trip.board.conflicts.contains { $0.contains("first set") })
        try trip.act(.book(.pickup, "Updated time", june.shifted(2), june.shifted(2)))
        #expect(trip.board.conflicts.isEmpty)
    }

    @Test func helpIsScopedToTheRouteAndService() throws {
        var trip = Trip()
        let a = CarrierHelp(trip.board)
        #expect(a.lossSource == CarrierHelp.waGuide)
        #expect(a.refusalSource == nil)
        #expect(a.lossSteps.contains("expected delivery"))
        #expect(a.contact == "1-888-333-9882")
        trip.destination = address("VA", "Arlington")
        let id = try trip.act(.offer(terms(), kind: .agreed, baseline: nil, document: nil))
        try trip.act(.plan(.professional, .mover, .cost, offer: id))
        let b = CarrierHelp(trip.board)
        #expect(b.contact == "1-888-368-7238")
        #expect(b.carrier == "Sample Truck")
        #expect(b.party?.contains("Broker") == true)
        #expect(b.refusalSource == CarrierHelp.federalRefusal)
        #expect(!b.lossSteps.contains("expected delivery"))
        try trip.act(.plan(.rental, .household, .timing, offer: nil))
        let diy = CarrierHelp(trip.board)
        #expect(diy.lossSource == nil && diy.party == nil && diy.contact == nil)
        #expect(!diy.lossSteps.contains("nine months"))
        trip.destination = address("", "", "ZZ")
        try trip.act(.plan(.professional, .household, .timing, offer: nil))
        #expect(CarrierHelp(trip.board).complaint == nil)
        #expect(CarrierHelp(trip.board).lossSource == nil)
    }

    @Test func jurisdictionRequiresTwoRecognizedUSRegions() {
        #expect(MoveRoute(from: address(" washington "), to: address("wa")) == .washington)
        #expect(MoveRoute(from: address("WA"), to: address("Illinois")) == .interstate)
        #expect(MoveRoute(from: address("CA"), to: address("California")) == .otherState)
        #expect(MoveRoute(from: nil, to: address("WA")) == .unknown)
        #expect(MoveRoute(from: address("WA"), to: address("WA","Seattle","CA")) == .unknown)
        #expect(MoveRoute(from: address("WA"), to: address("ZZ")) == .unknown)
        #expect(MoveRoute.unknown.registry == nil)
        #expect(MoveRoute.washington.registry?.host == "www.utc.wa.gov")
        #expect(MoveRoute.interstate.registry?.host == "ai.fmcsa.dot.gov")
    }

    @Test func registryDoesNotEndorseAnAmbiguousCompany() {
        let carrier = registration()
        func assess(name: String = "Acme Movers LLC", number: String = "1234567", route: MoveRoute = .interstate,
                    age: TimeInterval = 0, info: VendorRegistration? = nil) -> RegistryAssessment {
            let r = info ?? carrier
            let document = DocumentProjection(id: UUID(), householdId: UUID(), moveId: UUID(), sha256: "", pageCount: 2,
                byteCount: 140, channel: .fileImport, receivedAt: Date(), kind: .quote, classificationConfidence: 1,
                quoteExtraction: makeQuote(totalCents: 10000, vendorName: name), confirmedFacts: ["vendor.usdot": number],
                vendorRegistration: r)
            return RegistryAssessment(route: route, document: document, now: r.checkedAt.addingTimeInterval(age))
        }
        #expect(!assess().needsReview)
        #expect(assess().text.contains("Check household goods authority separately"))
        #expect(!assess().text.contains("lists household goods carrier authority"))
        #expect(assess(name: "Someone else").registration == nil)
        #expect(assess(number: "1112223").registration == nil)
        #expect(assess(age: 31 * 86400).registration == nil)
        #expect(assess(age: -100).registration == nil)
        #expect(assess(route: .washington).registration == nil)
        #expect(assess(info: registration(authorities: [])).registration == nil)
        #expect(assess(info: registration(operatingStatus: .notAuthorized)).registration == nil)
        for source in VendorRegistrationSource.allKnown {
            #expect(!assess(info: registration(source: source)).needsReview, "\(source)")
        }
        let elsewhere = assess(info: registration(source: .unrecognized("a_list_somewhere")))
        #expect(elsewhere.registration == nil && elsewhere.text.contains("Check the source"))
        let broker = registration(authorities: [.init(kind: .broker, status: .active)])
        #expect(assess(info: broker).needsReview)
        #expect(assess(info: broker).text.contains("Broker"))
    }

    @Test func manualCheckUsesExplicitHumanEvidenceAndRequiresFreshness() throws {
        var trip = Trip()
        let id = try trip.act(.offer(terms(identifier: "HG00123"), kind: .estimate, baseline: nil, document: nil))
        let offer = try #require(trip.board.offers.first)
        func review(_ board: MoveBoard, _ date: Date = Date()) -> OfferReview { .init(board: board, offer: offer, now: date) }
        #expect(review(trip.board).checkLabel.contains("Not checked"))
        #expect(review(trip.board).questions.contains("physically"))
        #expect(review(trip.board).findings.contains { $0.contains("cash") })
        #expect(throws: MoveInputError.registration) { try trip.board.record(.check(id, .matched, name: nil, number: nil), context: trip.context()) }
        #expect(throws: MoveInputError.registration) { try trip.board.record(.check(id, .matched, name: "Wrong name", number: "HG00123"), context: trip.context()) }
        #expect(throws: MoveInputError.registration) { try trip.board.record(.check(id, .matched, name: "Sample Moving", number: "HG00129"), context: trip.context()) }
        try trip.act(.check(id, .unresolved, name: "Wrong name", number: "123"))
        #expect(review(trip.board).checkLabel.contains("Recheck"))
        try trip.act(.check(id, .matched, name: "Sample Moving", number: "HG-00123"))
        #expect(review(trip.board).checkLabel.contains("recorded a match"))
        #expect(review(trip.board).carrierCheckLabel?.contains("Check the named") == true)
        try trip.act(.check(id, .matched, name: "Sample Truck", number: "HG00321", subject: .carrier, carrierPaper: "HG 00321"))
        #expect(review(trip.board).carrierCheckLabel?.contains("You checked") == true)
        #expect(review(trip.board).checkLabel.contains("recorded a match"))
        #expect(review(trip.board, Date().addingTimeInterval(32 * 86400)).checkLabel.contains("Recheck"))
        trip.destination = address("OR", "Portland")
        #expect(review(trip.board).checkLabel.contains("Recheck"))
    }

    @Test func aDifferentNamedCarrierRequiresAnIndependentCheck() throws {
        var trip = Trip()
        let v = MoveTerms(vendor: "Sample North", role: .carrier, carrier: "Sample South", identifier: "HG00123",
             quoteType: .binding, total: usd(30000), deposit: nil, pickup: nil, delivery: nil, valuation: .unknown,
             cancellationOn: nil, terms: nil, written: true, surveyed: true, cashOnly: false, blankFields: false)
        #expect(v.needsSeparateCarrierCheck)
        let id = try trip.act(.offer(v, kind: .estimate, baseline: nil, document: nil))
        try trip.act(.check(id, .matched, name: "Sample North", number: "HG00123"))
        let o = try #require(trip.board.offers.first)
        let review = OfferReview(board: trip.board, offer: o, now: Date())
        #expect(review.carrierCheckLabel?.contains("Check the named") == true)
        #expect(review.findings.contains { $0.contains("Two companies") })
        try trip.act(.check(id, .discrepancy, name: nil, number: nil, subject: .carrier))
        #expect(OfferReview(board: trip.board, offer: o, now: Date()).carrierCheckLabel?.contains("discrepancy") == true)
        trip.destination = address("ZZ", "", "ZZ")
        #expect(throws: MoveInputError.registration) {
            try trip.board.record(.check(id, .matched, name: "Sample North", number: "HG00123"), context: trip.context())
        }
        try trip.act(.check(id, .unresolved, name: "Sample North", number: "HG00123"))
        #expect(OfferReview(board: trip.board, offer: o, now: Date()).checkLabel.contains("Recheck"))
    }

    @Test func changedDatesConflictAndCompletionsSurviveReplay() throws {
        var trip = Trip()
        let first = try trip.act(.offer(terms(), kind: .estimate, baseline: nil, document: nil))
        try trip.act(.plan(.professional, .household, .timing, offer: first))
        let elevator = try trip.act(.book(.elevatorOrigin, "Elevator", june, june))
        try trip.act(.task("booking-" + elevator.uuidString, done: true))
        try trip.act(.task("utilities", done: true))
        #expect(trip.board.conflicts.isEmpty)
        let next = try trip.act(.offer(terms(522000, when: 1, protection: .releasedValue), kind: .proposed, baseline: first, document: nil))
        let offer = try #require(trip.board.offers.last)
        let review = OfferReview(board: trip.board, offer: offer, now: Date())
        #expect(review.changes.map(\.field) == ["Total", "Pickup", "Valuation"])
        #expect(trip.board.selected?.id == first)
        #expect(throws: MoveInputError.reference) { try trip.board.record(.plan(.professional, .shared, .cost, offer: next), context: trip.context()) }
        try trip.act(.book(.pickup, "New date", june.shifted(1), june.shifted(1)))
        #expect(trip.board.conflicts.contains { $0.contains("outside the offer") })
        #expect(trip.board.conflicts.contains { $0.contains("Elevator") })
        let window = DateWindow(earliestOn: june, latestOn: june.shifted(2), flexibility: .flexible)
        #expect(trip.board.conflicts(pickup: window, delivery: nil).count == 1)
        let replacement = try trip.act(.book(.elevatorOrigin, "Updated", june.shifted(1), june.shifted(1), replaces: elevator))
        #expect(trip.board.conflicts.contains { $0.contains("outside the offer") })
        #expect(trip.board.conflicts.contains { $0.contains("Updated") })
        #expect(!trip.board.conflicts.contains { $0.contains("Elevator") })
        #expect(trip.board.activity.contains { $0.id == elevator })
        #expect(throws: MoveInputError.reference) { try trip.board.record(.book(.elevatorOrigin, "Stale", june, june, replaces: elevator), context: trip.context()) }
        try trip.act(.delete(replacement))
        #expect(trip.board.conflicts.count == 2)
        #expect(trip.board.conflicts.contains { $0.contains("Elevator") })
        trip.events.reverse()
        let tasks = trip.board.schedule(today: june)
        #expect(tasks.first { $0.id == "utilities" }?.done == true)
        #expect(tasks.first { $0.id == "utilities" }?.due == june.shifted(-9))
        #expect(tasks.contains { $0.id == "post-pickup" })
        #expect(!tasks.contains { $0.id == "post-delivery" })
        try trip.act(.task("utilities", done: false))
        #expect(!trip.board.done.contains("utilities"))
        try trip.act(.plan(.container,.household,.cost,offer:nil))
        #expect(!trip.board.schedule(today: june).contains { $0.id.hasPrefix("check-") })
        #expect(trip.board.schedule(today: june).contains { $0.id == "container-pickup" })
    }

    @Test func noBlindCalendarSharingAndStableCivilDays() throws {
        var trip = Trip()
        let end = CalendarDate(year: 2027, month: 12, day: 31)
        let text = "Private,\nATTENDEE;A\\B " + String(repeating: "🏤", count: 18)
        try trip.act(.book(.reminder, text, end.shifted(-1), end))
        try trip.act(.task("utilities", done: true))
        let now = Date(timeIntervalSince1970: 0)
        let calendar = MoveCalendar(board: trip.board, today: june.shifted(-14))
        let content = String(decoding: calendar.export(now: now), as: UTF8.self)
        #expect(!content.contains("Private"))
        #expect(!content.contains("utilities"))
        #expect(!content.contains("111 Hidden Street"))
        #expect(!content.contains(trip.move.id.uuidString))
        #expect(content.contains("DTSTAMP:19700101T000000Z\r\n"))
        #expect(content.contains("DTSTART;VALUE=DATE:20271230\r\nDTEND;VALUE=DATE:20280101\r\n"))
        #expect(content.hasSuffix("END:VCALENDAR\r\n"))
        #expect(calendar.excludedPast > 0)
        #expect(calendar.excludedUndated > 0)
        let labeled = MoveCalendar(board: trip.board, today: june.shifted(-14), includeLabels: true)
        #expect(labeled.events.map(\.id) == calendar.events.map(\.id))
        let full = String(decoding: labeled.export(now: now), as: UTF8.self)
        #expect(full.contains("Private\\, ATTENDEE\\;A\\\\B"))
        #expect(!full.contains("\r\nATTENDEE"))
        #expect(full.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })
        #expect(full.replacingOccurrences(of: "\r\n ", with: "").contains(String(repeating: "🏤", count: 18)))
    }

    @Test func changedActiveProviderNeverRewritesOldEvidence() throws {
        var trip = Trip()
        let id = UUID()
        trip.box(id)
        let first = try trip.act(.offer(terms(), kind: .agreed, baseline: nil, document: nil))
        try trip.act(.plan(.professional, .shared, .timing, offer: first))
        let issue = try trip.act(.condition(id, .box, .damaged, detail: nil, capture: nil))
        let second = try trip.act(.offer(terms(700000), kind: .agreed, baseline: first, document: nil))
        try trip.act(.plan(.professional, .shared, .cost, offer: second))
        let original = try ClaimDraft(board: trip.board, incidentID: issue)
        #expect(original.text.contains("$4,850.00"))
        #expect(!original.text.contains("$7,000.00"))
        try trip.act(.delete(first))
        let redacted = try ClaimDraft(board: trip.board, incidentID: issue)
        #expect(!redacted.text.contains("$4,850.00"))
        #expect(!redacted.text.contains("$7,000.00"))
        #expect(redacted.missingEvidence.contains("No linked estimate or agreement"))
    }

    @Test func movingDayDatesAreCivil() throws {
        let zone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        for day in [CalendarDate(year: 2027, month: 3, day: 14), .init(year: 2027, month: 11, day: 7), .init(year: 2027, month: 1, day: 1)] {
            #expect(CalendarDate.civil(day.noon(zone: zone), zone: zone) == day)
            #expect(day.shifted(1).shifted(-1) == day)
        }
        #expect(CalendarDate(year: 2027, month: 1, day: 1).shifted(-1).description == "2026-12-31")
    }

    @Test func onlyValidCentsAffectTotals() throws {
        #expect(try MoveMoney.parse(" ") == nil)
        #expect(try MoveMoney.parse("0") == usd(0))
        #expect(try MoveMoney.parse("$2,400.01") == usd(240001))
        #expect(try MoveMoney.parse("19.9") == usd(1990))
        for bad in ["1e2","1,00","-1","2.001","3.","1..2","nan","10000000","٠١","$"] {
            #expect(throws: MoveInputError.price) { try MoveMoney.parse(bad) }
        }
    }

    @Test func balancesAndDisputesUseOnlyExplicitMatchingRevisionChain() throws {
        var trip = Trip()
        try trip.act(.money(.payment, usd(3500), reason: "Deposit before any offer"))
        #expect(MoveBalance(trip.board).differenceCents == nil)
        let first = try trip.act(.offer(terms(), kind: .estimate, baseline: nil, document: nil))
        try trip.act(.plan(.professional, .shared, .cost, offer: first))
        try trip.act(.money(.payment, usd(50000), reason: "Down payment"))
        let revision = try trip.act(.offer(terms(595000), kind: .agreed, baseline: first, document: nil))
        try trip.act(.plan(.professional, .shared, .cost, offer: revision))
        try trip.act(.money(.refund, usd(5000), reason: "Credit on revised price"))
        try trip.act(.money(.payment, usd(1100), reason: "Unrelated", link: .specified(nil)))
        let issue = try trip.act(.money(.extraRequested, usd(42000), reason: "Stairs"))
        let revised = MoveBalance(trip.board)
        #expect(revised.linkedPaidCents == 45000)
        #expect(revised.paidCents == 49600)
        #expect(revised.differenceCents == 550000)
        #expect(revised.unlinkedCount == 2)
        let changed = try trip.act(.offer(terms(612000, vendor: "Other LLC"), kind: .agreed, baseline: revision, document: nil))
        try trip.act(.plan(.professional, .shared, .cost, offer: changed))
        try trip.act(.money(.payment, usd(90000), reason: "Second company"))
        try trip.act(.money(.refund, usd(2000), reason: "First company", link: .specified(first)))
        let updated = MoveBalance(trip.board)
        #expect(updated.linkedPaidCents == 90000)
        #expect(updated.differenceCents == 522000)
        #expect(updated.paidCents == 137600)
        let unrelated = try trip.act(.offer(terms(580000), kind: .agreed, baseline: nil, document: nil))
        #expect(trip.board.payments(for: unrelated).isEmpty)
        let otherID = try trip.act(.offer(terms(610000, identifier: "321"), kind: .agreed, baseline: first, document: nil))
        #expect(trip.board.payments(for: otherID).isEmpty)
        let claim = try ClaimDraft(board: trip.board, incidentID: issue, includePayments: true)
        #expect(claim.text.contains("$500.00"))
        #expect(claim.text.contains("$20.00"))
        #expect(!claim.text.contains("$900.00"))
        #expect(!claim.text.contains("$11.00"))
        try trip.act(.delete(first))
        #expect(trip.board.payments(for: revision).count == 1)
        #expect(throws: MoveInputError.reference) {
            try trip.board.record(.money(.payment, usd(3000), reason: "Expired", link: .specified(first)), context: trip.context())
        }
    }

    @Test func equalRequestsKeepIndependentOutcomesApartFromPayments() throws {
        var trip = Trip()
        #expect(ExtraRequestHistory(trip.board).followUp == nil)
        let a = try trip.act(.money(.extraRequested, usd(240000), reason: "Shuttle"))
        let receipt = try trip.act(.money(.payment, usd(14922), reason: "Receipt"))
        let b = try trip.act(.money(.extraRequested, usd(240000), reason: "Stairs"))
        let resolution = try trip.act(.issue(a, .resolved, remedy: "Withdrawn", amount: nil))
        let balance = MoveBalance(trip.board)
        #expect(balance.requestedCents == 480000 && balance.paidCents == 14922)
        let history = ExtraRequestHistory(trip.board)
        #expect(history.followUp == "1 of 2 · Charge 2")
        #expect(history[a]?.description == "Charge 1 · Resolved")
        #expect(history[b]?.description == "Charge 2 · Open")
        #expect(history[receipt] == nil)
        #expect(history[a]?.label == trip.board.chargeReportLabel(a))
        #expect(history[b]?.label == trip.board.chargeReportLabel(b))
        let directory = IncidentDirectory(board: trip.board, reports: trip.board.incidents)
        for row in directory.rows {
            #expect(history[row.id]?.state == row.state && history[row.id]?.label == row.label)
        }
        try trip.act(.issue(b, .submitted, remedy: "Follow up", amount: usd(1703)))
        #expect(ExtraRequestHistory(trip.board)[b]?.description == "Charge 2 · Submitted")
        #expect(ExtraRequestHistory(trip.board).followUp == "1 of 2 · Charge 2")
        try trip.act(.issue(b, .resolved, remedy: "Office call", amount: nil))
        #expect(ExtraRequestHistory(trip.board).followUp == "0 of 2")
        try trip.act(.issue(a, .open, remedy: "Recheck", amount: nil))
        #expect(ExtraRequestHistory(trip.board).followUp == "1 of 2 · Charge 1")
        try trip.act(.delete(resolution))
        #expect(ExtraRequestHistory(trip.board).followUp == "1 of 2 · Charge 1")
        #expect(MoveBalance(trip.board) == balance)
        try trip.act(.delete(a))
        #expect(ExtraRequestHistory(trip.board).followUp == "0 of 1")
        #expect(ExtraRequestHistory(trip.board)[b]?.description == "Charge 1 · Resolved")
        #expect(ExtraRequestHistory(trip.board)[a] == nil)
        try trip.act(.delete(b))
        #expect(ExtraRequestHistory(trip.board).followUp == nil)
        #expect(MoveBalance(trip.board).paidCents == 14922)
        #expect(MoveBalance(trip.board).requestedCents == 0)
    }

    @Test func onlyThreeChargeNumbersAppearInTheFollowUpSummary() throws {
        var trip = Trip()
        for index in 1...18 {
            let id = try trip.act(.money(.extraRequested, usd(240000), reason: "Step \(index)"))
            if index == 1 { try trip.act(.issue(id, .resolved, remedy: nil, amount: nil)) }
        }
        let history = ExtraRequestHistory(trip.board)
        #expect(history.followUp == "17 of 18 · Charge 2, Charge 3, Charge 4, …")
        let last = try #require(trip.board.charges.last)
        #expect(history[last.id]?.description == "Charge 18 · Open")
    }

    @Test func separateRequestAndPaymentAndNoSilentClose() throws {
        var trip = Trip()
        let first = try trip.act(.offer(terms(), kind: .agreed, baseline: nil, document: nil))
        try trip.act(.plan(.professional,.shared,.cost,offer:first))
        try trip.act(.money(.payment, usd(20000), reason:"Deposit"))
        try trip.act(.money(.refund, usd(1000), reason:"Credit"))
        try trip.act(.money(.expense, usd(2500), reason:"Packing tape"))
        let incident = try trip.act(.money(.extraRequested, usd(240000), reason:"Disputed volume"))
        let balance = MoveBalance(trip.board)
        #expect(balance.paidCents == 19000)
        #expect(balance.requestedCents == 240000)
        #expect(balance.differenceCents == 466000)
        #expect(balance.expensesCents == 2500)
        let request = try #require(trip.board.charges.last)
        #expect(trip.board.itemizationRequest(request).contains("$4,850.00"))
        #expect(trip.board.itemizationRequest(request).contains("$2,400.00"))
        try trip.act(.stage(.closed))
        #expect(trip.board.nextStep(today: june).destination == .household)
        #expect(trip.board.openIncidents.count == 1)
        let draft = try ClaimDraft(board: trip.board, incidentID: incident)
        #expect(!draft.text.contains("Disputed volume"))
        #expect(!draft.text.contains("111 Hidden Street"))
        #expect(!draft.text.contains("$200.00"))
        #expect(try ClaimDraft(board: trip.board, incidentID: incident, includePayments: true).text.contains("$200.00"))
        try trip.act(.issue(incident, .submitted, remedy:"Refund", amount:usd(240000)))
        #expect(trip.board.openIncidents.count == 1)
        try trip.act(.issue(incident,.resolved,remedy:"Settled",amount:nil))
        #expect(trip.board.openIncidents.isEmpty)
        #expect(throws: MoveInputError.reference) { try ClaimDraft(board: trip.board, incidentID: incident) }
    }

    @Test func laterScanCanResolveLossButNotDamage() throws {
        var trip = Trip()
        let id = UUID()
        trip.box(id)
        try trip.act(.stage(.pickup))
        try trip.act(.condition(id,.box,.loaded,detail:nil,capture:nil))
        #expect(Reconciliation(trip.board).received == 0)
        #expect(Reconciliation(trip.board).missing == 0)
        #expect(Reconciliation(trip.board).unchecked == 1)
        let loss = try trip.act(.condition(id,.box,.missing,detail:nil,capture:nil))
        #expect(trip.board.openIncidents.first?.id == loss)
        trip.box(id, delivered: Date().addingTimeInterval(5))
        #expect(trip.board.openIncidents.isEmpty)
        #expect(Reconciliation(trip.board).received == 1)
        let damage = try trip.act(.condition(id,.box,.damaged,detail:"Dent",capture:nil))
        #expect(Reconciliation(trip.board).damaged == 1)
        #expect(trip.board.openIncidents.count == 1)
        let draft = try ClaimDraft(board: trip.board, incidentID: damage)
        #expect(!draft.text.contains("Private diary"))
        #expect(!draft.text.contains("Dent"))
        #expect(draft.missingEvidence.count >= 2)
        trip.events += trip.events
        #expect(trip.board.openIncidents.count == 1)
        trip.boxes = []
        #expect(trip.board.openIncidents.isEmpty)
        #expect(trip.board.activity.contains { $0.id == loss })
    }

    @Test func rejectsAccessCodesAndDanglingReferences() {
        let trip = Trip()
        #expect(throws: MoveInputError.access) { try trip.board.record(.journal(.note, "Door code 4521", capture: nil), context: trip.context()) }
        #expect(throws: MoveInputError.reference) { try trip.board.record(.condition(UUID(),.box,.loaded,detail:nil,capture:nil), context: trip.context()) }
        #expect(throws: MoveInputError.dates) { try trip.board.record(.book(.delivery,"Truck",june,june.shifted(-1)), context: trip.context()) }
        #expect(throws: MoveInputError.price) { try trip.board.record(.money(.payment,.init(amountCents: 10,currency:"CAD"),reason:"Payment"), context: trip.context()) }
    }

    @Test func listsPreserveNumbersAndNeverAutoImport() throws {
        let rows = try InventoryLine.parse("• 3 x Plates\n55 inch TV\n2×Chair\n- Lamp")
        #expect(rows.map(\.quantity) == [3,1,2,1])
        #expect(rows[1].label == "55 inch TV")
        #expect(rows[0].fragile)
        #expect(rows[2].size == .chair)
        #expect(throws: InventoryListError.self) { try InventoryLine.parse("0 x Books") }
        #expect(throws: InventoryListError.self) { try InventoryLine.parse("501 x Chair") }
        #expect(throws: MoveInputError.access) { try InventoryLine.parse("Alarm code 1234") }
    }
}

@Suite struct SeattleStreetScheduleTests {
    @Test func completionIsForJustOneStopInOnePlan() throws {
        var trip = Trip()
        trip.destination = address("WA")
        let offer = try trip.act(.offer(terms(), kind: .agreed, baseline: nil, document: nil))
        try trip.act(.plan(.professional, .household, .timing, offer: offer))
        func task(_ name: String) throws -> MoveTask {
            try #require(trip.board.schedule(today: june).first { $0.id == name })
        }
        let from = try task("post-pickup")
        let to = try task("post-delivery")
        #expect(from.street?.day == june && to.street?.day == june.shifted(6))
        #expect(!from.completionKey.contains("Hidden") && from.completionKey.count <= 128)
        try trip.act(.task(from.completionKey, done: true))
        try trip.act(.task(to.completionKey, done: true))
        try trip.act(.task("supplies", done: true))
        let doneAtFirst = try task("post-pickup")
        #expect(doneAtFirst.done)
        try trip.act(.money(.payment, usd(200), reason: "Deposit"))
        #expect(try task("post-pickup").done)
        try trip.act(.book(.pickup, "New plan", june.shifted(-1), june.shifted(-1)))
        #expect(try task("post-pickup").due == june.shifted(-4))
        #expect(try !task("post-pickup").done)
        #expect(try task("post-delivery").done)
        #expect(throws: MoveInputError.reference) {
            try trip.board.record(.task(from.completionKey, done: true), context: trip.context())
        }
        #expect(throws: MoveInputError.reference) {
            try trip.board.record(.task("post-pickup", done: true), context: trip.context())
        }
        trip.events.reverse()
        #expect(try task("post-delivery").done)
        #expect(try !task("post-pickup").done)
        trip.destination = .init(
            line1: "222 Sample Avenue", line2: nil, city: "Seattle", region: "WA",
            postalCode: "98103", country: "US", latitude: nil, longitude: nil)
        #expect(try !task("post-delivery").done)
        let revised = try task("post-delivery")
        try trip.act(.task(revised.completionKey, done: true))
        try trip.act(.plan(.container, .household, .timing, offer: nil))
        #expect(try !task("post-delivery").done)
        try trip.act(.plan(.professional, .household, .timing, offer: offer))
        #expect(try !task("post-delivery").done)
        #expect(try task("supplies").done)
    }

    @Test func earlyContainerAndTwoDifferentLocations() throws {
        var trip = Trip()
        trip.destination = address("WA")
        try trip.act(.plan(.container, .household, .timing, offer: nil))
        try trip.act(.book(.delivery, "Delivery", june.shifted(6), june.shifted(8)))
        let terms = ReservationTerms(
            vendor: "Example", kind: .container, equipment: "12 ft", fromCity: "Seattle", toCity: "Seattle",
            startWindow: day(-3), endWindow: day(1), coverage: nil, hours: nil, workers: nil, total: nil)
        try trip.act(.reservation(terms, supersedes: nil, document: nil))
        let stops = trip.board.streetStops
        #expect(stops.count == 2 && stops.allSatisfy(\.container))
        #expect(stops.first?.day == june.shifted(-3))
        #expect(stops.last?.day == june.shifted(6))
        let tasks = trip.board.schedule(today: june.shifted(-40))
        #expect(tasks.first { $0.id == "container-pickup" }?.due == june.shifted(-24))
        #expect(tasks.first { $0.id == "post-pickup" }?.due == june.shifted(-6))
        let calendar = MoveCalendar(board: trip.board, today: june.shifted(-40))
        let text = String(decoding: calendar.export(now: Date()), as: UTF8.self)
        for end in ["pickup", "delivery"] {
            #expect(text.contains("Check parking and placement at " + end))
            #expect(text.contains("Check container notice at " + end))
        }
        for privateField in ["Seattle", "Hidden Street", "98101", "Example", "street-container", "12 ft"] {
            #expect(!text.contains(privateField))
        }
        try trip.act(.book(.parkingOrigin, "Earlier permit", june.shifted(-4), june.shifted(-2)))
        #expect(trip.board.streetStops.first?.day == june.shifted(-4))
        trip.destination = address("WA", "Bellevue")
        #expect(trip.board.streetStops.count == 1)
    }

    @Test func ambiguousStartsDoNotBecomePermitDates() throws {
        var trip = Trip()
        // Both devices recorded their first booking before seeing the other one.
        let shared = trip.board
        let first = try shared.record(.book(.pickup, "First", june, june), context: trip.context())
        let other = try shared.record(
            .book(.pickup, "Other", june.shifted(2), june.shifted(2)),
            context:
                .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        trip.events = [other, first]
        let group = try #require(trip.board.competingDates.first)
        #expect(trip.board.streetStops.first?.day == nil)
        #expect(trip.board.streetStops.first?.signDay == nil)
        try trip.act(.chooseBooking(group, keeping: other.streamId))
        #expect(trip.board.streetStops.first?.day == june.shifted(2))
    }
}

@Suite struct SeattleUtilityDates {
    @Test func leavingAndArrivingRemainIndependentOfTransport() throws {
        var trip = Trip()
        try trip.act(.task("utilities", done: true))
        func task(_ home: UtilityHome) throws -> MoveTask {
            try #require(trip.board.schedule(today: june).first { $0.utility?.home == home && $0.bookingID == nil })
        }
        let old = try task(.old), new = try task(.new)
        #expect(!old.done && !new.done)
        #expect(old.due == june.shifted(-14) && new.due == nil)
        #expect(old.timing(today: june.shifted(-13)) == "Start now")
        #expect(old.timing(today: june.shifted(-14)) == "Today")
        #expect(old.timing(today: june.shifted(-15)) == "Tomorrow")
        #expect(new.timing(today: june) == "Date open")
        #expect(old.utility?.date == nil && new.utility?.date == nil)
        #expect(old.link == UtilityWords.link(.cityPortal) && new.link == nil)
        let offer = try trip.act(.offer(terms(), kind: .agreed, baseline: nil, document: nil))
        try trip.act(.plan(.professional, .household, .timing, offer: offer))
        #expect(try task(.new).due == june.shifted(-8))
        let before = try task(.new)
        let earlier = try #require(before.utility)
        try trip.act(.task(before.completionKey, done: true))
        try trip.act(.book(.utility, "Separate reminder", june, june.shifted(5)))
        try trip.act(.book(.parkingDestination, "Parking", june.shifted(6), june.shifted(7)))
        try trip.act(.money(.expense, usd(510), reason: "Postage"))
        try trip.act(.journal(.note, "Paper copy", capture: nil))
        #expect(try task(.new).done)
        let first = try trip.act(.utilityDay(earlier, june.shifted(-2)))
        #expect(try !task(.new).done)
        #expect(throws: MoveInputError.reference) { try trip.act(.utilityDay(earlier, june.shifted(7))) }
        #expect(throws: MoveInputError.reference) { try trip.act(.task(before.completionKey, done: true)) }
        #expect(throws: MoveInputError.reference) { try trip.act(.task("services-new", done: true)) }
        #expect(throws: MoveInputError.invalid) { try trip.act(.book(.servicesNew, "Arbitrary", june, june)) }
        var date = UtilityStop(trip.board, home: .new)
        #expect(date.bookingID == first && date.reminder == june.shifted(-16))
        #expect(throws: UtilityDateError.change) { try trip.act(.utilityDay(date, june.shifted(-2))) }
        #expect(throws: UtilityDateError.change) { try trip.act(.utilityDay(date, .init(year: 2027, month: 2, day: 29))) }
        try trip.act(.task(date.completion, done: true))
        let leaving = UtilityStop(trip.board, home: .old)
        let final = try trip.act(.utilityDay(leaving, june.shifted(9)))
        #expect(trip.board.pickup?.earliestOn == june && trip.board.delivery?.earliestOn == june.shifted(6))
        #expect(trip.board.conflicts.isEmpty && trip.board.selected?.id == offer)
        #expect(try task(.old).due == june.shifted(-5))
        #expect(try task(.new).done)
        #expect(!trip.board.done.contains("booking-" + final.uuidString))
        try trip.act(.task(task(.old).completionKey, done: true))
        try trip.act(.utilityDay(date, june.shifted(4)))
        date = UtilityStop(trip.board, home: .new)
        try trip.act(.utilityDay(date, june.shifted(-2)))
        trip.events.reverse()
        #expect(try !task(.new).done)
        #expect(try task(.old).done)
        try trip.act(.task(task(.new).completionKey, done: true))
        try trip.act(.book(.delivery, "Truck date", june.shifted(5), june.shifted(5)))
        #expect(try !task(.new).done)
        #expect(try task(.new).utility?.date == june.shifted(-2))
        #expect(try task(.old).done)
        try trip.act(.task(task(.new).completionKey, done: true))
        trip.destination = address("WA", "Redmond")
        #expect(try !task(.new).done)
        #expect(try task(.old).done)
        try trip.act(.stage(.closed))
        #expect(try task(.old).done)
        #expect(try task(.new).due == june.shifted(-16))
    }

    @Test func deletingARevisionRequiresAnotherCheckEvenIfTheEarlierDayWasChecked() throws {
        var trip = Trip()
        try trip.act(.utilityDay(UtilityStop(trip.board, home: .old), june))
        try trip.act(.utilityDay(UtilityStop(trip.board, home: .new), june))
        let old = UtilityStop(trip.board, home: .old)
        let new = UtilityStop(trip.board, home: .new)
        let firstID = try #require(old.bookingID)
        for key in [new.completion,new.dayCompletion,old.completion,old.dayCompletion] {
            try trip.act(.task(key, done: true))
        }
        #expect(throws: MoveInputError.reference) {
            try trip.act(.task("booking-" + firstID.uuidString, done:true))
        }
        let revision = try trip.act(.utilityDay(old, june.shifted(2)))
        let revisionDay = UtilityStop(trip.board, home: .old)
        let changes = try trip.board.batch(.delete(revision),context:trip.context(),custody:trip.context())
        #expect(changes.count==2)
        guard case .moveTaskChanged(let reset) = changes[1].event else { Issue.record("Missing reset"); return }
        #expect(!reset.done && reset.key=="services-old")
        trip.events += changes.reversed()
        let restored = UtilityStop(trip.board, home:.old)
        #expect(restored.date==june && restored.bookingID==firstID)
        #expect(restored != old && restored.completion != revisionDay.completion)
        #expect(throws:MoveInputError.reference){try trip.act(.utilityDay(old,june.shifted(3)))}
        #expect(throws:MoveInputError.reference){try trip.act(.task(old.dayCompletion,done:true))}
        let checks=trip.board.schedule(today:june)
        #expect(checks.filter { $0.utility?.home == .old && !$0.done }.count == 2)
        #expect(checks.filter { $0.utility?.home == .new && $0.done }.count == 2)
        #expect(trip.board.activity.contains { $0.title=="Recheck after a date removal" })
    }

    @Test func twoPhonesCannotSilentlyPickAnAccountDay() throws {
        var trip = Trip()
        let h = UtilityStop(trip.board, home: .new)
        let a = try trip.board.record(.utilityDay(h, june.shifted(-3)), context: trip.context())
        let b = try trip.board.record(.utilityDay(h, june.shifted(2)), context: trip.context())
        trip.events += [b, a]
        let options = try #require(trip.board.competingDates.first)
        #expect(options.kind == .servicesNew)
        let waiting = UtilityStop(trip.board, home: .new)
        #expect(waiting.disputed && waiting.bookingID == nil && waiting.date == nil && waiting.reminder == nil)
        #expect(throws: MoveInputError.reference) { try trip.act(.utilityDay(waiting, june)) }
        #expect(throws: MoveInputError.reference) { try trip.act(.task(waiting.completion, done: true)) }
        let paused = PhoneReminderDates(trip.board, options: .init(timeline: true), today: june.shifted(-31))
        #expect(paused.waitingForDates && paused.days.isEmpty)
        let cal = MoveCalendar(board: trip.board, today: june.shifted(-45))
        #expect(!cal.events.contains { $0.title.contains("utility date") || $0.title.contains("new home") })
        try trip.act(.chooseBooking(options, keeping: a.streamId))
        let ready = UtilityStop(trip.board, home: .new)
        #expect(!ready.disputed && ready.bookingID == a.streamId && ready.date == june.shifted(-3))
        #expect(ready.completion != h.completion && ready.completion != waiting.completion)
        #expect(ready.completion.count < 128 && !ready.completion.contains("Hidden"))
        let s = MoveCalendar(board: trip.board, today: june.shifted(-45))
        let ics = String(decoding: s.export(now: Date()), as: UTF8.self)
        #expect(ics.contains("New home · utility date") && ics.contains("Confirm service at the new home"))
        for field in ["Seattle", "Hidden", "Bellevue", "98101", ready.completion, "City Light", "account"] {
            #expect(!ics.contains(field))
        }
        try trip.act(.task(ready.completion, done: true))
        let p = PhoneReminderDates(trip.board, options: .init(timeline: true), today: june.shifted(-31))
        #expect(p.days.contains(june.shifted(-3)) && !p.days.contains(june.shifted(-17)))
    }
}

extension SeattleJourneyTests {
    @Test func similarNamesAndPunctuatedNumbersCannotCarryMoneyOrReceiptsOntoAnotherAgreement() throws {
        var trip = Trip()
        let first = try trip.act(
            .offer(
                terms(168000, vendor: "Example Rainier", identifier: "USDOT 12345"), kind: .estimate, baseline: nil,
                document: nil))
        try trip.act(.money(.payment, usd(48789), reason: "Prior private deposit", link: .specified(first)))
        for revised in [
            terms(168000, vendor: "ExampleRainier", identifier: "USDOT 12345"),
            terms(168000, vendor: "Example Rainier", identifier: "USDOT 1234.5"),
        ] {
            let id = try trip.act(.offer(revised, kind: .agreed, baseline: first, document: nil))
            try trip.act(.plan(.professional, .shared, .timing, offer: id))
            let issue = try trip.act(.money(.extraRequested, usd(50000), reason: "Extra service"))
            let balance = MoveBalance(trip.board)
            #expect(balance.paidCents == 48789)
            #expect(balance.linkedPaidCents == 0)
            #expect(balance.unlinkedCount == 1)
            #expect(trip.board.billingChain(for: id) == [id])
            let draft = try ClaimDraft(board: trip.board, incidentID: issue, includePayments: true)
            #expect(!draft.text.contains("$487.89"))
            let review = try ClaimReview(board: trip.board, incidentID: issue)
            #expect(!review.records.contains { $0.detail.contains("487.89") })
        }
        #expect(trip.board.payments(for: first).count == 1)
    }
}

extension SeattleJourneyTests {
    @Test func receiptReviewKeepsHeldMoneyPrivateAcrossBillsCostAndClaimCopies() throws {
        var t = Trip()
        let a = try t.act(.offer(terms(identifier: "HG00124"), kind: .estimate, baseline: nil, document: nil))
        let privateID = try t.act(.money(.payment, usd(48789), reason: "Other office receipt", link: .specified(a)))
        let b = try t.act(.offer(terms(identifier: "HG00125"), kind: .agreed, baseline: a, document: nil))
        let identical = try t.act(.offer(terms(identifier: "HG00125"), kind: .agreed, baseline: nil, document: nil))
        try t.act(.plan(.professional, .shared, .cost, offer: b))
        let other = try t.act(.money(.payment, usd(74000), reason: "Other bid", link: .specified(identical)))
        let unassigned = try t.act(.money(.payment, usd(1100), reason: "Unlinked", link: .specified(nil)))
        let direct = try t.act(.money(.payment, usd(12015), reason: "Private note"))
        let issue = try t.act(.money(.extraRequested, usd(20000), reason: "Extra stop"))
        let board = t.board
        #expect(board.reference(for: b).hasPrefix("#2 · "))
        #expect(board.reference(for: identical).hasPrefix("#3 · "))
        let summary = MoveBalance(board).receipts
        let notice = try #require(summary.warning)
        #expect(notice.contains("offers #1 and #2"))
        #expect(notice.contains("registration changed"))
        #expect(summary.held == 1 && summary.count == 4 && summary.included == 1)
        #expect(summary.linkedCents == 12015)
        for (id, fragment) in [
            (privateID, "Left out"), (direct, "Included"), (other, "Another offer"), (unassigned, "No linked offer"),
        ] {
            let charge = try #require(board.charges.first { $0.id == id })
            #expect(summary.explanation(charge)?.contains(fragment) == true)
        }
        let bill = DeliveryContext(board, now: Date())
        #expect(bill.linked == 12015 && bill.excluded == 3)
        #expect(bill.receiptWarning == notice && bill.block != nil)
        let sheet = MoveCostSheet(
            title: "Moving company", method: .professional, offerId: b, reservationIds: [], lines: [], checked: [],
            aligned: false)
        let costs = try CostSubtotal(sheet, board: board)
        #expect(costs.linkedPayments == 12015)
        #expect(costs.open.contains(notice))
        try t.act(.plan(.professional, .shared, .cost, offer: a))
        let review = try ClaimReview(board: t.board, incidentID: issue)
        #expect(review.receiptWarning == notice)
        var choice = ClaimSelection()
        choice.records = [privateID]
        #expect(throws: ClaimReviewError.stale) { try review.selected(choice) }
        choice.records = [direct]
        let copy = try review.selected(choice)
        let draft = try ClaimDraft(board: t.board, incidentID: issue, includePayments: true)
        for text in [copy.pdfText, copy.text, draft.text] {
            #expect(text.contains("$120.15"))
            for fragment in [
                "Other office receipt", "$487.89", "$740.00", "$11.00", "Private note", notice, privateID.uuidString,
            ] {
                #expect(!text.contains(fragment))
            }
        }
    }

    @Test func receiptsCanReachZeroAndReverseWithoutJumpingAnInterveningCompany() throws {
        var t = Trip()
        let a = try t.act(.offer(terms(identifier: "HG00124"), kind: .estimate, baseline: nil, document: nil))
        let deposit = try t.act(.money(.payment, usd(48789), reason: "Paid", link: .specified(a)))
        let b = try t.act(.offer(terms(identifier: "HG00125"), kind: .agreed, baseline: a, document: nil))
        let c = try t.act(.offer(terms(identifier: "HG-00124"), kind: .agreed, baseline: b, document: nil))
        let d = try t.act(.offer(terms(500000, identifier: "HG-00124"), kind: .agreed, baseline: a, document: nil))
        let held = ReceiptSummary(t.board, for: c)
        #expect(held.held == 1 && held.included == 0)
        #expect(held.net == "No linked payments or refunds")
        try t.act(.plan(.professional, .shared, .cost, offer: d))
        let refund = try t.act(.money(.refund, usd(48789), reason: "Full refund"))
        let paid = MoveBalance(t.board)
        #expect(paid.receipts.included == 2 && paid.receipts.net == "$0.00")
        #expect(paid.receipts.warning == nil)
        try t.act(.money(.refund, usd(2), reason: "Adjustment"))
        var outsider = Trip()
        try outsider.act(.money(.payment, usd(999), reason: "Different household"))
        t.events.append(contentsOf: outsider.events)
        t.events.reverse()
        let replay = MoveBalance(t.board)
        #expect(replay.receipts.count == 3 && replay.receipts.included == 3)
        #expect(replay.paidCents == -2 && replay.receipts.net == MoveMoney.usd(-2))
        try t.act(.delete(b))
        #expect(t.board.billingChain(for: c) == [c])
        try t.act(.delete(refund))
        #expect(MoveBalance(t.board).linkedPaidCents == 48787)
        try t.act(.delete(a))
        let final = MoveBalance(t.board)
        #expect(final.receipts.count == 2 && final.receipts.included == 1)
        #expect(final.linkedPaidCents == -2)
        let original = try #require(t.board.charges.first { $0.id == deposit })
        #expect(final.receipts.explanation(original)?.contains("No linked offer") == true)
        #expect(t.board.reference(for: d).hasPrefix("#2 · "))
    }
}

extension SeattleJourneyTests {
    @Test func aThousandReceiptsAcrossFortyVersionsStayPartitionedDownToTheCent() throws {
        var t = Trip()
        var ids = [UUID]()
        for i in 0..<40 {
            let number = i < 21 ? "HG00123" : "HG00124"
            let parent = i == 1 ? nil : i == 2 ? ids[0] : ids.last
            let id = try t.act(
                .offer(
                    terms(90000 + i, identifier: number), kind: i == 0 ? .estimate : .agreed, baseline: parent,
                    document: nil))
            ids.append(id)
        }
        try t.act(.plan(.professional, .household, .cost, offer: ids.last))
        let initial = t.board
        var all = 0
        var linked = 0
        for i in 0..<1000 {
            let cents = MoveMoney.upperBound - i
            let refund = i % 3 == 0
            let slot = i % 40
            let id = slot == 1 ? nil : ids[slot]
            let row = try initial.record(
                .money(refund ? .refund : .payment, usd(cents), reason: "Receipt", link: .specified(id)),
                context: t.context())
            t.events.append(row)
            if i % 17 == 0 { t.events.append(row) }
            all += refund ? -cents : cents
            if slot >= 21 { linked += refund ? -cents : cents }
        }
        t.events.reverse()
        let board = t.board
        let result = MoveBalance(board)
        #expect(result.paidCents == all)
        #expect(result.linkedPaidCents == linked)
        #expect(result.receipts.included == 19 * 25)
        #expect(result.receipts.held == 20 * 25)
        #expect(result.receipts.count == 1000 && result.unlinkedCount == 525)
        #expect(board.charges.allSatisfy { result.receipts.explanation($0) != nil })
        #expect(board.payments(for: ids.last).count == 19 * 25)
        let baseline = try #require(board.selected)
        let preview = ReceiptPreview(board, revising: baseline, to: baseline.value.terms)
        #expect(preview?.warning?.contains("500 earlier receipts") == true)
        #expect(preview?.included?.contains(MoveMoney.usd(linked)) == true)
    }
}
