import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct QuoteReviewStorageTests {
    private struct SetUp {
        let move: SeattleTestMove
        var store: HouseholdStore { move.store }
        let id: UUID
        let proposal: Proposal
        let reading: EventEnvelope

        init(local: Bool = true) throws {
            let m = try SeattleTestMove(HouseholdStore())
            move = m
            let doc = try DocumentCommands.recordDocumentReceived(
                householdId: m.householdID, moveId: m.moveID, sha256: String(repeating: "2", count: 64),
                pageCount: 3, byteCount: 6_000, channel: .fileImport, receivedAt: Date(), context: m.command())
            let d = doc.streamId
            id = d
            let classification = CommitPolicy.decideClassification(documentId: d, kind: .quote, confidence: 1)
            let typed = try #require(
                try DocumentCommands.commitClassification(
                    householdId: m.householdID,
                    documentId: d, decision: classification, proposalId: UUID(), task: "classify_document",
                    taskVersion: "1",
                    model: "fake", runId: UUID(), context: m.command()))
            try m.store.append([doc, typed])
            let pid = UUID()
            let run = UUID()
            let text = "This is a binding estimate. Released Value at $0.60 per pound per article."
            let q = QuoteExtraction(
                vendor: .init(name: nil, usdot: nil, mcNumber: nil, role: .init(value: .unknown, span: nil)),
                quoteType: .init(value: .binding, span: .init(page: 1, quote: "binding estimate")), total: nil,
                lineItems: [], includedServices: [], excludedServices: [], inventory: [],
                basis: .init(value: .unknown, span: nil),
                estimatedWeightLb: nil, estimatedVolumeCuFt: nil,
                valuation: .init(
                    value: .releasedValue, span: .init(page: 1, quote: "Released Value at $0.60 per pound per article.")
                ),
                pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil)
            let decision = CommitPolicy.decideQuoteExtraction(documentId: d, extraction: q, sourceText: text)
            let p = Proposal(
                id: pid, householdId: m.householdID, documentId: d, moveId: m.moveID, task: "extract_quote",
                model: "fake", runId: run, candidates: decision.reviewItems, arithmeticInconsistency: nil,
                status: decision.proposalStatus, createdAt: Date())
            proposal = p
            if local { try m.store.saveProposal(p) }
            let event = try DocumentCommands.commitQuoteExtraction(
                householdId: m.householdID, documentId: d, decision: decision, proposalId: pid, task: p.task,
                taskVersion: "5",
                model: p.model, runId: run, context: m.command())
            reading = event
            try m.store.append([event])
        }

        var review: QuoteReview { get throws { try store.quoteReview(id) } }
        var events: [EventEnvelope] { get throws { try store.envelopes(streamId: id) } }
        func repeatExtraction() throws -> UUID {
            let entry = try EventEnvelopeBuilder.makeEnvelope(
                index: 0, householdId: move.householdID,
                streamType: .document, streamId: id, event: reading.event, actor: reading.actor,
                provenance: reading.provenance,
                proposalId: UUID(), context: move.command())
            try store.append([entry])
            return entry.id
        }
        func write(_ edit: QuoteEdit, using review: QuoteReview) throws {
            try store.saveQuoteReview(review, edit: edit, context: move.command())
        }
    }

    @Test func migrationAndReplayKeepTheLookupAsHistoryWithoutOverridingThePerson() throws {
        for human in [true, false] {
            let s = try SetUp()
            let h = s.move.householdID
            if human {
                let role = try DocumentCommands.correctQuoteFact(
                    householdId: h, documentId: s.id, factPath: "vendor.role", correctedValue: "broker",
                    previousValue: "unknown", task: "extract_quote", model: "fake", runId: UUID(),
                    context: s.move.command())
                try s.store.append([role])
            }
            let auto = try DocumentCommands.resolveVendorRoleFromRegistry(
                householdId: h, documentId: s.id, role: .carrier, context: s.move.command())
            try s.store.append([auto])
            let expected = human ? "broker" : nil
            #expect(try s.review.document.confirmedFacts["vendor.role"] == expected)
            let all = try s.store.allEnvelopes(householdId: h)
            let database = try DatabaseQueue()
            let migrator = Migrations.migrator()
            let grant = UUID()
            try migrator.migrate(database, upTo: "v24_onlineTools")
            try database.write { db in
                for event in all { try HouseholdStore.appendOne(event, db: db) }
                // Prepare the v24 projection exactly as the former reducer wrote it.
                var row = try #require(try DocumentRow.fetchOne(db, key: s.id.uuidString))
                row.confirmedFactsJSON = try HomerJSON.encoder.encode(["vendor.role": "carrier"])
                try row.update(db)
                try db.execute(
                    sql: "INSERT INTO documentNetworkPermission VALUES (?,?,?)",
                    arguments: [s.id.uuidString, h.uuidString, grant.uuidString])
                #expect(
                    try DocumentRow.fetchOne(db, key: s.id.uuidString)?.toProjection()?.confirmedFacts["vendor.role"]
                        == "carrier")
            }
            try migrator.migrate(database)
            try migrator.migrate(database)
            try database.read { db in
                let row = try #require(try DocumentRow.fetchOne(db, key: s.id.uuidString)?.toProjection())
                #expect(row.confirmedFacts["vendor.role"] == expected)
                #expect(try EventRow.fetchCount(db) == all.count)
                #expect(try EventRow.fetchOne(db, key: auto.id.uuidString) != nil)
                #expect(try historicPermissionID(s.id, h, db) == grant)
                #expect(try OnlineState.grant(s.id, h, db) == nil)
            }
            let replica = try HouseholdStore()
            try replica.append(Array(all.reversed()))
            #expect(try replica.quoteReview(s.id).document.confirmedFacts["vendor.role"] == expected)
        }
    }

    @Test func draftingRechecksTheLiveMoveAndCannotCommitAnOldQuestion() throws {
        let s = try SetUp()
        let original = try s.store.quoteLetter(s.id)
        let selected = Set(original.content.questions.map(\.id))
        let text = original.content.body(selectedQuestionIds: selected)
        #expect(text.contains("valuation"))
        #expect(!text.contains("110%") && !text.contains("123 Example"))
        try s.move.add("6 x Chair")
        #expect(throws: MoveInputError.reference) {
            try s.store.saveQuoteLetter(original, keeping: selected, text: text, context: s.move.command())
        }
        let updated = try s.store.quoteLetter(s.id)
        try s.write(.valuation(.fullValue), using: s.review)
        #expect(throws: MoveInputError.reference) {
            try s.store.saveQuoteLetter(updated, keeping: [], text: "My edited question", context: s.move.command())
        }
        let checked = try s.store.quoteLetter(s.id)
        #expect(!checked.content.questions.contains { $0.rule == .releasedValueProtection })
        #expect(throws: MoveInputError.access) {
            try s.store.saveQuoteLetter(checked, keeping: [], text: "The gate code is 9886", context: s.move.command())
        }
        #expect(throws: MoveInputError.invalid) {
            try s.store.saveQuoteLetter(
                checked, keeping: ["removed"], text: "Please confirm.", context: s.move.command())
        }
        #expect(try s.review.document.messages.isEmpty)
        let saved = try s.store.saveQuoteLetter(
            checked, keeping: [], text: "Please confirm the chair count.", context: s.move.command())
        let only = try #require(try s.review.document.messages.first)
        #expect(only.id == saved && only.sentAt == nil)
        #expect(only.userEdited == true)
        #expect(only.body == checked.content.body(selectedQuestionIds: []))
        #expect(!only.body.contains("Please confirm the chair count."))
        let second = try s.store.quoteLetter(s.id)
        #expect(second == checked)
        _ = try s.repeatExtraction()
        #expect(throws: MoveInputError.reference) {
            try s.store.saveQuoteLetter(second, keeping: [], text: "Is this total accurate?", context: s.move.command())
        }
        #expect(try s.review.document.messages.count == 1)
        let newest = try s.store.quoteLetter(s.id)
        try s.store.append([
            DocumentCommands.deleteDocument(
                householdId: s.move.householdID, documentId: s.id, context: s.move.command())
        ])
        #expect(throws: MoveInputError.reference) {
            try s.store.saveQuoteLetter(newest, keeping: [], text: "Any other fees?", context: s.move.command())
        }
        #expect(try s.events.count == 1)
    }

    @Test func exactSuggestionAndCorrectionWithHumanSource() throws {
        let s = try SetUp()
        let original = try s.review
        let proposed = try #require(original.proposal?.candidates.first { $0.factPath == "valuation" })
        #expect(original.recorded == nil && original.proposed == .releasedValue)
        #expect(original.document.quoteExtraction?.valuation.value == .unknown)
        #expect(proposed.quote?.contains("pound") == true)
        #expect(throws: MoveInputError.reference) { try s.write(.confirm(proposed), using: original) }
        #expect(throws: MoveInputError.reference) { try s.write(.correct(proposed, "other"), using: original) }
        #expect(throws: MoveInputError.invalid) { try s.write(.valuation(.unrecognized("novel")), using: original) }
        try s.write(.valuation(.releasedValue), using: original)
        let event = try #require(try s.events.last)
        guard case .quoteFactConfirmed(let confirmation) = event.event else {
            Issue.record("Missing confirmation")
            return
        }
        #expect(confirmation.value == "released_value" && confirmation.factPath == "valuation")
        #expect(event.actor.kind == .user)
        #expect(event.provenance.contains { $0.source.kind == .userInput && $0.extractor.kind == .human })
        #expect(event.provenance.contains { $0.source.kind == .document && $0.extractor.runId == s.proposal.runId })
        #expect(event.proposalId == s.proposal.id)
        #expect(try s.review.proposal?.status == .edited)
        #expect(
            try s.move.board.currentQuote(s.id, now: Date())?.flags.contains { $0.rule == .releasedValueProtection }
                == true)
        let first = try s.review
        #expect(throws: MoveInputError.invalid) { try s.write(.valuation(.releasedValue), using: first) }
        #expect(throws: MoveInputError.reference) { try s.write(.valuation(.fullValue), using: original) }
        try s.write(.valuation(.fullValue), using: first)
        let latest = try #require(try s.events.last)
        guard case .quoteFactCorrected(let changed) = latest.event else {
            Issue.record("Missing correction")
            return
        }
        #expect(changed.previousValue == "released_value" && changed.value == "full_value")
        #expect(try s.review.recorded == .fullValue)
        #expect(try s.review.proposed == .releasedValue)
        try s.write(.valuation(.unknown), using: s.review)
        let cleared = try s.review
        #expect(cleared.recorded == .unknown)
        #expect(cleared.document.reviewedExtraction?.verifiedFactPaths.contains("valuation") == false)
        #expect(try s.move.board.offers.isEmpty && s.move.board.lossValues.isEmpty)
        #expect(try s.events.count == 6)
    }

    @Test func noLocalSuggestionStillSupportsAReviewWithNoInventedModel() throws {
        let s = try SetUp(local: false)
        let review = try s.review
        #expect(review.proposal == nil && review.proposed == nil)
        try s.write(.valuation(.other), using: review)
        let last = try #require(try s.events.last)
        #expect(last.proposalId == nil)
        #expect(last.provenance.allSatisfy { $0.extractor.kind == .human })
        #expect(last.provenance.contains { $0.source.kind == .document && $0.source.id == s.id.uuidString })
        guard case .quoteFactCorrected(let change) = last.event else {
            Issue.record("Expected manual correction")
            return
        }
        #expect(change.value == "other" && change.previousValue == nil)
        let replica = try HouseholdStore()
        let all = try s.store.allEnvelopes(householdId: s.move.householdID)
        try replica.append(Array(all.reversed()))
        let remote = try replica.quoteReview(s.id)
        #expect(remote.recorded == .other && remote.proposal == nil)
        #expect(remote.document.reviewedExtraction?.verifiedFactPaths.contains("valuation") == true)
        try replica.append(all)
        #expect(try replica.quoteReview(s.id) == remote)
    }

    @Test func orphanedNewerProposalCannotReplaceCommittedReading() throws {
        let s = try SetUp()
        let review = try s.review
        let unused = Proposal(
            id: UUID(), householdId: s.move.householdID, documentId: s.id, moveId: s.move.moveID, task: "extract_quote",
            model: "fake", runId: UUID(),
            candidates: [.init(factPath: "valuation", displayValue: "full_value", verified: false, reason: nil)],
            arithmeticInconsistency: nil, status: .pending, createdAt: Date().addingTimeInterval(60))
        try s.store.saveProposal(unused)
        #expect(try s.store.proposal(documentId: s.id, task: "extract_quote")?.id == unused.id)
        #expect(try s.review == review)
        #expect(try s.review.proposed == .releasedValue)
        let type = try #require(review.proposal?.candidates.first { $0.factPath == "quoteType" })
        try s.write(.confirm(type), using: review)
        #expect(try s.review.document.confirmedFacts["quoteType"] == "binding")
        #expect(try s.store.proposal(documentId: s.id, task: "extract_quote")?.status == .pending)
        #expect(try s.review.proposal?.status == .edited)
        try s.write(.correct(type, "hourly"), using: s.review)
        #expect(try s.review.document.confirmedFacts["quoteType"] == "hourly")
        let prior = try s.review
        let replacementID = try s.repeatExtraction()
        #expect(try s.review.readingID == replacementID)
        #expect(try s.review.proposal == nil)
        #expect(throws: MoveInputError.reference) { try s.write(.valuation(.fullValue), using: prior) }
        #expect(throws: MoveInputError.reference) { try s.write(.confirm(type), using: prior) }
        #expect(try s.review.recorded == nil)
    }

    @Test func evenIdenticalRereadRejectsAnOlderSheetAndASecondHouseholdOrDeletionBlocksTheWrite() throws {
        let s = try SetUp(local: false)
        let original = try s.review
        let other = try SetUp(local: false)
        #expect(throws: MoveInputError.reference) { try other.write(.valuation(.releasedValue), using: original) }
        let revision = try s.repeatExtraction()
        let after = try s.review
        let d = original.document
        // The identical terms now travel with a distinct price-review revision.
        // Check every other field and also prove which sheet is stale.
        let sameContents = DocumentProjection(
            id: d.id, householdId: d.householdId, moveId: d.moveId, sha256: d.sha256, pageCount: d.pageCount,
            byteCount: d.byteCount, channel: d.channel, receivedAt: d.receivedAt, kind: d.kind,
            classificationConfidence: d.classificationConfidence, quoteExtraction: d.quoteExtraction,
            confirmedFacts: d.confirmedFacts, inventoryRowsChecked: d.inventoryRowsChecked, figureAudit: d.figureAudit,
            figureHistory: after.document.figureHistory, vendorRegistration: d.vendorRegistration,
            analysis: d.analysis, messages: d.messages)
        #expect(d.figureHistory.reading == original.readingID)
        #expect(after.document.figureHistory.reading == revision && revision != original.readingID)
        #expect(after.document == sameContents)
        #expect(throws: MoveInputError.reference) { try s.write(.valuation(.fullValue), using: original) }
        let deletion = try DocumentCommands.deleteDocument(
            householdId: s.move.householdID, documentId: s.id, context: s.move.command())
        try s.store.append([deletion])
        #expect(throws: MoveInputError.reference) { try s.write(.valuation(.fullValue), using: after) }
        try s.store.append([s.reading])
        #expect(try s.store.document(id: s.id) == nil)
        #expect(try s.events.map(\.id) == [deletion.id])
    }
}
