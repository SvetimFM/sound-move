import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SharedQuoteFigureStorageTests {
    typealias Example = QuoteFigureStorageTests.Example

    private func replica(_ log: [EventEnvelope]) throws -> HouseholdStore {
        let db = try HouseholdStore()
        try db.append(log)
        return db
    }
    private func make(_ db: HouseholdStore, _ id: UUID, _ edit: QuoteEdit) throws -> EventEnvelope {
        let review = try db.quoteReview(id)
        let freshDevice = UUID()
        let context = CommandContext(deviceId: freshDevice, hlcGenerator: HLCGenerator())
        try db.saveQuoteReview(review, edit: edit, context: context)
        let events = try db.envelopes(streamId: id)
        return try #require(events.first { $0.deviceId == freshDevice })
    }
    private func price(_ db: HouseholdStore, _ id: UUID, _ path: String, _ entry: String?) throws -> EventEnvelope {
        try make(db, id, .figure(path: path, value: entry))
    }
    private func add(_ db: HouseholdStore, _ id: UUID, _ entry: String) throws -> EventEnvelope {
        let review = try db.quoteReview(id)
        let new = try #require(review.figures.addition)
        return try price(db, id, new.id, entry)
    }
    private func answer(_ event: EventEnvelope) throws -> QuoteFigureReviewed {
        guard case .quoteFigureReviewed(let entry) = event.event else { throw MoveInputError.invalid }
        return entry
    }

    @Test func fakeImportCanRehearseTwoOfflineAuthors() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(badTotal: true, company: "Orchard Example Transport")
        try SeattleDemo.offlinePrices(document: s.id, store: s.store, context: s.move.command)
        let initial = try s.review
        #expect(initial.figures.figure("total")?.competing == ["$4,850.00", "$5,850.00"])
        #expect(initial.figures.canCheckList && initial.figures.charges.count == 5)
        #expect(try s.current().effective.extraction.lineItems.isEmpty && s.current().analysis.costRange == nil)
        try s.edit(initial, "total", "4,850")
        for row in initial.figures.charges.suffix(2) { try s.edit(s.review, row.id, nil) }
        let current = try s.current()
        #expect(QuoteVerification.checkArithmetic(current.effective.extraction).first?.passed == true)
        #expect(current.analysis.costRange?.low.amountCents == 485000)
    }

    @Test func twoOfflineTotalsResolutionPartialSyncAndThirdWriter() throws {
        let s = try Example(HouseholdStore())
        let source = try s.write(complete: true)
        let initial = try s.events
        let a = try replica(initial)
        let b = try replica(initial.reversed())
        let c = try replica(initial)
        let first = try price(a, s.id, "total", "$4,850.00")
        let second = try price(b, s.id, "total", "5,500")
        let third = try price(c, s.id, "total", "$5,850")
        let stale = try a.quoteReview(s.id)
        let letter = try b.quoteLetter(s.id)
        #expect(try answer(first).basisIds.isEmpty)
        #expect(try answer(second).readingId == source.id)
        try a.append([second])
        try b.append([first, second])
        #expect(throws: MoveInputError.reference) { try s.edit(stale, "total", "4000", on: a) }
        #expect(throws: MoveInputError.reference) {
            try b.saveQuoteLetter(letter, keeping: [], text: "Old total?", context: s.move.command())
        }
        for db in [a, b] {
            let current = try s.current(db)
            let figures = try db.quoteReview(s.id).figures
            let row = try #require(figures.figure("total"))
            #expect(row.needsReview && !row.canConfirm && row.presentedValue == nil)
            #expect(row.competing == ["$4,850.00", "$5,500.00"])
            #expect(current.analysis.costRange == nil && current.effective.extraction.total == nil)
            #expect(current.effective.extraction.deposit?.value.amountCents == 0)
            #expect(current.effective.extraction.lineItems.count == 3)
            #expect(MoveTerms.from(current.document)?.total == nil)
            #expect(current.notes.contains { $0.rule == .noTotalStated })
            #expect(try db.quoteLetter(s.id).content.questions.contains { $0.text.contains("written total") })
        }
        let resolved = try price(a, s.id, "total", "$4,850.00")
        #expect(try Set(answer(resolved).basisIds) == [first.id, second.id])
        let partial = try replica(initial + [resolved])
        #expect(try s.current(partial).effective.extraction.total == nil)
        try partial.append([second])
        #expect(try s.current(partial).analysis.costRange == nil)
        try partial.append([first])
        try b.append([resolved])
        for db in [a, b, partial] {
            #expect(try s.current(db).effective.extraction.total?.value.amountCents == 485000)
            #expect(try db.quoteReview(s.id).figures.figure("total")?.competing.isEmpty == true)
            try db.append([third])
            #expect(try db.quoteReview(s.id).figures.figure("total")?.competing == ["$4,850.00", "$5,850.00"])
            #expect(try s.current(db).analysis.costRange == nil)
        }
        let newest = try price(b, s.id, "total", "4,950")
        let all = initial + [first, second, third, resolved, newest]
        let durable = try replica(all.reversed())
        #expect(try s.current(durable).effective.extraction.total?.value.amountCents == 495000)
        #expect(try s.current(durable).flags.contains { $0.rule == .lineItemsDontAddUp })
        try a.append([newest, first])
        #expect(try a.quoteReview(s.id).document == durable.quoteReview(s.id).document)
    }

    @Test func equivalentAnswersAndIndependentQuantitiesDoNotCreateDisputes() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(complete: true)
        let initial = try s.events
        let first = try replica(initial)
        let second = try replica(initial)
        let line = try s.review.figures.charges[1].id
        let edits = [
            try price(first, s.id, "total", "4850"),
            try price(second, s.id, "total", "USD 4,850.00"),
            try price(first, s.id, "estimatedWeightLb", "4860 lb"),
            try price(first, s.id, "estimatedVolumeCuFt", "200"),
            try price(second, s.id, "estimatedVolumeCuFt", "300 cu ft"),
            try price(first, s.id, "deposit", "1200"),
            try price(second, s.id, "deposit", nil),
            try price(first, s.id, line, "Credit: packing: ($300)"),
            try price(second, s.id, line, "Credit: packing: -$299"),
        ]
        let joined = try replica(initial + edits.reversed())
        let doc = try s.current(joined)
        #expect(doc.analysis.costRange?.low.amountCents == 485000)
        #expect(doc.effective.extraction.estimatedWeightLb?.value == 4860)
        #expect(doc.effective.extraction.estimatedVolumeCuFt == nil)
        #expect(doc.effective.extraction.deposit == nil && doc.effective.extraction.lineItems.isEmpty)
        #expect(!doc.flags.contains { $0.rule == .highDeposit || $0.rule == .lineItemsDontAddUp })
        let review = try joined.quoteReview(s.id)
        #expect(review.figures.figure("deposit")?.competing.contains(CommitPolicy.lineItemExcludedValue) == true)
        #expect(review.figures.figure(line)?.competing.count == 2)
        #expect(review.figures.figure("total")?.competing == [])
        _ = try price(joined, s.id, "deposit", "$1,200.00")
        #expect(try s.current(joined).flags.contains { $0.rule == .highDeposit })
        _ = try price(joined, s.id, line, "Credit: packing: -300.00")
        #expect(try s.current(joined).effective.extraction.lineItems.count == 3)
        #expect(try joined.quoteReview(s.id).figures.pending.map(\.id) == ["estimatedVolumeCuFt"])
    }

    @Test func missingLineCanBeRecordedAndSameNamedAdditionsRequireAListReview() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(complete: true)
        let original = try s.events
        let one = try replica(original)
        let two = try replica(original)
        let first = try add(one, s.id, "Parking: $95")
        let second = try add(two, s.id, "Parking: $95")
        let firstKey = try answer(first).factPath
        let secondKey = try answer(second).factPath
        #expect(firstKey != secondKey)
        try one.append([first])
        #expect(try s.current(one).effective.extraction.lineItems.count == 4)
        try one.append([second])
        let open = try one.quoteReview(s.id)
        #expect(open.figures.charges.count == 5)
        #expect(open.figures.canCheckList && open.figures.breakdownNote?.contains("more than once") == true)
        #expect(try s.current(one).effective.extraction.lineItems.isEmpty)
        let witness = try make(one, s.id, .checkPriceLines)
        #expect(try answer(witness).operation == .checkList)
        #expect(try Set(answer(witness).basisIds) == [first.id, second.id])
        #expect(try s.current(one).effective.extraction.lineItems.count == 5)
        #expect(try one.quoteReview(s.id).figures.canCheckList == false)
        #expect(throws: MoveInputError.reference) {
            try one.saveQuoteReview(open, edit: .checkPriceLines, context: s.move.command())
        }
        try two.append([witness])
        #expect(try s.current(two).effective.extraction.lineItems.isEmpty)
        try two.append([first])
        #expect(try s.current(two).effective.extraction.lineItems.count == 5)
        let changed = try price(two, s.id, secondKey, "Parking: $90.00")
        #expect(try two.quoteReview(s.id).figures.canCheckList)
        try one.append([changed, witness])
        #expect(try s.current(one).effective.extraction.lineItems.isEmpty)
        _ = try price(one, s.id, secondKey, nil)
        #expect(try s.current(one).effective.extraction.lineItems.count == 4)
        #expect(try one.quoteReview(s.id).figures.figure(firstKey)?.presentedValue == "Parking: $95.00")
        _ = try price(one, s.id, firstKey, "Garage: $95.00")
        _ = try add(one, s.id, "Parking refund: -$95.00")
        let current = try s.current(one)
        #expect(current.effective.extraction.lineItems.count == 5)
        #expect(QuoteVerification.checkArithmetic(current.effective.extraction).first?.passed == true)
    }

    @Test func aFreshReadingDoesNotEraseAChangedCreditOrCarryASignoffForward() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(complete: true)
        let key = try s.review.figures.charges[1].id
        _ = try price(s.store, s.id, key, "Credit: packing: -$325")
        let old = try s.review
        _ = try s.write(complete: true)
        let mismatch = try s.review
        #expect(mismatch.figures.figure(key) == nil && mismatch.figures.pending.isEmpty)
        #expect(mismatch.figures.earlierDecisions == ["Credit: packing: -$325.00"])
        #expect(mismatch.figures.canCheckList)
        #expect(try s.current().effective.extraction.lineItems.isEmpty)
        #expect(throws: MoveInputError.reference) { try s.edit(old, key, "Credit: -$200") }
        let receipt = try make(s.store, s.id, .checkPriceLines)
        #expect(try s.current().effective.extraction.lineItems[1].amount.amountCents == -30000)
        _ = try price(s.store, s.id, "deposit", "250")
        #expect(try s.current().effective.extraction.lineItems.count == 3)
        _ = try s.write(complete: true)
        try s.store.append([receipt])
        #expect(try s.review.figures.canCheckList)
        let fresh = try s.review.figures.charges[1].id
        _ = try price(s.store, s.id, fresh, "Credit: packing: -$325")
        #expect(try s.current().effective.extraction.lineItems.count == 3)
        #expect(try s.current().flags.contains { $0.rule == .lineItemsDontAddUp })
        #expect(try s.review.figures.earlierDecisions.isEmpty)
        let deletion = try DocumentCommands.deleteDocument(
            householdId: s.move.householdID, documentId: s.id, context: s.move.command())
        let all = try s.events
        try s.store.append([deletion])
        try s.store.append(all.reversed())
        #expect(try s.store.document(id: s.id) == nil)
        #expect(try s.store.envelopes(streamId: s.id).map(\.id) == [deletion.id])
    }

    @Test func aLegacyListCanRecoverAfterAnExplicitCheckAndReopensWithALateRow() throws {
        let s = try Example(HouseholdStore())
        _ = try s.write(ocr: false, local: false, complete: true)
        let original = try s.events
        let initial = try s.review
        #expect(!initial.figures.canCheckList && initial.figures.charges.count == 3)
        #expect(throws: MoveInputError.invalid) {
            try s.store.saveQuoteReview(initial, edit: .checkPriceLines, context: s.move.command())
        }
        for (index, value) in ["Moving service: $5000", "Credit: packing: -$300", "Fuel: $150"].enumerated() {
            try s.edit(s.review, initial.figures.charges[index].id, value)
        }
        #expect(try s.review.figures.canCheckList)
        #expect(try s.current().effective.extraction.lineItems.isEmpty)
        let choice = try make(s.store, s.id, .checkPriceLines)
        #expect(try s.current().effective.extraction.lineItems.count == 3)
        let other = try replica(original)
        let extra = try add(other, s.id, "Parking: $70")
        try s.store.append([extra, choice])
        #expect(try s.review.figures.canCheckList)
        #expect(try s.current().effective.extraction.lineItems.isEmpty)
        _ = try make(s.store, s.id, .checkPriceLines)
        let copy = try replica(s.events.reversed())
        #expect(try s.current(copy).effective.extraction.lineItems.count == 4)
        #expect(try s.current(copy).effective.extraction.total == nil)
        #expect(try copy.quoteReview(s.id).figures.addition?.state == .absent)
    }

    @Test func earlierLocalSuggestionStaysInTheReviewedListWithoutSendingItsMistake() throws {
        let s = try Example(HouseholdStore())
        let older = try s.write(ocr: false)
        let prior = try s.review
        #expect(prior.document.figureAudit == nil && prior.figures.charges.count == 3)
        let missing = try #require(prior.figures.charges.last)
        #expect(missing.id.contains("]#") && missing.id.hasSuffix("@\(older.id.uuidString)"))
        #expect(missing.original?.contains("Credit: packing") == true)
        #expect(!missing.canConfirm && missing.needsReview)
        let empty = try replica(s.events.reversed())
        #expect(try empty.quoteReview(s.id).figures.charges.count == 2)
        let first = try price(s.store, s.id, missing.id, "Credit: packing: -$300")
        let correct = try answer(first)
        #expect(correct.value == "Credit: packing: -$300")
        #expect(correct.basisIds.isEmpty)
        #expect(first.proposalId == prior.proposal?.id)
        try empty.append([first])
        let synced = try empty.quoteReview(s.id)
        #expect(synced.proposal == nil && synced.figures.charges.count == 3)
        #expect(synced.figures.figure(missing.id)?.presentedValue == "Credit: packing: -$300.00")
        for (index, value) in ["Moving service: $5,000", "Fuel: $150"].enumerated() {
            try s.edit(s.review, prior.figures.charges[index].id, value)
        }
        _ = try make(s.store, s.id, .checkPriceLines)
        try empty.append(s.events.reversed())
        for store in [empty, s.store] {
            let completed = try store.quoteReview(s.id)
            #expect(completed.figures.charges.count == 3)
            #expect(completed.figures.charges.allSatisfy { $0.state == .recorded })
            let read = try s.current(store)
            #expect(read.effective.extraction.lineItems.map(\.amount.amountCents) == [500000, 15000, -30000])
        }
    }

    @Test func oldCacheRebuildKeepsManualHistoryAndRejectsEarlierAutomaticPriceClaims() throws {
        let s = try Example(HouseholdStore())
        let reading = try s.write(ocr: false, local: false, complete: true)
        let manual = try DocumentCommands.correctQuoteFact(
            householdId: s.move.householdID, documentId: s.id,
            factPath: "total", correctedValue: "4,950", previousValue: "4,850", task: "extract_quote",
            model: "practice", runId: UUID(), context: s.move.command())
        let nonHuman = try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: s.move.householdID, streamType: .document, streamId: s.id,
            event: .quoteFactConfirmed(
                .init(type: "quote.fact_confirmed", documentId: s.id, factPath: "deposit", value: "1100")),
            actor: reading.actor, provenance: reading.provenance, proposalId: reading.proposalId,
            context: s.move.command())
        try s.store.append([manual, nonHuman])
        let db = try DatabaseQueue()
        let migrator = Migrations.migrator()
        try migrator.migrate(db, upTo: "v28_switchCleanup")
        let all = try s.events
        let grant = UUID()
        try db.write { conn in
            for event in all { try HouseholdStore.appendOne(event, db: conn) }
            var raw = try #require(try DocumentRow.fetchOne(conn, key: s.id.uuidString))
            let original = try #require(raw.toProjection()?.quoteExtraction)
            raw.quoteExtractionJSON = try HomerJSON.encoder.encode(original)
            raw.confirmedFactsJSON = try HomerJSON.encoder.encode(["total": "4,950", "deposit": "1100"])
            try raw.update(conn)
            try conn.execute(
                sql: "INSERT INTO documentNetworkPermission VALUES (?,?,?)",
                arguments: [s.id.uuidString, s.move.householdID.uuidString, grant.uuidString])
        }
        try migrator.migrate(db)
        try migrator.migrate(db)
        try db.read { conn in
            let result = try #require(try DocumentRow.fetchOne(conn, key: s.id.uuidString)?.toProjection())
            #expect(result.figureHistory.reading == reading.id)
            #expect(result.confirmedFacts["deposit"] == nil)
            #expect(result.reviewedExtraction?.extraction.deposit == nil)
            #expect(result.reviewedExtraction?.extraction.total?.value.amountCents == 495000)
            #expect(try EventRow.fetchCount(conn) == all.count)
            #expect(try historicPermissionID(s.id, s.move.householdID, conn) == grant)
            #expect(try OnlineState.grant(s.id, s.move.householdID, conn) == nil)
        }
    }

}
