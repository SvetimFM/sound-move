import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct EarlierPriceTests {
    typealias Example = QuoteFigureStorageTests.Example

    private func replay(_ original: EventEnvelope, as version: String, on example: Example) throws -> EventEnvelope {
        let from = try #require(original.provenance.first)
        let rule = try #require(original.provenance.first { $0.extractor.task == "quote_figures" })
        #expect(rule.extractor.taskVersion == "3")
        let source: SourceRef
        if version == "1" {
            let section = try #require(rule.source.locator?.section?.components(separatedBy: " · PDF ").first)
            source = .init(
                kind: .document, id: rule.source.id,
                locator: .init(
                    page: nil, section: section, quote: nil, charStart: nil, charEnd: nil, frameMs: nil,
                    boundingBox: nil))
        } else {
            source = rule.source
        }
        let prior = Provenance(
            source: source,
            extractor: .init(
                kind: .rule, task: "quote_figures",
                taskVersion: version, model: nil, promptVersion: nil, runId: rule.extractor.runId), confidence: nil)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: example.move.householdID,
            streamType: .document, streamId: example.id, event: original.event, actor: original.actor,
            provenance: [from, prior], proposalId: original.proposalId, context: example.move.command())
    }

    @Test func aDeviceWithOnlyTheEarlierEventCanReviewTheListAndKeepTheShipmentMeasures() throws {
        for version in ["1", "2"] {
            let example = try Example(HouseholdStore())
            let start = try example.events
            let now = try example.write(local: false, complete: true)
            #expect(try example.current().analysis.costRange?.low.amountCents == 485000)
            let earlier = try replay(now, as: version, on: example)
            let db = try HouseholdStore()
            try db.append(([earlier] + start).reversed())
            let review = try db.quoteReview(example.id)
            #expect(review.proposal == nil)
            #expect(review.document.figureAudit?.reading == earlier.id)
            #expect(review.figures.pageReviewNotice?.contains("earlier reading") == true)
            #expect(Set(review.figures.fields.filter(\.needsReview).map(\.id)) == ["total", "deposit"])
            #expect(review.figures.charges.count == 3 && review.figures.charges.allSatisfy { $0.needsReview })
            #expect(review.figures.charges.allSatisfy { $0.id.hasSuffix(earlier.id.uuidString) })
            let current = try example.current(db)
            #expect(current.analysis.costRange == nil)
            #expect(current.effective.extraction.estimatedWeightLb?.value == 4850)
            #expect(current.effective.extraction.estimatedVolumeCuFt?.value == 350)
            #expect(current.effective.extraction.deposit == nil && current.effective.extraction.total == nil)
            #expect(current.effective.extraction.lineItems.isEmpty)
            #expect(MoveTerms.from(review.document)?.total == nil)
            try example.edit(review, "total", "4850.01", on: db)
            try example.edit(db.quoteReview(example.id), "deposit", "0", on: db)
            for (index, text) in ["Moving service: $5000", "Credit: packing: -$300", "Fuel: $150.01"].enumerated() {
                try example.edit(db.quoteReview(example.id), review.figures.charges[index].id, text, on: db)
            }
            let complete = try db.quoteReview(example.id)
            #expect(complete.figures.pending.isEmpty && complete.figures.canCheckList)
            #expect(try example.current(db).effective.extraction.lineItems.isEmpty)
            try db.saveQuoteReview(complete, edit: .checkPriceLines, context: example.move.command())
            let replica = try HouseholdStore()
            try replica.append(db.allEnvelopes(householdId: example.move.householdID).reversed())
            let result = try example.current(replica)
            #expect(result.effective.extraction.total?.value.amountCents == 485001)
            #expect(result.effective.extraction.deposit?.value.amountCents == 0)
            #expect(result.effective.extraction.lineItems.map(\.amount.amountCents) == [500000, -30000, 15001])
            #expect(result.analysis.costRange?.low.amountCents == 485001)
            #expect(MoveTerms.from(result.document)?.total?.amountCents == 485001)
            let order = try replica.quoteReview(example.id)
            #expect(order.figures.charges.allSatisfy { $0.state == .recorded })
            #expect(order.figures.pageReviewNotice == nil)
        }
    }

    @Test func anOldCachedProjectionCannotAcquireTheNewPriceCheckOnRead() throws {
        let e = try Example(HouseholdStore())
        let now = try e.write(local: false, complete: true)
        var row = try DocumentRow(projection: e.review.document)
        #expect(row.toProjection()?.figures.figure("total")?.state == .checked)
        let bytes = try #require(row.quoteExtractionJSON)
        var json = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        var audit = try #require(json["figureAudit"] as? [String: Any])
        #expect(audit["priceVersion"] as? Int == 3)
        audit.removeValue(forKey: "priceVersion")
        json["figureAudit"] = audit
        row.quoteExtractionJSON = try JSONSerialization.data(withJSONObject: json)
        let older = try #require(row.toProjection())
        #expect(older.figureAudit?.review?.complete == true)
        #expect(older.figures.figure("total")?.state == .open)
        #expect(older.figures.figure("estimatedWeightLb")?.state == .checked)
        #expect(older.figures.charges.allSatisfy { $0.needsReview })
        #expect(MoveTerms.from(older)?.total == nil)
        for version in ["03", "4", "10", "0"] {
            try e.store.append([replay(now, as: version, on: e)])
            #expect(try e.review.document.figureAudit == nil)
            #expect(try e.current().effective.extraction.total == nil)
        }
    }
}
