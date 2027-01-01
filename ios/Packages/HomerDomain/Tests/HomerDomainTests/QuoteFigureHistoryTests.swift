import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuoteFigureHistoryTests {
    let household = UUID(), document = UUID(), move = UUID(), reading = UUID()
    private func state(_ versions: QuoteFigureHistory, withAudit: Bool = true) -> DocumentProjection {
        let raw = quoteNumbersFixture(total: quotePrice(485000, "Total: $4,850.00"))
        let marker = QuoteFigureAudit(reading: reading, lineCount: 0, pending: [], fields: [])
        return .init(
            id: document, householdId: household, moveId: move, sha256: String(repeating: "f", count: 64), pageCount: 1,
            byteCount: 1024, channel: .fileImport, receivedAt: Date(timeIntervalSince1970: 1_798_000_000), kind: .quote,
            classificationConfidence: 1, quoteExtraction: raw, confirmedFacts: versions.overlay([:]),
            figureAudit: withAudit ? marker : nil, figureHistory: versions)
    }
    private func edit(
        _ path: String = "total", _ value: String? = "4850", from basis: [UUID] = [], at version: UUID? = nil,
        on id: UUID? = nil,
        action: QuoteFigureReviewedOperation = .record
    ) -> QuoteFigureReviewed {
        .init(
            type: "quote.figure_reviewed", documentId: id ?? document, readingId: version ?? reading, factPath: path,
            operation: action, value: value, basisIds: basis)
    }
    private func event(
        _ entry: QuoteFigureReviewed, actor: ActorKind = .user, in home: UUID? = nil,
        stream: UUID? = nil, source: UUID? = nil
    ) throws -> EventEnvelope {
        let context = CommandContext(
            commandId: UUID(), deviceId: UUID(), hlc: HLC(millis: 1_799_000_000_000, counter: 0))
        let witness = Provenance(
            source: .init(kind: .document, id: (source ?? document).uuidString, locator: nil),
            extractor: .init(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
            confidence: nil)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: home ?? household, streamType: .document, streamId: stream ?? document,
            event: .quoteFigureReviewed(entry), actor: .init(kind: actor, id: nil, displayName: nil),
            provenance: [witness], proposalId: nil, context: context)
    }

    @Test func actorSourceAndStreamMustMatchTheDocument() throws {
        var history = QuoteFigureHistory()
        history.read(reading)
        let doc = state(history)
        let update = edit("total", "100")
        let bad = [
            try event(update, actor: .ai), try event(update, actor: .system), try event(update, in: UUID()),
            try event(update, stream: UUID()),
            try event(update, source: UUID()), try event(edit("total", "200", on: UUID())),
            try event(edit("total", "CAD 10")), try event(edit("total", "Door code 2202")),
            try event(edit("total", "100.9999")), try event(edit("total", "1", action: .omit)),
            try event(edit("lineItems", nil, action: .record)), try event(edit("total", nil, action: .checkList)),
            try event(edit("lineItems[0]@\(UUID().uuidString)", "Fuel: $800")),
            try event(edit("lineItems[+]", "Fuel: $800")),
        ]
        for e in bad {
            #expect(DocumentProjector.reduce(doc, applying: e) == doc)
        }
        let valid = try event(update)
        let applied = try #require(DocumentProjector.reduce(doc, applying: valid))
        #expect(applied.reviewedExtraction?.extraction.total?.value.amountCents == 10000)
        let unrelated = try event(edit("total", "800", at: UUID()))
        let deferred = try #require(DocumentProjector.reduce(applied, applying: unrelated))
        #expect(deferred.reviewedExtraction?.extraction.total == nil)
        #expect(deferred.figures.figure("total")?.needsReview == true)
        let linksAnotherField = try event(edit("deposit", "100", from: [valid.id]))
        let held = try #require(DocumentProjector.reduce(applied, applying: linksAnotherField))
        #expect(held.reviewedExtraction?.extraction.deposit == nil)
        #expect(held.reviewedExtraction?.extraction.total?.value.amountCents == 10000)
    }

    @Test func noSelfReferenceDuplicateWitnessOrCycleCanQualifyAnAnswer() {
        var history = QuoteFigureHistory()
        history.read(reading)
        let a = UUID()
        let b = UUID()
        #expect(history.apply(edit(from: [a]), id: a) == false)
        #expect(history.apply(edit(from: [a, a]), id: b) == false)
        #expect(history.apply(edit(from: Array(QuoteFigureHistory.sorted([a, b]).reversed())), id: UUID()) == false)
        #expect(history.apply(edit(from: [b]), id: a) == true)
        #expect(history.answer("total")?.waiting == true)
        #expect(history.apply(edit(from: [a]), id: b) == true)
        #expect(history.answer("total")?.waiting == true)
        #expect(state(history).reviewedExtraction?.extraction.total == nil)
    }
    @Test func earlierApprovalCannotClearAReceiptWithUnseenChanges() {
        var history = QuoteFigureHistory()
        history.read(reading)
        let key = QuoteFigureHistory.added(UUID(), reading)
        let initial = UUID()
        let later = UUID()
        #expect(history.apply(edit(key, "Crating: $120"), id: initial) == true)
        #expect(history.apply(edit("lineItems", nil, from: [initial], action: .checkList), id: UUID()) == true)
        #expect(state(history).figures.breakdownNote == nil)
        let ids = QuoteFigureHistory.sorted([initial, later])
        #expect(history.apply(edit("lineItems", nil, from: ids, action: .checkList), id: UUID()) == true)
        let partial = state(history).figures
        #expect(!partial.canCheckList && partial.resolved.isEmpty && partial.breakdownNote != nil)
        #expect(history.apply(edit(key, "Crating: $150", from: [initial]), id: later) == true)
        #expect(state(history).figures.resolved.first?.amount.amountCents == 15000)
    }

    @Test func twoWritersAtTheLimitCanStillLeaveOutAnExtra() throws {
        var history = QuoteFigureHistory()
        history.read(reading)
        var key = ""
        var last = UUID()
        for n in 1...500 {
            key = QuoteFigureHistory.added(UUID(), reading)
            last = UUID()
            guard history.apply(edit(key, "Service \(n): $1.00"), id: last) else {
                Issue.record("Row \(n)")
                return
            }
        }
        let full = state(history).figures
        #expect(full.addition == nil && full.resolved.count == 500 && full.breakdownNote == nil)
        let extra = QuoteFigureHistory.added(UUID(), reading)
        #expect(history.apply(edit(extra, "Service 501: $1.00"), id: UUID()) == true)
        let overflow = state(history).figures
        #expect(overflow.addition == nil && overflow.charges.count == 501)
        #expect(overflow.resolved.isEmpty && !overflow.canCheckList && overflow.breakdownNote != nil)
        #expect(history.apply(edit(key, nil, from: [last], action: .omit), id: UUID()) == true)
        #expect(state(history).figures.resolved.count == 500)
    }
    @Test func emptyListAcceptsAChargeAndItsAmountSurvivesACompleteReread() {
        var history = QuoteFigureHistory()
        history.read(reading)
        let doc = state(history)
        #expect(doc.figures.charges.isEmpty && doc.figures.addition?.isCharge == true)
        let extra = QuoteFigureHistory.added(UUID(), reading)
        #expect(history.apply(edit(extra, "Crating: $45"), id: UUID()) == true)
        let result = state(history)
        #expect(result.reviewedExtraction?.extraction.lineItems.first?.amount.amountCents == 4500)
        history.read(UUID())
        let line = quoteCharge("Crating", 4500, "Crating: $45")
        #expect(history.priorDifferences(from: [line]).isEmpty)
        #expect(history.priorDifferences(from: []).count == 1)
        #expect(history.priorDifferences(from: [quoteCharge("Other", 4500, "Other: $45")]).count == 1)
    }
}
