import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct QuoteScheduleRehearsal {
    let household = UUID(), doc = UUID(), move = UUID(), run = UUID(), proposal = UUID()
    func command(_ n: Int = 0) -> CommandContext {
        .init(commandId: UUID(), deviceId: UUID(), hlc: .init(millis: 1_799_000_000_000 + Int64(n), counter: 0))
    }
    var pages: [Int: String] {
        Dictionary(
            uniqueKeysWithValues: SpanNormalization.splitPages(bindingQuoteSourceText).map { ($0.page, $0.text) })
    }
    func support(_ images: [Int: String]?) throws -> CommitPolicy.QuoteExtractionDecision {
        CommitPolicy.decideQuoteExtraction(
            documentId: doc, extraction: try loadBindingQuoteExtraction(), sourceText: bindingQuoteSourceText,
            ocrPageText: images)
    }
    func reading(_ images: [Int: String]?, _ time: Int = 0) throws -> EventEnvelope {
        try DocumentCommands.commitQuoteExtraction(
            householdId: household, documentId: doc, decision: support(images), proposalId: proposal,
            task: "extract_quote", taskVersion: "8", model: "practice", runId: run, context: command(time))
    }
    func document(_ facts: [String: String] = [:], pages: Int = 4) -> DocumentProjection {
        .init(
            id: doc, householdId: household, moveId: move, sha256: String(repeating: "b", count: 64),
            pageCount: pages, byteCount: 3000, channel: .fileImport,
            receivedAt: Date(timeIntervalSince1970: 1_798_000_000), kind: .quote,
            classificationConfidence: 1, quoteExtraction: nil, confirmedFacts: facts)
    }
    func state(_ readings: [EventEnvelope], after: DocumentProjection? = nil) throws -> DocumentProjection {
        try #require(
            EventOrder.sorted(readings).reduce(after ?? document() as DocumentProjection?) {
                DocumentProjector.reduce($0, applying: $1)
            })
    }
    func adjusted(_ event: EventEnvelope, sources: [Provenance], actor: ActorKind = .ai) throws -> EventEnvelope {
        try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: household, streamType: .document, streamId: doc, event: event.event,
            actor: .init(kind: actor, id: nil, displayName: nil), provenance: sources, proposalId: proposal,
            context: command())
    }
}

@Suite struct QuoteScheduleAuditTests {
    private let practice = QuoteScheduleRehearsal()
    @Test func noTextOnlyDecisionMayWriteAnAppointment() throws {
        let draft = try practice.support(nil)
        #expect(draft.event.extraction.pickupWindow == nil && draft.event.extraction.deliveryWindow == nil)
        #expect(draft.reviewItems.filter { $0.factPath.hasSuffix("Window") }.count == 2)
        #expect(draft.event.extraction.total?.value.amountCents == 245000)
        #expect(draft.figures == nil)
        let reading = try practice.reading(nil)
        let reopened = try practice.state([reading])
        #expect(reopened.quoteSchedule.rows.allSatisfy { $0.state == .absent })
        #expect(MoveTerms.from(reopened)?.pickup == nil && MoveTerms.from(reopened)?.delivery == nil)
    }
    @Test func oneSetOfDecisionsDrivesTheCardAndDraft() throws {
        let s = practice
        let event = try s.reading(s.pages)
        let document = try s.state([event])
        let original = try loadBindingQuoteExtraction()
        let proof = try #require(document.figureAudit)
        #expect(
            proof.reading == event.id && proof.schedule?.pickup == .supported && proof.schedule?.delivery == .supported)
        #expect(event.provenance.count == 3 && event.provenance[1].extractor.taskVersion == "4")
        let terms = try #require(MoveTerms.from(document))
        #expect(terms.pickup == original.pickupWindow?.value && terms.delivery == original.deliveryWindow?.value)
        #expect(terms.total?.amountCents == 245000 && InventoryEvidence(document).rows.count == 1)
        #expect(
            document.quoteSchedule.rows.allSatisfy {
                $0.state == .supported && !$0.needsReview && $0.source?.page == 2 && $0.label.contains("2026")
            })
        #expect(
            document.reviewedExtraction?.verifiedFactPaths.isSuperset(of: ["pickupWindow", "deliveryWindow"]) == true)
        let encoded = try HomerJSON.encoder.encode(proof)
        #expect(try HomerJSON.decoder.decode(QuoteFigureAudit.self, from: encoded) == proof)
        let record = String(decoding: encoded, as: UTF8.self)
        for text in ["Nov", "2026", "2450", "Smith", "Movers"] { #expect(!record.contains(text)) }
    }

    @Test func anotherPageCanVetoOnlyPickupAndAnotherCopyCanTellWhyItIsBlank() throws {
        let s = practice
        var pages = s.pages
        pages[4] = "Pickup moved to March 2. Gate code 479055."
        let event = try s.reading(pages)
        let document = try s.state([event])
        let terms = try #require(MoveTerms.from(document))
        let review = try QuoteReview(document: document, readings: [event], proposal: nil)
        #expect(
            document.figureAudit?.schedule?.pickup == .held && document.figureAudit?.schedule?.delivery == .supported)
        #expect(review.schedule.pickup.needsReview && review.schedule.pickup.source == nil)
        #expect(!review.schedule.delivery.needsReview && terms.pickup == nil && terms.delivery != nil)
        #expect(document.reviewedExtraction?.verifiedFactPaths.contains("pickupWindow") == false)
        let record = String(decoding: try HomerJSON.encoder.encode(event), as: UTF8.self)
        for word in ["479055", "March", "2026-11-03", "2026-11-05"] { #expect(!record.contains(word)) }
        pages[4] = nil
        let partial = try s.state([s.reading(pages)])
        #expect(partial.figureAudit?.review?.complete == false)
        #expect(partial.quoteSchedule.rows.allSatisfy { $0.state == .held && $0.checked == nil })
    }

    @Test func earlierPriceReceiptsAndTextChangesAreReadableButCannotSetDates() throws {
        let s = practice
        let event = try s.reading(s.pages)
        let doc = try s.state([event])
        let audit = try #require(doc.figureAudit)
        let model = try #require(event.provenance.first)
        let complete = try #require(audit.review)
        for version in 0...3 {
            var sources = [model]
            if version > 0 {
                sources.append(
                    QuoteFigureAudit.marker(
                        document: s.doc, run: s.run, count: audit.lineCount, lines: audit.pending, fields: audit.fields,
                        review: version == 1 ? nil : complete, prior: version == 2))
            }
            let earlier = try s.state([s.adjusted(event, sources: sources)])
            #expect(earlier.quoteExtraction?.pickupWindow != nil)
            #expect(
                earlier.quoteSchedule.rows.allSatisfy {
                    $0.state == .earlierReading && $0.source?.page == 2 && $0.checked == nil
                })
            #expect(earlier.reviewedExtraction?.verifiedFactPaths.contains("deliveryWindow") == false)
            #expect(MoveTerms.from(earlier)?.pickup == nil && MoveTerms.from(earlier)?.delivery == nil)
            if version == 3 {
                #expect(MoveTerms.from(earlier)?.total?.amountCents == 245000)
                let legacy = try #require(earlier.figureAudit)
                let json = try HomerJSON.encoder.encode(legacy)
                #expect(!String(decoding: json, as: UTF8.self).contains("schedule"))
                #expect(try HomerJSON.decoder.decode(QuoteFigureAudit.self, from: json).schedule == nil)
            }
        }
        let edited = try s.state(
            [event], after: s.document(["deliveryWindow": "Friday rather than the printed window"]))
        #expect(edited.quoteSchedule.delivery.state == .earlierEdit)
        #expect(edited.reviewedExtraction?.verifiedFactPaths.contains("deliveryWindow") == false)
        #expect(MoveTerms.from(edited)?.pickup != nil && MoveTerms.from(edited)?.delivery == nil)
        #expect(CommitPolicy.normalizedCorrection(factPath: "deliveryWindow", input: "Friday") == nil)
        #expect(throws: MoveInputError.invalid) {
            try DocumentCommands.correctQuoteFact(
                householdId: s.household, documentId: s.doc, factPath: "deliveryWindow",
                correctedValue: "Friday", previousValue: nil, task: "extract_quote", model: "practice", runId: s.run,
                context: s.command(2))
        }
    }

    @Test func substitutionsAreHeldAndTheProofDoesNotSurviveANewReading() throws {
        let s = practice
        let event = try s.reading(s.pages)
        let current = try s.state([event])
        let proof = try #require(current.figureAudit)
        let source = try #require(event.provenance.first)
        let original = event.provenance[1]
        let partial = QuotePageReview(count: 4, complete: false)
        func marker(_ file: UUID, _ run: UUID, _ review: QuotePageReview?, _ outcome: QuoteScheduleAudit? = nil)
            -> Provenance
        {
            QuoteFigureAudit.marker(
                document: file, run: run, count: proof.lineCount, lines: proof.pending,
                fields: proof.fields, review: review, schedule: outcome ?? proof.schedule)
        }
        for wrong in [
            marker(UUID(), s.run, proof.review), marker(s.doc, UUID(), proof.review),
            marker(s.doc, s.run, partial), marker(s.doc, s.run, nil),
            marker(s.doc, s.run, proof.review, .init("Windows held supported")),
            marker(s.doc, s.run, proof.review, .init("Windows absent supported")),
        ] {
            let doc = try s.state([s.adjusted(event, sources: [source, wrong])])
            #expect(doc.quoteSchedule.rows.allSatisfy { $0.needsReview })
            #expect(MoveTerms.from(doc)?.pickup == nil && MoveTerms.from(doc)?.delivery == nil)
        }
        let wrongActor = try s.state([s.adjusted(event, sources: [source, original], actor: .system)])
        #expect(wrongActor.quoteSchedule.rows.allSatisfy { $0.needsReview })
        let wrongPages = try s.state([event], after: s.document(pages: 3))
        #expect(wrongPages.quoteSchedule.rows.allSatisfy { $0.needsReview })
        let next = try s.reading(nil, 2)
        let changed = try s.state([next, event])
        #expect(changed.figureAudit == nil && MoveTerms.from(changed)?.delivery == nil)
        #expect(proof.checkedSchedule(for: changed) == nil)
        for invalid in [
            "Windows absent absent", "Windows", "Windows supported supported ", "window supported supported",
            "Windows cancelled supported",
        ] {
            #expect(QuoteScheduleAudit(invalid) == nil)
        }
    }
}
