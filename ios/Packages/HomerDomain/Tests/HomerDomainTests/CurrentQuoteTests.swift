import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct CurrentQuoteTests {
    let id = UUID(), h = UUID(), from = UUID(), to = UUID(), docID = UUID(), room = UUID()
    private func doc(
        _ listed: [QuoteInventoryItem] = [], raw: ValuationType = .releasedValue, recorded: String? = nil,
        registry: VendorRegistration? = nil, company: String = "Acme Movers LLC", kind: DocumentKind = .quote,
        rendered: Bool = true, proposedCount: Int? = nil
    ) -> DocumentProjection {
        let rows = listed.map { row in
            guard row.span?.quote == "source text", let q = row.quantity else { return row }
            return QuoteInventoryItem(
                description: row.description, quantity: q, span: span("\(q) × \(row.description)"))
        }
        let quote = makeQuote(
            quoteType: .nonbinding, totalCents: 175_000, inventory: rows, valuation: raw,
            estimatedVolumeCuFt: 70, vendorName: company)
        let legacy = QuoteAnalysis(
            inventoryComparison: nil,
            flags: [
                .init(
                    rule: .nonbindingQuote, severity: .critical, explanation: "Legacy 110% payment and $60 payout",
                    sourceFactPaths: ["quoteType"])
            ], checkNotes: [], costRange: nil)
        // These tests isolate the inventory and valuation checks. Keep
        // independent human-checked figures even on an older inventory.
        var facts = ["total": "$1,750.00", "estimatedVolumeCuFt": "70 cu ft"]
        facts["valuation"] = recorded
        return .init(
            id: docID, householdId: h, moveId: id, sha256: String(repeating: "a", count: 64), pageCount: 3,
            byteCount: 68,
            channel: .fileImport, receivedAt: Date(), kind: kind, classificationConfidence: 1, quoteExtraction: quote,
            confirmedFacts: facts,
            inventoryRowsChecked: rendered ? (proposedCount ?? rows.count) : nil,
            vendorRegistration: registry, analysis: legacy)
    }
    private func board(
        _ doc: DocumentProjection?, start: String = "WA", end: String? = "WA",
        items: [ItemProjection] = [], boxes: [BoxProjection] = []
    ) throws -> MoveBoard {
        let move = MoveProjection(
            id: id, householdId: h, originHomeId: from, destinationHomeId: to, dateWindow: nil,
            captureIntent: .haveInventory)
        let origin = HomeProjection(
            id: from, householdId: h,
            address: try MoveAddress.locality(city: start == "WA" ? "Seattle" : "Salem", state: start), kind: nil)
        let destination = try end.map {
            HomeProjection(
                id: to, householdId: h,
                address: try MoveAddress.locality(city: $0 == "WA" ? "Kent" : "Portland", state: $0), kind: nil)
        }
        return .init(
            move: move, homes: [origin, destination].compactMap { $0 }, items: items, boxes: boxes,
            documents: doc.map { [$0] } ?? [])
    }
    private func item(
        _ label: String = "Chair", _ count: Int = 6, _ category: ItemCategory = .furniture, estimate: Bool = false,
        disposition: ItemDisposition = .move
    ) -> ItemProjection {
        .init(
            id: UUID(), householdId: h, homeId: from, roomId: room, label: label, category: category,
            quantity: count, quantityIsEstimate: estimate,
            volumeRange: .init(lowCuFt: 45, highCuFt: 60, confidence: 0.5, method: "manual"),
            weightRange: .init(lowLb: 100, highLb: 110, confidence: 0.5, method: "manual"),
            dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: disposition)
    }
    private func box(_ n: Int, _ contents: [ItemProjection] = []) -> BoxProjection {
        .init(
            id: UUID(), householdId: h, homeId: from, roomId: room, number: n, contentsSummary: nil, fragile: false,
            captureIds: [], itemIds: contents.map(\.id))
    }

    @Test func legacyResultsAndUnconfirmedValuationsStayOffTheLiveSurface() throws {
        for v in [ValuationType.releasedValue, .fullValue, .other, .unknown] {
            for value in [nil, "unknown", "outdated"] as [String?] {
                let saved = doc(raw: v, recorded: value)
                let b = try board(saved, end: "OR")
                let current = try #require(b.currentQuote(docID, now: Date()))
                #expect(current.effective.extraction.valuation.value == .unknown)
                #expect(!current.effective.verifiedFactPaths.contains("valuation"))
                #expect(MoveTerms.from(saved)?.valuation == .unknown)
                #expect(current.document.quoteExtraction?.valuation.value == v)
                #expect(current.document.analysis?.flags.first?.explanation.contains("Legacy") == true)
                #expect(current.notes.contains { $0.rule == .releasedValueProtection })
                #expect(current.flags.map(\.rule) == [.nonbindingQuote])
                #expect(b.currentQuoteFlags(now: Date()).allSatisfy { !$0.flag.explanation.contains("110%") })
            }
        }
        #expect(try board(nil).currentQuote(docID, now: Date()) == nil)
        #expect(try board(doc(kind: .receipt)).currentQuote(docID, now: Date()) == nil)
        #expect(try board(doc()).currentQuote(UUID(), now: Date()) == nil)
    }

    @Test(arguments: VendorRegistrationSource.allKnown)
    func everyFederalSourceCanWarnAboutAMover(source: VendorRegistrationSource) throws {
        let adverse = registration(source: source, operatingStatus: .notAuthorized)
        let input = try #require(
            QuoteShipment(try board(doc(registry: adverse), end: "OR"))
                .comparisonInput(for: docID, review: nil, now: adverse.checkedAt))
        #expect(input.analysis?.flags.contains { $0.rule == .vendorNotAuthorizedOrOutOfService } == true)
    }

    @Test func comparisonKeepsEachCurrentWarningAndQuestionAlongsideTheStrongestOne() throws {
        let adverse = registration(operatingStatus: .notAuthorized)
        let saved = doc(registry: adverse)
        let shipment = QuoteShipment(try board(saved, end: "OR"))
        let input = try #require(shipment.comparisonInput(for: docID, review: nil, now: adverse.checkedAt))
        let current = try #require(input.analysis)
        let authority = try #require(current.flags.first { $0.rule == .vendorNotAuthorizedOrOutOfService })
        let price = try #require(current.flags.first { $0.rule == .nonbindingQuote })
        let question = try #require(current.checkNotes.first { $0.rule == .releasedValueProtection })
        #expect(authority.severity == .critical)
        #expect(price.severity == .medium)

        let cell = QuoteComparisonBuilder.build(quotes: [input]).columns[0].cell(for: .risk)
        #expect(cell.value == "High")
        #expect(cell.state == .checkThis)
        guard case .derived(let text) = cell.detail else {
            Issue.record("The comparison must explain the risk level")
            return
        }
        for reason in [authority.explanation, price.explanation, question.note] {
            #expect(text.components(separatedBy: reason).count == 2)
        }
        let first = try #require(text.range(of: authority.explanation))
        let second = try #require(text.range(of: price.explanation))
        #expect(first.lowerBound < second.lowerBound)
        #expect(!text.contains("Legacy") && !text.contains("110%"))
    }

    @Test func onlyAnExplicitChoicePromptsTheRouteSpecificQuestion() throws {
        let cases: [(String, String?, String)] = [
            ("WA", "WA", "UTC"), ("WA", "OR", "$0.60"), ("OR", "OR", "state regulator"), ("WA", nil, "which rules"),
        ]
        for (start, end, hint) in cases {
            let saved = doc(raw: .fullValue, recorded: "released_value")
            let b = try board(saved, start: start, end: end, items: [item()])
            let current = try #require(b.currentQuote(docID, now: Date()))
            #expect(MoveTerms.from(saved)?.valuation == .releasedValue)
            let message = try #require(current.flags.first { $0.rule == .releasedValueProtection }).explanation
            #expect(message.contains(hint))
            #expect(message.contains("$0.60") == (start != end && end != nil))
            #expect(!message.contains("$60") && !message.contains("100 lb"))
            #expect(!current.notes.contains { $0.rule == .releasedValueProtection })
            #expect(current.effective.verifiedFactPaths.contains("valuation"))
            let updated = try board(doc(recorded: "full_value"), start: start, end: end)
            #expect(!updated.currentQuoteFlags(now: Date()).contains { $0.flag.rule == .releasedValueProtection })
        }
    }

    @Test func againstTheSameDocumentAnAdverseResultRequiresASpecificIdentityPlaceAndDate() throws {
        let bad = registration(operatingStatus: .notAuthorized)
        let saved = doc(registry: bad)
        let b = try board(saved, end: "OR")
        let now = bad.checkedAt
        let days = 86_400.0
        let dates: [(TimeInterval, Bool)] = [(-1, false), (0, true), (days * 30, true), (days * 30 + 1, false)]
        for (age, expected) in dates {
            let current = try #require(b.currentQuote(docID, now: now.addingTimeInterval(age)))
            #expect(current.flags.contains { $0.rule == .vendorNotAuthorizedOrOutOfService } == expected)
            #expect(current.notes.contains { $0.rule == .vendorNotAuthorizedOrOutOfService } != expected)
        }
        let different = try board(doc(registry: bad, company: "Another mover"), end: "OR")
        let corrected = try board(doc(registry: registration()), end: "OR")
        for board in [different, corrected, try self.board(saved), try self.board(saved, end: nil)] {
            let active = board.currentQuoteFlags(now: Date())
            #expect(!active.contains { $0.flag.rule == .vendorNotAuthorizedOrOutOfService })
        }
        #expect(different.currentQuote(docID, now: now)?.notes.contains { $0.note.contains("name") } == true)
        #expect(corrected.currentQuote(docID, now: Date())?.notes.contains { $0.note.contains("name") } == false)
    }

    @Test func packedLooseAndExcludedPiecesAreReevaluatedPerShipment() throws {
        let saved = doc([quoteItem("Chair", quantity: 4)])
        let chairs = item()
        let donated = item("Table", 1, disposition: .donate)
        let carton = box(1, [chairs])
        let before = try board(saved, items: [chairs, donated])
        let loose = try #require(before.currentQuote(docID, now: Date()))
        #expect(loose.inventoryIDs == [chairs.id])
        #expect(loose.analysis.inventoryComparison?.differences == ["Chair · 4 of 6 on the quote"])
        #expect(loose.analysis.costRange?.method.contains("volume_ratio") == true)
        let packed = try board(saved, items: [chairs, donated], boxes: [carton])
        let updated = try #require(packed.currentQuote(docID, now: Date()))
        #expect(updated.inventoryIDs == [chairs.id, carton.id])
        let compared = try #require(updated.analysis.inventoryComparison)
        #expect(compared.missing.isEmpty && compared.matched.isEmpty)
        #expect(compared.extra.map(\.quantity) == [4])
        #expect(compared.estimatedBoxCount == 1 && compared.quotedBoxCount == 0)
        #expect(compared.differences.count == 2 && compared.heading.contains("2 differences"))
        #expect(updated.analysis.costRange?.method == "nonbinding_plus_30pct")
    }

    @Test func justOneCartonDiscrepancyShowsUpEvenWithoutAnyLooseFurniture() throws {
        for count in [1, 2, 3] {
            let b = try board(doc([quoteItem("Boxes", quantity: count)]), boxes: [box(1), box(2)])
            let current = try #require(b.currentQuote(docID, now: Date()))
            let c = try #require(current.analysis.inventoryComparison)
            #expect(c.estimatedBoxCount == 2)
            #expect(c.differences.isEmpty == (count == 2))
            #expect(c.heading.contains("1 difference") == (count != 2))
            #expect(current.analysis.costRange?.method == "nonbinding_plus_30pct")
        }
    }

    @Test func ambiguityOrWireOverflowInterruptsComparison() throws {
        let piece = item()
        let saved = doc([quoteItem("Chair", quantity: 1)])
        let ambiguous = [
            try board(saved, items: [piece], boxes: [box(1, [piece]), box(2, [piece])]),
            try board(saved, items: [piece, item("Boxes", 5, .boxes)], boxes: [box(1)]),
        ]
        for b in ambiguous {
            let current = try #require(b.currentQuote(docID, now: Date()))
            #expect(current.analysis.inventoryComparison == nil)
            #expect(current.analysis.costRange?.method == "nonbinding_plus_30pct")
            #expect(current.notes.contains { $0.rule == .inventoryGaps && $0.note.contains("box") })
        }
        for b in [
            try board(saved, items: [item("Chair", 501)]),
            try board(doc([quoteItem("Chair", quantity: 501)]), items: [piece]),
            try board(saved, items: (1...501).map { item("Object\($0)", 1) }),
        ] {
            let current = try #require(b.currentQuote(docID, now: Date()))
            #expect(current.analysis.inventoryComparison == nil)
            #expect(current.notes.contains { $0.note.contains("large") })
            try current.analysis.validate()
        }
    }

    @Test func estimateAndUnspecifiedQuantityAreDisclosedAndPortablePrefixDoesNotObscureName() throws {
        let b = try board(doc([quoteItem("Abanico")]), items: [item("Item 04 · Abanico", 1, estimate: true)])
        let current = try #require(b.currentQuote(docID, now: Date()))
        // A naked name cannot supply a count of one.
        #expect(current.analysis.inventoryComparison == nil)
        let specified = try board(doc([quoteItem("Abanico", quantity: 1)]), items: [item("Item 04 · Abanico", 1)])
        #expect(specified.currentQuote(docID, now: Date())?.analysis.inventoryComparison?.matched.count == 1)
        #expect(current.notes.contains { $0.note.contains("still estimates") })
        #expect(current.notes.contains { $0.note.contains("no stated count") })
        #expect(QuoteInventoryMatcher.concept(for: "Item 04 manual") != "manual")
    }
}

extension CurrentQuoteTests {
    private func countCell(_ q: CurrentQuote) -> QuoteComparisonCell {
        let column = QuoteComparisonBuilder.build(quotes: [
            .init(
                documentId: docID, extraction: q.document.quoteExtraction, confirmedFacts: [:],
                reviewCandidates: [], vendorRegistration: nil, analysis: q.analysis)
        ]).columns[0]
        return column.cell(for: .inventoryMatch)
    }

    @Test func thePrintedRecordCannotTurnALoveseatIntoASectional() throws {
        let reading = doc([
            quoteItem("Loveseat", quantity: 1), quoteItem("Dining chairs", quantity: 4),
            quoteItem("Boxes", quantity: 18),
        ])
        let inventory = [item("Sectional", 1), item("Dining chair", 6), item("Book boxes", 34, .boxes)]
        let b = try board(reading, items: inventory)
        let now = Date()
        let q = try #require(b.currentQuote(docID, now: now))
        let c = try #require(q.analysis.inventoryComparison)
        #expect(c.matched.isEmpty)
        #expect(c.missing.map(\.label) == ["Dining chair", "Sectional"])
        #expect(c.missing.map(\.quotedQuantity) == [4, 0])
        #expect(c.extra.map(\.description) == ["Loveseat"])
        #expect(c.quotedBoxCount == 18 && c.estimatedBoxCount == 34)
        #expect(c.differences.count == 4)
        #expect(c.differences.contains("Sectional · check inclusion for 1 on your list"))
        #expect(countCell(q).value == "54% match")
        #expect(countCell(q).state == .checkThis)
        #expect(q.flags.contains { $0.rule == .inventoryGaps })
        let chair = try #require(q.evidence.rows.first { $0.label == "Dining chairs" })
        #expect(chair.title == "4 × Dining chairs" && chair.span.page == 1 && chair.current(reading))
        #expect(!chair.current(doc([quoteItem("Dining chairs", quantity: 5)])))
        #expect(!chair.current(doc(reading.quoteExtraction?.inventory ?? [], rendered: false)))
        let letter = MessageDraftBuilder.draft(
            extraction: q.effective, flags: q.flags, checkNotes: q.notes,
            move: b.plannedMove, originAddress: try #require(b.origin).address,
            destinationAddress: try #require(b.destination).address,
            household: .init(id: h, name: nil), documentReceivedAt: reading.receivedAt)
        let preview = letter.body(selectedQuestionIds: Set(letter.questions.map(\.id)))
        #expect(preview.contains("re-survey"))
        for label in ["Sectional", "Dining chair", "Book boxes", "Loveseat"] { #expect(!preview.contains(label)) }
        #expect(letter.recipientEmail == nil)
    }

    @Test func namesRemainSpecificAndDuplicateRoomsNeedHumanAllocation() throws {
        for (planned, printed) in [
            ("Sectional", "Loveseat"), ("TV", "TV stand"), ("Headboard", "Queen mattress"),
            ("Twin mattress", "King mattress"), ("Treadmill", "Exercise bike"), ("Red sofa", "Blue sofa"),
            ("Queen bed", "Bed frame"), ("Table", "Coffee table"), ("Piano", "Piano bench"), ("Lamp", "Desk lamp"),
            ("Chest", "Chest freezer"), ("Box spring", "Boxes"), ("Glass table", "Wood table"),
        ] {
            let saved = doc([quoteItem(printed, quantity: 1)])
            let q = try #require(try board(saved, items: [item(planned, 1)]).currentQuote(docID, now: Date()))
            #expect(q.analysis.inventoryComparison?.matched.isEmpty == true)
            #expect(q.analysis.inventoryComparison?.missing.first?.label == planned)
            #expect(!countCell(q).value.contains("100%"))
        }
        for home in [
            [item("Chair", 500), item("Chair", 1)], [item("Chairs", 2), item("Chair", 1)],
            [item("Box", 1)], [item("Item 04 · Box", 1)],
        ] {
            let q = try #require(
                try board(doc([quoteItem("Chair", quantity: 1)]), items: home).currentQuote(docID, now: Date()))
            #expect(q.analysis.inventoryComparison == nil && countCell(q).value == "Check counts")
        }
    }

    @Test func earlierPartialOrUnusableReadingsCannotRateOrSuppressIndependentChecks() throws {
        let chair = quoteItem("Chair", quantity: 1)
        let cases: [DocumentProjection] = [
            doc([chair], rendered: false), doc([chair], proposedCount: 2), doc(), doc([], proposedCount: 4),
            doc([quoteItem("Chair")]), doc([chair, chair]), doc([chair], proposedCount: 0),
            doc([quoteItem("Chair", quantity: Int.max)]), doc([quoteItem("Chair", quantity: -1)]),
            doc([quoteItem("Chair", quantity: 500), chair]),
            doc([.init(description: "Chair", quantity: 3, span: span("4 × Chair"))]),
            doc([.init(description: "Chair", quantity: 1, span: span("1 × Chair", page: 4))]),
            doc([.init(description: "Chair", quantity: 1, span: nil)]),
        ]
        for saved in cases {
            let b = try board(saved, items: [item("Chair", 1)])
            let q = try #require(b.currentQuote(docID, now: Date()))
            #expect(q.analysis.inventoryComparison == nil)
            #expect(countCell(q).value == "Check counts" && countCell(q).state == .checkThis)
            #expect(q.notes.contains { $0.rule == .inventoryGaps })
            #expect(q.analysis.costRange != nil)
            #expect(q.effective.extraction.total?.value.amountCents == 175000)
            #expect(q.flags.contains { $0.rule == .nonbindingQuote })
            try q.analysis.validate()
        }
        let partial = InventoryEvidence(doc([chair], proposedCount: 2))
        #expect(partial.rows.count == 1 && partial.question?.contains("1 of 2") == true)
    }

    @Test func aHouseholdEstimateKeepsThePercentageOpen() throws {
        let saved = doc([quoteItem("Chair", quantity: 6)])
        let b = try board(saved, items: [item("Chair", 6, estimate: true)])
        let q = try #require(b.currentQuote(docID, now: Date()))
        #expect(q.analysis.inventoryComparison?.matched.first?.quotedQuantity == 6)
        #expect(countCell(q).value == "Check counts")
    }
}
