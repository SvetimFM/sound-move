import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func usd(_ cents: Int) -> Money { .init(amountCents: cents, currency: "USD") }

private struct Options {
    let day = CalendarDate(year: 2028, month: 3, day: 8)
    let household = UUID()
    let device = UUID()
    let clock = HLCGenerator()
    let from = UUID(), to = UUID(), move = UUID(), room = UUID()
    var events = [EventEnvelope]()
    var inventory = [ItemProjection]()
    var window: DateWindow { .init(earliestOn: day, latestOn: day, flexibility: .exact) }
    var board: MoveBoard {
        let trip = MoveProjection(
            id: move, householdId: household, originHomeId: from, destinationHomeId: to,
            dateWindow: window, captureIntent: .quickEstimate)
        let homes = [(from, "Seattle"), (to, "Bellevue")].map {
            HomeProjection(
                id: $0.0, householdId: household,
                address: .init(
                    line1: "72 Private Way", line2: nil,
                    city: $0.1, region: "WA", postalCode: "98100", country: "US", latitude: nil, longitude: nil),
                kind: nil)
        }
        return .init(move: trip, homes: homes, items: inventory, events: events.reversed())
    }
    mutating func chair(undecided: Bool = false, approximate: Bool = false) {
        let piece = InventoryLine("Private chair")
        inventory.append(
            .init(
                id: UUID(), householdId: household, homeId: from, roomId: room, label: piece.label,
                category: .furniture, quantity: 1, quantityIsEstimate: approximate, volumeRange: piece.volume,
                weightRange: piece.weight,
                dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: undecided ? .undecided : .move)
        )
    }
    var now: Date { day.noon() }
    func record(_ action: MoveAction) throws -> EventEnvelope {
        try board.record(action, context: .init(deviceId: device, hlcGenerator: clock, occurredAt: now))
    }
    @discardableResult mutating func save(_ action: MoveAction) throws -> UUID {
        let envelope = try record(action)
        events.append(envelope)
        return envelope.streamId
    }
    func draft(_ name: String, method: MoveCostSheetMethod, low: String, high: String = "") throws -> CostDraft {
        var d = CostDraft(board, method: method)
        d.title = name
        if !low.isEmpty {
            var cost = CostLineInput()
            cost.rate = .init(low: low, high: high)
            d.lines = [try cost.calculate().line]
        }
        d.checked = Set(MoveCostCategory.allKnown)
        d.aligned = true
        return d
    }
    func offerAction(_ cents: Int?, role: VendorRole = .carrier, earlier: UUID? = nil) -> MoveAction {
        let terms = MoveTerms(
            vendor: "Fictional Harbor", role: role, carrier: nil, identifier: "HG000001", quoteType: .binding,
            total: cents.map(usd), deposit: usd(12000), pickup: window, delivery: window, valuation: .fullValue,
            cancellationOn: day,
            terms: "Refundable", written: true, surveyed: true, cashOnly: false, blankFields: false)
        return .offer(terms, kind: earlier == nil ? .estimate : .proposed, baseline: earlier, document: nil)
    }
    func rental(_ cents: Int?, prior: UUID? = nil) -> MoveAction {
        .reservation(
            .init(
                vendor: "Sample truck", kind: .truck, equipment: nil, fromCity: "Seattle", toCity: "Bellevue",
                startWindow: window, endWindow: window, coverage: nil, hours: nil, workers: nil, total: cents.map(usd)),
            supersedes: prior, document: nil)
    }
}

@Suite struct CostOptionTests {
    @Test func fourAlternativesNeverBookAndUnknownOrOverlappingCostsNeverWin() throws {
        var h = Options()
        h.chair()
        let rental = try h.save(.saveCost(h.draft("Truck", method: .rental, low: "850", high: "930")))
        let container = try h.save(.saveCost(h.draft("Weekend", method: .container, low: "930", high: "1140")))
        let own = try h.save(.saveCost(h.draft("Family van", method: .selfMove, low: "300", high: "360")))
        let broker = try h.save(h.offerAction(10900, role: .broker))
        var professional = try h.draft("Low mover quote", method: .professional, low: "")
        professional.offerID = broker
        professional.checked = Set(MoveCostCategory.allKnown)
        professional.aligned = true
        let mover = try h.save(.saveCost(professional))
        #expect(h.board.costOptions.count == 4 && h.board.plan == nil && h.board.bookings.isEmpty)
        #expect(h.board.charges.isEmpty && h.board.observations.isEmpty)
        let overlap = try CostComparison(h.board, leftID: rental, rightID: container, now: h.now)
        #expect(overlap.difference == nil && overlap.explanation.contains("overlap"))
        let pair = try CostComparison(h.board, leftID: rental, rightID: own, now: h.now)
        #expect(pair.difference == 49000...63000 && pair.lower == own)
        let unverified = try CostComparison(h.board, leftID: mover, rightID: own, now: h.now)
        #expect(unverified.difference == nil && unverified.left.comparable == nil)
        #expect(unverified.left.open.contains { $0.contains("actual carrier") })
        #expect(unverified.left.subtotal?.cents == 10900...10900)
        #expect(throws: CostError.selection) { try CostComparison(h.board, leftID: own, rightID: own, now: h.now) }
        #expect(throws: CostError.selection) {
            try CostComparison(Options().board, leftID: own, rightID: container, now: h.now)
        }
        let tie = try h.save(.saveCost(h.draft("Same rates", method: .container, low: "300", high: "360")))
        #expect(try CostComparison(h.board, leftID: tie, rightID: own, now: h.now).explanation.contains("match"))
        var partial = try h.draft("Missing help", method: .rental, low: "5")
        partial.checked.remove(.labor)
        let cheap = try h.save(.saveCost(partial))
        let gap = try CostComparison(h.board, leftID: own, rightID: cheap, now: h.now)
        #expect(gap.lower == nil && gap.right.open.contains { $0.contains("unloading") })
        partial.aligned = true
        #expect(throws: CostError.coverage) { try h.record(.saveCost(partial)) }
        try h.save(.plan(.selfMove, .household, .timing, offer: nil))
        #expect(h.board.plan?.method == .selfMove && h.board.costOptions.count == 6)
    }

    @Test func offerTotalsApplyChargesOnceAndMoneyRemainsIndependent() throws {
        var h = Options()
        h.chair()
        var requirements = RequirementsDraft(h.board)
        requirements.selected = [.packing, .stairs]
        try h.save(.requirements(requirements))
        let offerID = try h.save(h.offerAction(140_000))
        let offer = try #require(h.board.offers.first)
        var review = OfferScopeDraft(h.board, offer: offer)
        review.markUncheckedLinesListed()
        for i in review.answers.indices {
            if review.answers[i].id == .packing {
                review.answers[i].treatment = .included
            } else {
                review.answers[i].treatment = .extra
                review.answers[i].low = "60.05"
                review.answers[i].high = "80.19"
            }
        }
        try h.save(.scope(review))
        var draft = try h.draft("Movers", method: .professional, low: "10.10")
        draft.offerID = offerID
        draft.checked = Set(MoveCostCategory.allKnown)
        draft.aligned = true
        try h.save(.saveCost(draft))
        let first = try #require(h.board.costReviews(now: h.now).first)
        #expect(first.subtotal?.cents == 147015...149029 && first.comparable == nil)
        try h.save(
            .check(
                offerID, .matched, name: "Fictional Harbor", number: "HG000001",
                inquiry: .init(authority: .carrierActive, phone: .same, callback: .confirmed)))
        try h.save(.money(.payment, usd(12000), reason: "Deposit", link: .specified(offerID)))
        try h.save(.money(.refund, usd(2000), reason: "Partial refund", link: .specified(offerID)))
        try h.save(.money(.expense, usd(500), reason: "Supplies", link: .specified(nil)))
        let paid = try #require(h.board.costReviews(now: h.now).first)
        #expect(paid.comparable == 147015...149029)
        #expect(paid.subtotal?.linkedPayments == 10000 && paid.subtotal?.sources.count == 2)
        #expect(h.board.costReviews(now: h.now.addingTimeInterval(31 * 86400)).first?.comparable == nil)
        let extra = try h.save(.money(.extraRequested, usd(240000), reason: "Request", link: .specified(offerID)))
        let dispute = try #require(h.board.costReviews(now: h.now).first)
        #expect(dispute.subtotal?.cents == first.subtotal?.cents && dispute.comparable == nil)
        #expect(dispute.open.contains { $0.contains("extra request") })
        try h.save(.issue(extra, .resolved, remedy: nil, amount: nil))
        #expect(h.board.costReviews(now: h.now).first?.comparable == paid.comparable)
        var excluded = OfferScopeDraft(h.board, offer: offer)
        excluded.answers[0].treatment = .excluded
        try h.save(.scope(excluded))
        #expect(h.board.costReviews(now: h.now).first?.subtotal == nil)
        #expect(throws: CostError.changed) { try h.record(.saveCost(draft)) }
        draft.recheck(h.board)
        #expect(!draft.aligned && draft.checked.isEmpty)
        #expect(try CostSubtotal(draft.sheet, board: h.board).open.contains { $0.contains("exclusions") })
        let revision = try h.save(h.offerAction(200000, earlier: offerID))
        #expect(h.board.latestCostOffers.map(\.id) == [revision])
        draft.recheck(h.board)
        #expect(throws: CostError.earlier) { try h.record(.saveCost(draft)) }
        draft.offerID = revision
        // The new base replaces the old one. The separate $10.10 stays.
        let quoted = try CostSubtotal(draft.sheet, board: h.board)
        #expect(quoted.cents == 201010...201010 && quoted.sources.count == 1)
        try h.save(.delete(revision))
        #expect(throws: CostError.changed) { try h.record(.saveCost(draft)) }
    }

    @Test func unknownPriceAndZeroStayDifferentAndCompetingBookingsCannotStack() throws {
        var h = Options()
        h.chair()
        let first = try h.save(h.rental(nil))
        var draft = try h.draft("Rental", method: .rental, low: "")
        draft.reservations = [first]
        try h.save(.saveCost(draft))
        #expect(h.board.costReviews(now: h.now).first?.subtotal?.cents == nil)
        let sibling = try h.record(h.rental(90_000, prior: first))
        let second = try h.save(h.rental(0, prior: first))
        #expect(h.board.costReviews(now: h.now).first?.changes.isEmpty == false)
        #expect(throws: CostError.changed) { try h.record(.saveCost(draft)) }
        draft.recheck(h.board)
        #expect(throws: CostError.earlier) { try h.record(.saveCost(draft)) }
        draft.reservations = [second]
        let zero = try CostSubtotal(draft.sheet, board: h.board)
        #expect(zero.cents == 0...0)
        h.events.append(sibling)
        #expect(throws: CostError.changed) { try h.record(.saveCost(draft)) }
        draft.recheck(h.board)
        draft.reservations.insert(sibling.streamId)
        #expect(throws: CostError.duplicated) { try h.record(.saveCost(draft)) }
        draft.reservations.remove(second)
        #expect(try CostSubtotal(draft.sheet, board: h.board).open.contains { $0.contains("updates") })
        let later = try h.save(h.rental(81000, prior: sibling.streamId))
        draft.reservations = [second, later]
        draft.recheck(h.board)
        #expect(throws: CostError.duplicated) { try h.record(.saveCost(draft)) }
    }

    @Test func serviceDaysAndCorrectionsDoNotRepriceAVan() throws {
        var h = Options()
        h.chair()
        let draft = try h.draft("Rental", method: .rental, low: "190")
        for home in UtilityHome.allCases {
            for offset in [-3, 7] {
                try h.save(.utilityDay(UtilityStop(h.board, home: home), h.day.shifted(offset)))
                #expect(draft.differences(on: h.board).isEmpty)
            }
        }
        try h.save(.book(.parkingOrigin, "Permit", h.day, h.day))
        #expect(draft.differences(on: h.board).count == 1)
    }

    @Test func separateReasonsForStalenessAndSecretOrOversizedEntries() throws {
        var h = Options()
        h.chair()
        var draft = try h.draft("Own van", method: .selfMove, low: "0")
        let id = try h.save(.saveCost(draft))
        let encoded = String(decoding: try JSONEncoder().encode(h.events), as: UTF8.self)
        #expect(!encoded.contains("Private") && !encoded.contains("Seattle") && !encoded.contains(h.room.uuidString))
        #expect(throws: CostError.current) { try h.record(.delete(id)) }
        h.chair(undecided: true, approximate: true)
        #expect(draft.differences(on: h.board).count == 1)
        try h.save(.book(.elevatorOrigin, "Elevator", h.day.shifted(1), h.day.shifted(1)))
        #expect(draft.differences(on: h.board).count == 2)
        #expect(throws: CostError.changed) { try h.record(.saveCost(draft)) }
        draft.recheck(h.board)
        let pending = try CostSubtotal(draft.sheet, board: h.board)
        #expect(pending.open.contains { $0.contains("Elevator") } && pending.open.contains { $0.contains("undecided") })
        for value in [
            "", "Gate code 9310", "text@example.org", "Access ①②③④", "206 555 0188", String(repeating: "A", count: 61),
        ] {
            draft.title = value
            #expect(throws: CostError.name) { try h.record(.saveCost(draft)) }
        }
        draft.title = "Camión y ayuda"
        _ = try h.record(.saveCost(draft))
        let line = try #require(draft.lines.first)
        draft.lines = Array(repeating: line, count: 31)
        #expect(throws: CostError.limit) { try h.record(.saveCost(draft)) }
    }
}

extension Options {
    fileprivate func hourly(_ name: String, offer: UUID? = nil) throws -> CostDraft {
        let file = try SeattleFile(data: VectorFixtures.load("schemas/vectors/seattle-hourly.json"))
        var result = try draft(name, method: .rental, low: "")
        let source = try #require(file.planning?.costs.last?.sheet)
        result.lines = source.lines
        result.offerID = offer
        return result
    }

    fileprivate mutating func shift(_ part: CrewShiftPart = .pickup, offer: UUID? = nil) throws -> CrewSeries {
        let start = try CrewStamp.capture(.work, now: now, zone: .gmt)
        let end = try CrewStamp.capture(.end, now: now.addingTimeInterval(61 * 60), zone: .gmt)
        let id = try save(.crew(.start(start, part: part)))
        func series(_ b: MoveBoard) throws -> CrewSeries { try #require(b.crewLogs.first { $0.id == id }) }
        try save(.crew(.edit(series(board), .mark(end))))
        var input = CrewBillInput()
        input.chargedAmount = "321.98"
        input.drive = .exclude
        try save(.crew(.edit(series(board), .details(part, offer: offer, terms: input.terms()))))
        return try series(board)
    }
}

@Suite struct CrewRateTests {
    @Test func distinguishesJobsAndCopiesOnlyTheCheckedPrice() throws {
        var h = Options()
        try h.save(.saveCost(h.hourly("Local crew")))
        try h.save(.saveCost(h.hourly("Local crew")))
        let series = try h.shift()
        let log = try #require(series.current?.value.shift)
        let options = h.board.crewRates(for: log)
        #expect(options.count == 2)
        let rate = try #require(options.first)
        #expect(rate.optionNumber == 1 && rate.lineNumber == 4 && rate.rate.amountCents == 5537)
        #expect(rate.title != options.last?.title)
        #expect(rate.basis == .worker && rate.minimum == 65 && rate.recording == .nearest)
        #expect(rate.detail.contains("$55.37") && rate.detail.contains("Loading"))
        var draft = rate.draft(for: log)
        #expect(draft.workers.isEmpty && draft.outside.isEmpty)
        #expect(draft.drive == .exclude && draft.chargedAmount == "321.98")
        draft.outside = "0"
        let noCount = try log.applying(.details(.pickup, offer: nil, terms: draft.terms()))
        #expect(try CrewReview(noCount).price == nil)
        #expect(h.board.crewRates(for: noCount).isEmpty)
        draft.workers = "3"
        let terms = try draft.terms()
        #expect(throws: CrewError.checkRate) {
            try h.record(.crew(.reuse(series, rate: rate, terms: terms, checked: false)))
        }
        draft.rate = "55.38"
        #expect(throws: CrewError.changedRate) {
            try h.record(.crew(.reuse(series, rate: rate, terms: draft.terms(), checked: true)))
        }
        try h.save(.money(.expense, usd(250), reason: "Gloves", link: .specified(nil)))
        let costs = h.board.costOptions.map(\.versions)
        try h.save(.crew(.reuse(series, rate: rate, terms: terms, checked: true)))
        #expect(throws: CrewError.stale) {
            try h.record(.crew(.reuse(series, rate: rate, terms: terms, checked: true)))
        }
        let saved = try #require(h.board.crewLogs.first?.current?.value.shift)
        let review = try CrewReview(saved)
        #expect(review.price?.cents == 17995...17996)
        #expect(saved.marks == log.marks && saved.part == log.part && saved.offerId == log.offerId)
        #expect(h.board.costOptions.map(\.versions) == costs)
        #expect(h.board.charges.count == 1)
        var all = CrewDisclosure()
        all.billed = true
        all.comparison = true
        all.observed = true
        #expect(!review.request(all).contains("Local crew"))
        try h.save(.eraseCost(#require(h.board.costOptions.first)))
        #expect(h.board.crewLogs.first?.current?.value.shift == saved)
        let other = try h.shift(.delivery)
        let second = try #require(other.current?.value.shift)
        let combined = try #require(h.board.crewRates(for: second).first)
        #expect(combined.basis == .crew && combined.minimum == 60 && combined.rate == usd(18000))
        var manual = CrewBillInput()
        manual.minimum = "0"
        let partial = try second.applying(.details(.delivery, offer: nil, terms: manual.terms()))
        #expect(h.board.crewRates(for: partial).isEmpty)
        manual.minimum = ""
        manual.rate = "94"
        let prior = try second.applying(.details(.delivery, offer: nil, terms: manual.terms()))
        #expect(h.board.crewRates(for: prior).isEmpty)
    }

    @Test func exactVersionAndReopenOnChanges() throws {
        var h = Options()
        let linked = try h.save(h.offerAction(10000))
        let unrelated = try h.save(h.offerAction(10000))
        try h.save(.saveCost(h.hourly("First crew", offer: linked)))
        try h.save(.saveCost(h.hourly("Second crew", offer: unrelated)))
        let series = try h.shift(offer: linked)
        let log = try #require(series.current?.value.shift)
        let rates = h.board.crewRates(for: log)
        #expect(rates.count == 1)
        let rate = try #require(rates.first)
        #expect(rate.option == "First crew" && rate.offerID == linked)
        let charge = try rate.draft(for: log).terms()
        let action = CrewCommand.reuse(series, rate: rate, terms: charge, checked: true)
        try h.save(h.offerAction(10000, earlier: linked))
        #expect(h.board.crewRates(for: log).isEmpty)
        #expect(throws: CrewError.changedRate) { try h.record(.crew(action)) }
        #expect(h.board.crewLogs.first?.current?.value.shift == log)
    }

    @Test func rangeOlderAndCompetingVersionsCannotBecomeRates() throws {
        var h = Options()
        var draft = try h.hourly("Rate range")
        var varied = CostLineInput(draft.lines[3])
        varied.rate.high = "82.45"
        draft.lines[3] = try varied.calculate().line
        try h.save(.saveCost(draft))
        let series = try h.shift()
        let log = try #require(series.current?.value.shift)
        #expect(h.board.crewRates(for: log).isEmpty)
        let id = try h.save(.saveCost(h.hourly("Set rate")))
        let rate = try #require(h.board.crewRates(for: log).first)
        let action = CrewCommand.reuse(series, rate: rate, terms: try rate.draft(for: log).terms(), checked: true)
        let option = try #require(h.board.costOptions.first { $0.id == id })
        let earlier = try #require(option.current)
        var a = try option.edit(h.board, version: earlier)
        var b = a
        b.title = "Other shift"
        let competing = try h.record(.saveCost(b))
        a.title = "Another crew"
        try h.save(.saveCost(a))
        #expect(throws: CrewError.changedRate) { try h.record(.crew(action)) }
        #expect(h.board.crewRates(for: log).count == 1)
        h.events.append(competing)
        #expect(h.board.crewRates(for: log).isEmpty)
        h.events.removeLast()
        h.chair()
        #expect(h.board.crewRates(for: log).isEmpty)
    }
}
