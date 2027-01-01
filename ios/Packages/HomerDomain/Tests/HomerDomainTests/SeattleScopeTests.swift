import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

@Suite struct SeattleScopeTests {
    private struct Case {
        let device = UUID()
        let generator = HLCGenerator()
        let trip = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil, captureIntent: nil)
        var items: [ItemProjection] = []
        var boxes: [BoxProjection] = []
        var log: [EventEnvelope] = []
        let room = UUID()
        var board: MoveBoard {
            let properties = [(trip.originHomeId,"Seattle"),(trip.destinationHomeId,"Bellevue")].map {
                HomeProjection(id: $0.0, householdId: trip.householdId, address: .init(line1: "33 Secret Street",
                    line2: "Unit 17", city: $0.1, region: "WA", postalCode: "98100", country: "US", latitude: nil, longitude: nil), kind: nil)
            }
            return MoveBoard(move: trip, homes: properties, items: items, boxes: boxes, events: log.reversed())
        }
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: generator) }
        mutating func add(_ action: MoveAction) throws {
            let result = try board.batch(action, context: context(), custody: context())
            log += result
        }
        @discardableResult mutating func item(_ label: String, _ qty: Int = 1, _ type: ItemCategory = .furniture,
                                              state: ItemDisposition = .move, id: UUID = UUID()) -> UUID {
            let shape = InventoryLine(label, quantity: qty)
            items.append(.init(id: id, householdId: trip.householdId, homeId: trip.originHomeId,
                roomId: room, label: label, category: type, quantity: qty, quantityIsEstimate: false,
                volumeRange: shape.volume, weightRange: shape.weight, dimensionRange: nil, fragile: false,
                disassemblyNotes: nil, disposition: state))
            return id
        }
        mutating func offer(_ cents: Int? = 485000, baseline: UUID? = nil) throws -> Offer {
            let terms = MoveTerms(vendor: "Fictional Rain", role: .carrier, carrier: nil, identifier: nil,
                quoteType: .binding, total: cents.map { Money(amountCents: $0, currency: "USD") },
                deposit: .init(amountCents: 10000, currency: "USD"), pickup: nil, delivery: nil, valuation: .fullValue,
                cancellationOn: nil, terms: nil, written: true, surveyed: true, cashOnly: false, blankFields: false)
            try add(.offer(terms, kind: baseline == nil ? .estimate : .proposed, baseline: baseline, document: nil))
            return try #require(board.offers.last)
        }
    }

    @Test func oneSetOfRealBuildingNeedsFollowsAllOffers() throws {
        var c = Case()
        c.item("Personal safe")
        var needs = RequirementsDraft(c.board)
        needs.delivery.stairs = "2"
        needs.pickup.truck = .limited
        needs.pickup.carry = "185"
        needs.delivery.elevator = false
        needs.selected = [.assembly, .protection, .stairs]
        try c.add(.requirements(needs))
        #expect(c.board.serviceTopics == [.stairs,.longCarry,.shuttle,.assembly,.protection])
        let letter = c.board.estimateRequest
        #expect(letter.contains("185 ft") && letter.contains("2 flights") && letter.contains("Seattle, WA"))
        #expect(!letter.contains("Personal safe") && !letter.contains("33 Secret") && !letter.contains("Unit 17"))
        let original = try c.offer()
        let cheaper = try c.offer(399000)
        var answers = OfferScopeDraft(c.board, offer: original)
        for index in answers.answers.indices { answers.answers[index].treatment = .included }
        try c.add(.scope(answers))
        #expect(ScopeReview(c.board, offer: original).openServices.isEmpty)
        #expect(ScopeReview(c.board, offer: cheaper).openServices.count == 5)
        #expect(OfferReview(board: c.board, offer: cheaper, now: Date()).questions.contains("carry distance"))
        let from = try #require(c.board.origin?.address)
        let to = try #require(c.board.destination?.address)
        let change = try c.board.changeRoute(from: MoveAddress.locality(city: "Renton", state: "WA"), to: to,
                                              wasOrigin: from, wasDestination: to, context: c.context())
        #expect(change.count == 2)
        guard case .moveRequirementsSet(let after) = change[1].event else { Issue.record("Expected a reset of pickup access"); return }
        #expect(after.origin == .empty && after.destination.stairs == 2)
        #expect(after.topics == [.stairs,.assembly,.protection])
    }

    @Test func writtenCountsZeroAndUnreviewedQuantitiesStayDifferent() throws {
        var c = Case()
        c.item("Cartons", 34, .boxes)
        let piano = c.item("Private piano")
        let chairs = c.item("Dining chair", 4)
        let sofa = c.item("Sectional")
        c.item("Set aside", 2, .other, state: .donate)
        let offer = try c.offer()
        var draft = OfferScopeDraft(c.board, offer: offer)
        let proposal = try ScopeSuggestions("18 boxes\n2 x Dining chair\n0 × Private piano\nsofa\none lamp", draft: draft)
        #expect(proposal.counts == [chairs: 2, piano: 0] && proposal.boxes == 18)
        #expect(proposal.unmatched == ["sofa","one lamp"])
        #expect(c.board.scopes.isEmpty)
        draft.apply(proposal)
        try c.add(.scope(draft))
        let review = ScopeReview(c.board, offer: offer)
        #expect(review.quotedBoxes == 18 && review.plannedBoxes == 34)
        #expect(review.looseCount == 3 && review.unchecked == 1 && review.differences.count == 2)
        #expect(review.differences.contains { $0.piece.id == piano && $0.quoted == 0 })
        let question = OfferReview(board: c.board, offer: offer, now: Date()).questions
        #expect(question.contains("18 boxes") && question.contains("34"))
        #expect(!question.contains("Private piano") && !question.contains("Set aside"))
        #expect(!review.discrepancyRequest(includeLabels: false).contains("Private piano"))
        #expect(review.discrepancyRequest(includeLabels: true).contains("Private piano"))
        var corrected = OfferScopeDraft(c.board, offer: offer)
        corrected.markUncheckedLinesListed()
        #expect(corrected.counts[sofa] == "1" && corrected.counts[piano] == "0" && corrected.counts[chairs] == "2")
        try c.add(.scope(corrected))
        c.items.removeAll { $0.id == piano }
        let updated = ScopeReview(c.board, offer: offer)
        #expect(updated.differences.count == 1 && updated.excludedLines == 1)
        #expect(!updated.discrepancyRequest(includeLabels: true).contains("Private piano"))
        c.item("Later addition")
        #expect(ScopeReview(c.board, offer: offer).unchecked == 1)
    }

    @Test func multipleBoxesAndPackedLinesAreNeverAddedTogether() throws {
        var c = Case()
        let lamp = c.item("Lamp")
        c.item("Expected boxes", 30, .boxes)
        c.boxes = [.init(id: UUID(), householdId: c.trip.householdId, homeId: c.trip.originHomeId, roomId: c.room,
                         number: 1, contentsSummary: "Private", fragile: false, captureIds: [], itemIds: [lamp], custodyByPoint: [:])]
        let offer = try c.offer()
        var draft = OfferScopeDraft(c.board, offer: offer)
        #expect(draft.inventory.loose.isEmpty && draft.inventory.insideBoxes == 1 && draft.inventory.ambiguous)
        draft.quotedBoxes = "0"
        try c.add(.scope(draft))
        let review = ScopeReview(c.board, offer: offer)
        #expect(review.plannedBoxes == nil && review.quotedBoxes == 0 && review.boxQuestion?.contains("overlap") == true)
        draft = OfferScopeDraft(c.board, offer: offer)
        draft.basis = .inventory
        try c.add(.scope(draft))
        #expect(ScopeReview(c.board, offer: offer).plannedBoxes == 30)
        draft = OfferScopeDraft(c.board, offer: offer)
        draft.basis = .numbered
        try c.add(.scope(draft))
        #expect(ScopeReview(c.board, offer: offer).plannedBoxes == 1)
        c.boxes = []
        #expect(ScopeReview(c.board, offer: offer).plannedBoxes == nil)
        #expect(ScopeReview(c.board, offer: offer).unchecked == 1)
    }

    @Test func enteredExtrasDoNotCountTheDepositAgainAndNeverEraseAnUnknown() throws {
        var c = Case()
        var needs = RequirementsDraft(c.board)
        needs.selected = [.stairs, .assembly, .shuttle, .storage]
        try c.add(.requirements(needs))
        let a = try c.offer()
        let b = try c.offer(nil)
        var draft = OfferScopeDraft(c.board, offer: a)
        draft.answers[0].treatment = .extra
        draft.answers[0].low = "10.05"
        #expect(throws: ScopeInputError.range) { try draft.reviewed(c.board) }
        draft.answers[0].high = "3.25"
        #expect(throws: ScopeInputError.range) { try draft.reviewed(c.board) }
        draft.answers[0].high = "25.50"
        draft.answers[1].treatment = .excluded
        draft.answers[2].treatment = .included
        draft.answers[3].treatment = .extra
        try c.add(.scope(draft))
        let result = ScopeReview(c.board, offer: a)
        #expect(result.lowerCents == 486005 && result.upperCents == 487550)
        #expect(result.openServices.map(\.id) == [.shuttle,.storage])
        var worksheet = TransportBudget()
        worksheet.offerID = a.id
        worksheet.moverExtras = .init(low: "25.10")
        for key in TransportBudget.Expense.allCases { worksheet.costs[key] = .init(low: "0") }
        let budget = try worksheet.compare(on: c.board)
        #expect(budget.open.count == 1 && budget.difference == nil)
        #expect(budget.mover == 488515...490060)
        #expect(ScopeReview(c.board, offer: b).lowerCents == nil)
        #expect(throws: MoveInputError.reference) { try draft.reviewed(c.board) }
    }

    @Test func privateRevisionRowsAndEditableGroupsHaveStableIDs() throws {
        var c = Case()
        let chairs = c.item("Dining chair", 6)
        let sectional = c.item("Private sectional")
        let lamp = c.item("Lámpara")
        let older = try c.offer()
        var first = OfferScopeDraft(c.board, offer: older)
        first.counts = [chairs:"4", sectional:"0"]
        try c.add(.scope(first))
        let next = try c.offer(519000, baseline: older.id)
        var edited = OfferScopeDraft(c.board, offer: next)
        edited.counts = [chairs:"6", lamp:"1.0"]
        let progress = OfferCountProgress(edited)
        #expect(progress.checked == 1 && progress.different.isEmpty)
        #expect(progress.invalid.map(\.id) == [lamp] && progress.open.map(\.id) == [sectional])
        #expect(progress.rows(.all, matching: "lamp").map(\.id) == [lamp])
        edited.counts[lamp] = "2"
        #expect(OfferCountProgress(edited).rows(.different).map(\.id) == [lamp])
        try c.add(.scope(edited))
        let review = ScopeReview(c.board, offer: next)
        let records = Dictionary(uniqueKeysWithValues: review.itemChanges.map { ($0.id,$0.detail) })
        #expect(records == [chairs:"4 → 6", sectional:"0 → Unchecked", lamp:"Unchecked → 2"])
        #expect(!review.discrepancyRequest(includeLabels: false).contains("Private sectional"))
        let shared = OfferReview(board:c.board, offer:next, now:Date()).questions
        #expect(!shared.contains("Private") && !shared.contains("Dining") && !shared.contains("Lámpara"))
        #expect(c.board.scopes[older.id]?.value.counts.first(where: { $0.itemId == sectional })?.quantity == 0)
    }

    @Test func samePriceRevisedServicesAndShortfallAppearInDiffAndDraft() throws {
        var c = Case()
        let id = c.item("Sofa", 2)
        var services = RequirementsDraft(c.board)
        services.selected = [.packing]
        try c.add(.requirements(services))
        let a = try c.offer()
        var old = OfferScopeDraft(c.board, offer: a)
        old.answers[0].treatment = .included
        old.markUncheckedLinesListed()
        old.quotedBoxes = "34"
        try c.add(.scope(old))
        let b = try c.offer(baseline: a.id)
        var new = OfferScopeDraft(c.board, offer: b)
        #expect(new.counts.isEmpty && new.answers[0].treatment == .unclear)
        new.basis = .manual
        new.planned = "34"
        new.quotedBoxes = "18"
        new.answers[0].treatment = .excluded
        new.counts[id] = "1"
        try c.add(.scope(new))
        let result = OfferReview(board: c.board, offer: b, now: Date())
        #expect(result.changes.count == 3)
        #expect(result.changes.contains { $0.field == "Packing and materials" && $0.after == "Excluded" })
        #expect(result.questions.contains("Box count"))
        try c.add(.delete(b.id))
        #expect(c.board.scopes.count == 1 && c.board.scopes[a.id] != nil)
    }

    @Test func avoidDuplicateAndApproximatePastedMatchesOrStaleForms() throws {
        var c = Case()
        let desk = c.item("Desk")
        c.item("Chair")
        c.item("Chair")
        c.item("Dining table")
        let a = try c.offer()
        var draft = OfferScopeDraft(c.board, offer: a)
        let proposal = try ScopeSuggestions("1 x Chair\n1 x Desk\n2 x Desk\n1 x Table\nTwo\n1 box\n2 cartons", draft: draft)
        #expect(proposal.unmatched.count == 7 && proposal.counts.isEmpty && proposal.boxes == nil)
        #expect(throws: MoveInputError.access) { try ScopeSuggestions("2 x Gate code 1010", draft: draft) }
        draft.counts[desk] = "-1"
        #expect(throws: ScopeInputError.whole(10_000)) { try draft.reviewed(c.board) }
        draft.counts[desk] = "0"
        c.item("Added")
        #expect(throws: MoveInputError.reference) { try draft.reviewed(c.board) }
        var needs = RequirementsDraft(c.board)
        needs.pickup.stairs = "2.5"
        #expect(throws: ScopeInputError.whole(200)) { try c.board.record(.requirements(needs), context: c.context()) }
    }

    @Test func estimatesNeverGiveALegalCeilingOrExtrapolatePartialInventory() throws {
        for method in ["binding_plus_10pct","not_to_exceed_minus_10pct","nonbinding_plus_30pct"] {
            let text = QuoteCostEstimator.methodExplanation(for: method)
            #expect(!text.contains("can't") && text.contains("%"))
        }
        let quote = makeQuote(quoteType: .nonbinding, totalCents: 310000, estimatedVolumeCuFt: 600)
        let item = InventoryItemSummary(label: "Sofa", category: .furniture, quantity: 1,
            volumeRange: .init(lowCuFt: 40, highCuFt: 70, confidence: 0.3, method: "example"), weightRange: nil)
        let check = QuoteAnalysisWiring.computeAnalysis(effectiveExtraction: .init(extraction: quote, verifiedFactPaths: ["total", "estimatedVolumeCuFt"]),
            vendorRegistration: nil, householdItems: [item,householdItem("Unknown size")])
        #expect(check.costRange?.method == "nonbinding_plus_30pct")
    }
}

extension SeattleScopeTests {
    @Test func oneReviewCanApplyCountChangesAndAnOmissionWithoutSavingOrEditingTheHousehold() throws {
        var c = Case()
        let chairs = c.item("Dining chair", 6)
        let sectional = c.item("Sectional")
        c.item("Cartons", 34, .boxes)
        c.item("Set aside", 1, .furniture, state: .donate)
        let quote = try c.offer()
        let original = OfferScopeDraft(c.board, offer: quote)
        let text = "4 × Dining chairs\n1 × Loveseat\n18 boxes\n1 × Set aside"
        var checked = try OfferListReview(text, draft: original)
        #expect(checked.summary.open.map(\.itemID) == [sectional])
        #expect(checked.summary.gaps.count == 2)
        #expect(checked.summary.unused.map(\.row.line) == [2,4])
        try checked.omit(sectional.uuidString)
        checked.approved = true
        var edited = original
        edited.counts[chairs] = "6"
        #expect(throws: OfferRowError(.stale)) { try checked.applying(to: edited, source: text, board: c.board) }
        #expect(throws: OfferRowError(.stale)) { try checked.applying(to: original, source: text+" ", board: c.board) }
        let next = try checked.applying(to: original, source: text, board: c.board)
        #expect(next.counts == [chairs:"4", sectional:"0"] && next.quotedBoxes == "18")
        #expect(original.counts.isEmpty && original.quotedBoxes.isEmpty && c.board.scopes.isEmpty)
        try c.add(.scope(next))
        let stored = ScopeReview(c.board, offer: quote)
        #expect(stored.quotedBoxes == 18 && stored.plannedBoxes == 34 && stored.unchecked == 0)
        #expect(stored.differences.count == 2 && stored.arithmetic.contains("4,850"))
        #expect(c.board.items.first { $0.id == chairs }?.quantity == 6)
        #expect(!stored.discrepancyRequest(includeLabels: false).contains("Sectional"))
        #expect(stored.discrepancyRequest(includeLabels: false).contains("2 different item counts, including 1 omission"))
        #expect(stored.discrepancyRequest(includeLabels: false).contains("18 boxes. I expect 34"))
        #expect(stored.discrepancyRequest(includeLabels: true).contains("Sectional"))
        #expect(!stored.discrepancyRequest(includeLabels: true).contains("Loveseat"))
        #expect(throws: MoveInputError.reference) { try c.add(.scope(next)) }
        let prior = OfferScopeDraft(c.board, offer: quote)
        let newProposal = try OfferListReview(text, draft: prior)
        #expect(newProposal.links.isEmpty)
        let revised = try c.offer(520000, baseline: quote.id)
        #expect(throws: MoveInputError.reference) { try c.add(.scope(prior)) }
        let fresh = OfferScopeDraft(c.board, offer: revised)
        #expect(fresh.counts.isEmpty && fresh.quotedBoxes.isEmpty)
        #expect(throws: OfferRowError(.stale)) { try checked.applying(to: fresh, source: text, board: c.board) }
    }
}
