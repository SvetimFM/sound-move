import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct QuoteFigureStorageTests {
    struct Example {
        let move: SeattleTestMove
        let id: UUID
        var store: HouseholdStore { move.store }
        init(_ db: HouseholdStore) throws {
            let move = try SeattleTestMove(db)
            self.move = move
            let doc = try DocumentCommands.recordDocumentReceived(
                householdId: move.householdID, moveId: move.moveID,
                sha256: String(repeating: "9", count: 64), pageCount: 1, byteCount: 1_600, channel: .fileImport,
                receivedAt: Date(), context: move.command())
            let id = doc.streamId
            self.id = id
            let classified = try #require(
                try DocumentCommands.commitClassification(
                    householdId: move.householdID, documentId: id,
                    decision: CommitPolicy.decideClassification(documentId: id, kind: .quote, confidence: 1),
                    proposalId: UUID(),
                    task: "classify_document", taskVersion: "4", model: "example", runId: UUID(),
                    context: move.command()))
            try db.append([doc, classified])
        }

        func write(
            ocr: Bool = true, local: Bool = true, badTotal: Bool = false, repeated: Bool = false,
            complete: Bool = false,
            company: String = "Practice Transport"
        ) throws -> EventEnvelope {
            let name = company
            let base = "Moving service: $5,000.00"
            let credit = "Credit: packing: − $300.00"
            let fuel = "Fuel: $150.00"
            let price = "Total: $4,850.00"
            let deposit = "Deposit: $0.00"
            let weight = "Estimated weight: 4,850 lb"
            let volume = "Estimated volume: 350 cu ft"
            let page = [name, weight, volume, base, credit, fuel, price, deposit].joined(separator: "\n")
            func span(_ text: String) -> Span { .init(page: 1, quote: text) }
            func usd(_ n: Int) -> Money { .init(amountCents: n, currency: "USD") }
            let charge = QuoteLineItem(description: "Fuel", amount: usd(15000), span: span(fuel))
            var lines: [QuoteLineItem] = [
                .init(description: "Moving service", amount: usd(500000), span: span(base)),
                .init(description: "Credit: packing", amount: usd(complete ? -30000 : 30000), span: span(credit)),
                charge,
            ]
            if repeated { lines.append(charge) }
            let proposed = QuoteExtraction(
                vendor: .init(
                    name: .init(value: name, span: span(name)), usdot: nil, mcNumber: nil,
                    role: .init(value: .unknown, span: nil)),
                quoteType: .init(value: .unknown, span: nil),
                total: .init(value: usd(485000), span: span(badTotal ? weight : price)), lineItems: lines,
                includedServices: [], excludedServices: [], inventory: [], basis: .init(value: .unknown, span: nil),
                estimatedWeightLb: .init(value: 4850, span: span(weight)),
                estimatedVolumeCuFt: .init(value: complete ? 350 : 4850, span: span(complete ? volume : weight)),
                valuation: .init(value: .unknown, span: nil), pickupWindow: nil, deliveryWindow: nil,
                deposit: .init(value: usd(0), span: span(deposit)),
                cancellationTerms: nil)
            let decision = CommitPolicy.decideQuoteExtraction(
                documentId: id, extraction: proposed, sourceText: SpanNormalization.joinPages([page]),
                ocrPageText: ocr ? [1: page] : nil)
            let run = UUID()
            let p = UUID()
            if local {
                let model = Proposal(
                    id: p, householdId: move.householdID, documentId: id, moveId: move.moveID, task: "extract_quote",
                    model: "rehearsal",
                    runId: run, candidates: decision.reviewItems,
                    arithmeticInconsistency: decision.arithmeticInconsistency,
                    status: decision.proposalStatus, createdAt: Date())
                try store.saveProposal(model)
            }
            let event = try DocumentCommands.commitQuoteExtraction(
                householdId: move.householdID, documentId: id, decision: decision, proposalId: p,
                task: "extract_quote", taskVersion: "7", model: "rehearsal", runId: run, context: move.command())
            try event.validate()
            try store.append([event])
            return event
        }
        func edit(_ review: QuoteReview, _ path: String, _ text: String?, on other: HouseholdStore? = nil) throws {
            try (other ?? store).saveQuoteReview(
                review, edit: .figure(path: path, value: text), context: move.command())
        }
        func current(_ other: HouseholdStore? = nil) throws -> CurrentQuote {
            try #require(try (other ?? store).moveBoard(id: move.moveID)?.currentQuote(id, now: Date()))
        }
        var review: QuoteReview { get throws { try store.quoteReview(id) } }
        var events: [EventEnvelope] { get throws { try store.allEnvelopes(householdId: move.householdID) } }
    }

    @Test func incompleteListCreditNewReadingAndDeletionAcrossStores() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("practice.sqlite").path
        let s = try Example(HouseholdStore(path: path))
        let original = try s.write()
        let json = String(decoding: try HomerJSON.encoder.encode(original), as: UTF8.self)
        #expect(!json.contains("Credit: packing") && !json.contains("\"amountCents\":30000"))
        let local = try s.review
        #expect(local.document.figureAudit?.lineCount == 3 && local.document.figureAudit?.pending == [1])
        #expect(local.document.figureAudit?.fields == ["estimatedVolumeCuFt"])
        #expect(local.document.figureAudit?.reading == original.id)
        #expect(local.figures.charges.map(\.state) == [.checked, .open, .checked])
        let open = try #require(local.figures.charges.first { $0.needsReview })
        #expect(open.displayValue.contains("300.00") && open.canConfirm == false)
        #expect(try s.current().effective.extraction.lineItems.isEmpty)
        #expect(try s.current().analysis.costRange?.low.amountCents == 485000)
        #expect(try s.current().notes.contains { $0.rule == .lineItemsDontAddUp })
        #expect(try !s.current().flags.contains { $0.rule == .lineItemsDontAddUp })
        #expect(try s.store.quoteLetter(s.id).content.questions.contains { $0.id == "shipment_units_check" })
        let copy = try HouseholdStore()
        try copy.append(Array(s.events.reversed()))
        let remote = try copy.quoteReview(s.id)
        #expect(remote.proposal == nil && remote.figures.charges[1].displayValue.isEmpty)
        #expect(remote.figures.charges[1].id == open.id)
        #expect(remote.figures.figure("estimatedVolumeCuFt")?.state == .open)
        #expect(throws: MoveInputError.invalid) { try s.edit(remote, open.id, "Credit: $300.00", on: copy) }
        try s.edit(remote, open.id, "Credit: packing: ($300.00)", on: copy)
        let edited = try #require(try copy.envelopes(streamId: s.id).last)
        #expect(edited.actor.kind == .user && edited.proposalId == nil)
        #expect(edited.provenance.allSatisfy { $0.extractor.kind == .human })
        try s.store.append([edited])
        #expect(throws: MoveInputError.reference) { try s.edit(local, open.id, "Credit: -$200") }
        for db in [s.store, copy, try HouseholdStore(path: path)] {
            let current = try s.current(db)
            let quote = current.effective.extraction
            #expect(quote.lineItems.map(\.amount.amountCents) == [500000, -30000, 15000])
            #expect(QuoteVerification.checkArithmetic(quote).first?.passed == true)
            #expect(!current.notes.contains { $0.rule == .lineItemsDontAddUp })
            #expect(!current.flags.contains { $0.rule == .lineItemsDontAddUp })
            #expect(current.effective.verifiedFactPaths.contains("lineItems[1]"))
            #expect(try db.quoteReview(s.id).figures.charges[1].state == .recorded)
        }
        let prior = try s.review
        let updated = try s.write(complete: true)
        #expect(throws: MoveInputError.reference) { try s.edit(prior, open.id, nil) }
        let new = try s.review
        #expect(new.document.figureAudit?.reading == updated.id)
        #expect(new.figures.figure(open.id) == nil)
        #expect(new.figures.pending.isEmpty)
        #expect(try s.current().effective.extraction.lineItems.map(\.amount.amountCents) == [500000, -30000, 15000])
        #expect(throws: MoveInputError.reference) { try s.edit(new, open.id, "Credit: -$200") }
        let first = new.figures.charges[0].id
        try s.edit(new, first, "Moving service: $4,950")
        #expect(try s.current().flags.contains { $0.rule == .lineItemsDontAddUp })
        try s.edit(s.review, first, "Moving service: $5,000")
        #expect(try !s.current().flags.contains { $0.rule == .lineItemsDontAddUp })
        let before = try s.review
        let deletion = try DocumentCommands.deleteDocument(
            householdId: s.move.householdID, documentId: s.id, context: s.move.command())
        try s.store.append([deletion])
        #expect(throws: MoveInputError.reference) { try s.edit(before, "total", "1") }
        try s.store.append([original, edited, updated])
        #expect(try s.store.document(id: s.id) == nil)
        #expect(try s.store.envelopes(streamId: s.id).map(\.id) == [deletion.id])
    }

    @Test func missingOrWrongChecksKeepPricesOffTheBoardUntilReviewed() throws {
        let s = try Example(HouseholdStore())
        let older = try s.write(ocr: false, local: false, complete: true)
        let old = try s.review
        #expect(old.document.quoteExtraction?.total?.value.amountCents == 485000)
        #expect(old.document.figureAudit == nil)
        #expect(old.figures.figure("total")?.state == .open)
        #expect(old.figures.figure("total")?.canConfirm == true)
        #expect(old.figures.charges.allSatisfy { $0.needsReview })
        #expect(try s.current().effective.extraction.total == nil)
        #expect(try s.current().analysis.costRange == nil)
        #expect(MoveTerms.from(old.document)?.total == nil)
        let a = try s.write(complete: true)
        let b = try s.write(complete: true)
        let source = try #require(a.provenance.first)
        let first = try #require(a.provenance.first { $0.extractor.task == "quote_figures" })
        let second = try #require(b.provenance.first { $0.extractor.task == "quote_figures" })
        let legacy = try #require(older.provenance.first)
        for proof in [[source, second], [source, first, first], [legacy, first], [second, source], [source]] {
            let replay = try EventEnvelopeBuilder.makeEnvelope(
                index: 0, householdId: s.move.householdID, streamType: .document, streamId: s.id, event: a.event,
                actor: a.actor, provenance: proof, proposalId: a.proposalId, context: s.move.command())
            try s.store.append([replay])
            let current = try s.current()
            #expect(current.document.figureAudit == nil && current.analysis.costRange == nil)
            #expect(current.effective.extraction.lineItems.isEmpty)
            #expect(current.effective.extraction.total == nil)
            #expect(try s.review.figures.figure("total")?.state == .open)
        }
        try s.edit(s.review, "total", "$4,850.00")
        #expect(try s.review.figures.figure("total")?.state == .recorded)
        #expect(try s.current().analysis.costRange?.low.amountCents == 485000)
        #expect(try s.current().effective.extraction.lineItems.isEmpty)
        try s.edit(s.review, "total", "4,800")
        #expect(try s.current().effective.extraction.total?.value.amountCents == 480000)
        #expect(try MoveTerms.from(s.review.document)?.total?.amountCents == 480000)
    }

    @Test func repeatedAmountsAllowIndependentExplicitDecisions() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(repeated: true, complete: true)
        let quote = try s.review
        let charges = quote.figures.charges
        #expect(charges.count == 4)
        #expect(charges[2].needsReview && charges[3].needsReview)
        #expect(charges[2].id != charges[3].id)
        #expect(charges[2].displayValue == charges[3].displayValue)
        #expect(try s.current().effective.extraction.lineItems.isEmpty)
        try s.edit(quote, charges[2].id, "Fuel: $150")
        #expect(try s.review.figures.pending.map(\.id) == [charges[3].id])
        try s.edit(s.review, charges[3].id, nil)
        #expect(try s.review.figures.charges.map(\.state) == [.checked, .checked, .recorded, .removed])
        #expect(try s.current().effective.extraction.lineItems.map(\.amount.amountCents) == [500000, -30000, 15000])
        try s.edit(s.review, charges[3].id, "Fuel: $150")
        #expect(
            try s.current().effective.extraction.lineItems.map(\.amount.amountCents) == [500000, -30000, 15000, 15000])
        #expect(try s.current().flags.contains { $0.rule == .lineItemsDontAddUp })
        try s.edit(s.review, charges[2].id, nil)
        #expect(try !s.current().flags.contains { $0.rule == .lineItemsDontAddUp })
        #expect(try s.current().effective.extraction.lineItems.count == 3)
    }

    @Test func comparisonUsesTheReviewedTotalAndCannotResurrectAStaleOne() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(badTotal: true)
        let open = try s.review
        func input(_ review: QuoteReview?) throws -> QuoteComparisonInput {
            let shipment = QuoteShipment(try s.move.board)
            return try #require(shipment.comparisonInput(for: s.id, review: review, now: Date()))
        }
        func column(_ review: QuoteReview?) throws -> QuoteComparisonColumn {
            QuoteComparisonBuilder.build(quotes: [try input(review)]).columns[0]
        }
        for review in [nil, open] {
            let initial = try column(review)
            #expect(initial.cell(for: .quotedTotal).state == .checkThis)
            #expect(initial.cell(for: .quotedTotal).value == "Check total")
            #expect(initial.cell(for: .quotedTotal).detail == .factPath("total"))
            #expect(initial.expectedFinalMidpointCents == nil)
        }
        try s.edit(open, "total", "$4,900.50")
        for revision in [open, try s.review] {
            let changed = try column(revision)
            #expect(changed.cell(for: .quotedTotal).value == "$4,900.50")
            #expect(changed.cell(for: .quotedTotal).state == .verified)
            #expect(changed.expectedFinalMidpointCents == 563558)
        }
        try s.edit(s.review, "total", nil)
        let erased = try column(open)
        #expect(erased.cell(for: .quotedTotal).state == .notStated)
        #expect(erased.expectedFinalMidpointCents == nil)
        _ = try s.write(complete: true)
        #expect(try column(nil).expectedFinalMidpointCents == nil)
        try s.edit(s.review, "total", "$4,850")
        #expect(try column(open).cell(for: .quotedTotal).value == "$4,850.00")
        #expect(try input(nil).analysis?.costRange?.low.amountCents == 485000)
    }

    @Test func entryPreviewsExactlyWhatTheReaderWillUse() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(badTotal: true)
        let review = try s.review
        let price = try #require(review.figures.figure("total"))
        #expect(price.needsReview && !price.canConfirm)
        let candidate = try #require(review.proposal?.candidates.first { $0.factPath == "total" })
        #expect(throws: MoveInputError.reference) {
            try s.store.saveQuoteReview(review, edit: .confirm(candidate), context: s.move.command())
        }
        var form = QuoteFigureEntry(price)
        #expect(form.amount.isEmpty && price.presentedValue == nil && price.original?.contains("4,850") == true)
        form.amount = "4850 lb"
        #expect(form.result == .issue(price.entryHint))
        form.amount = "4850"
        #expect(form.result == .ready("$4,850.00"))
        try s.edit(review, price.id, "$4,850.00")
        let next = try s.review
        let line = next.figures.charges[1]
        var credit = QuoteFigureEntry(line)
        #expect(credit.amount == "" && credit.description == "Credit: packing")
        credit.amount = "300"
        if case .ready = credit.result { Issue.record("Unmarked credit was allowed") }
        credit.kind = .credit
        for text in ["+300", "0", "$-300.99.99", "123 123", "300.123", "USD 300/hr"] {
            credit.amount = text
            if case .ready = credit.result { Issue.record("Ambiguous credit \(text)") }
        }
        for text in ["($300)", "-300.00", "$−300", "300"] {
            credit.amount = text
            #expect(credit.result == .ready("Credit: packing: -$300.00"))
        }
        credit.description = "Door code 1234"
        #expect(credit.result == .issue(MoveInputError.access.localizedDescription))
        credit.description = "Credit: packing"
        guard case .ready(let value) = credit.result else {
            Issue.record("Credit not ready")
            return
        }
        try s.edit(next, line.id, value)
        let reopened = try s.review
        let edited = QuoteFigureEntry(reopened.figures.charges[1])
        #expect(edited.kind == .credit && edited.amount == "300.00" && edited.result == .unchanged)
        let valid = try s.current().effective.extraction
        #expect(reopened.figures.sumNote(for: valid)?.contains("$4,850.00") == true)
        #expect(review.figures.sumNote(for: valid) == nil)
        let size = try #require(reopened.figures.figure("estimatedVolumeCuFt"))
        var volume = QuoteFigureEntry(size)
        volume.amount = "350.25 lb"
        #expect(volume.result == .issue(size.entryHint))
        volume.amount = "350.250"
        #expect(volume.result == .ready("350.25 cu ft"))
        try s.edit(reopened, "total", "$4,849.99")
        let under = try s.review
        #expect(try under.figures.sumNote(for: s.current().effective.extraction)?.contains("$0.01 lower") == true)
        try s.edit(under, line.id, nil)
        let after = try s.review
        let blank = QuoteFigureEntry(after.figures.charges[1])
        #expect(blank.amount.isEmpty && blank.description.isEmpty && !blank.row.mayRemove)
        #expect(try after.figures.sumNote(for: s.current().effective.extraction)?.contains("$300.01 lower") == true)
    }

    @Test func explicitZeroInvalidOldValueRecoveryAndRemoval() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(local: false, badTotal: true)
        let initial = try s.review
        #expect(initial.proposal == nil && initial.figures.figure("total")?.needsReview == true)
        #expect(try s.current().analysis.costRange == nil)
        #expect(try s.current().notes.contains { $0.rule == .noTotalStated })
        #expect(try !s.current().flags.contains { $0.rule == .noTotalStated })
        #expect(MoveTerms.from(initial.document)?.total == nil)
        for bad in ["-200", "1,00.00", "CAD $50", "$1 or 50", "1e6", "200/hr", "$500.000"] {
            #expect(throws: MoveInputError.invalid) { try s.edit(initial, "total", bad) }
        }
        try s.edit(initial, "total", "USD $4,850.00")
        try s.edit(s.review, "deposit", "$1,200.00")
        #expect(try s.current().flags.contains { $0.rule == .highDeposit })
        try s.edit(s.review, "deposit", "0")
        #expect(try !s.current().flags.contains { $0.rule == .highDeposit })
        #expect(try MoveTerms.from(s.review.document)?.deposit?.amountCents == 0)
        #expect(try MoveTerms.from(s.review.document)?.total?.amountCents == 485000)
        try s.edit(s.review, "estimatedWeightLb", "4,925.5 lbs")
        try s.edit(s.review, "estimatedVolumeCuFt", "350.375 cu ft")
        #expect(try s.current().effective.extraction.estimatedWeightLb?.value == 4925.5)
        #expect(try s.current().effective.extraction.estimatedVolumeCuFt?.value == 350.375)
        #expect(try !s.store.quoteLetter(s.id).content.questions.contains { $0.id == "shipment_units_check" })
        // Replay an earlier application that accepted arbitrary text.
        let context = s.move.command()
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let historic = try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: s.move.householdID,
            streamType: .document, streamId: s.id,
            event: .quoteFactCorrected(
                .init(
                    type: "quote.fact_corrected", documentId: s.id, factPath: "total",
                    value: "$3,500 or $4,850", previousValue: nil)), actor: actor, provenance: provenance,
            proposalId: nil, context: context)
        try s.store.append([historic])
        let conflict = try s.review
        #expect(conflict.figures.figure("total")?.state == .invalid)
        #expect(try s.current().effective.extraction.total == nil)
        #expect(try s.current().analysis.costRange == nil && MoveTerms.from(conflict.document)?.total == nil)
        try s.edit(conflict, "total", "$4,850")
        #expect(try s.current().analysis.costRange?.low.amountCents == 485000)
        try s.edit(s.review, "total", nil)
        #expect(try s.current().analysis.costRange == nil)
        #expect(try s.review.figures.figure("total")?.state == .removed)
        #expect(try MoveTerms.from(s.review.document)?.total == nil)
    }
}
