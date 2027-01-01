import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuoteStopReplayTests {
    let s = QuoteScheduleRehearsal()
    private func day(_ n: Int) -> DateWindow {
        let at = CalendarDate(year: 2028, month: 3, day: n)
        return .init(earliestOn: at, latestOn: at, flexibility: .exact)
    }
    private func entry(_ dayNumber: Int, page: Int? = nil, basis: [UUID] = []) -> QuoteStopDecision {
        .init(operation: .record, window: day(dayNumber), page: page, basisIds: basis)
    }
    private func update(
        _ original: EventEnvelope, _ pickup: QuoteStopDecision?, _ delivery: QuoteStopDecision?, id: UUID? = nil
    ) -> QuoteScheduleReviewed {
        .init(
            type: "quote.schedule_reviewed", documentId: s.doc, readingId: id ?? original.id, pickup: pickup,
            delivery: delivery)
    }
    private func event(
        _ payload: QuoteScheduleReviewed, context: CommandContext? = nil, actor: ActorKind = .user,
        file: UUID? = nil, household: UUID? = nil, witness: UUID? = nil, proposal: UUID? = nil, extra: Bool = false,
        input: CommandContext? = nil
    ) throws -> EventEnvelope {
        let context = context ?? s.command(1)
        let (_, action) = EventEnvelopeBuilder.userActionProvenance(context: input ?? context)
        let proof = QuoteSchedule.humanSource(witness ?? s.doc)
        // Replay must also handle inputs that did not pass through this
        // version's command builder.
        return EventEnvelope(
            id: DeterministicID.derive(from: context.commandId, index: 0),
            householdId: household ?? s.household, streamType: .document, streamId: file ?? s.doc,
            hlc: context.nextHLC().stringValue, deviceId: context.deviceId, event: .quoteScheduleReviewed(payload),
            schemaVersion: 1,
            actor: .init(kind: actor, id: nil, displayName: nil),
            provenance: action + (extra ? [proof, proof] : [proof]), proposalId: proposal,
            causationId: context.commandId, correlationId: context.commandId, occurredAt: context.occurredAt,
            recordedAt: nil)
    }

    @Test func unrelatedStreamsAndActorsCannotMakeACalendarEntry() throws {
        let original = try s.reading(s.pages)
        let doc = try s.state([original])
        let valid = update(original, entry(2), entry(3))
        let accepted = try event(valid)
        #expect(DocumentProjector.reduce(doc, applying: accepted)?.quoteSchedule.pickup.checked?.value == day(2))
        for wrong in [
            try event(valid, file: UUID()), try event(valid, witness: UUID()), try event(valid, household: UUID()),
            try event(valid, actor: .ai), try event(valid, actor: .system), try event(valid, proposal: UUID()),
            try event(valid, extra: true), try event(valid, input: s.command(2)),
        ] {
            #expect(DocumentProjector.reduce(doc, applying: wrong) == doc)
        }
        let superseded = try event(update(original, entry(2), nil, id: UUID()))
        let later = try #require(DocumentProjector.reduce(doc, applying: superseded))
        #expect(later.quoteSchedule.pickup.state == .waiting)
        #expect(MoveTerms.from(later)?.pickup == nil)
    }

    @Test func anInvalidPartCannotChangeTheOtherStop() throws {
        let original = try s.reading(s.pages)
        let doc = try s.state([original])
        let id = UUID()
        let sorted = QuoteFigureHistory.sorted([UUID(), UUID()])
        var rows: [QuoteStopDecision] = [
            entry(1), entry(31, page: 5), entry(0), entry(3, basis: [id, id]),
            entry(3, basis: Array(sorted.reversed())),
            entry(3, basis: [original.id]), .init(operation: .record, window: nil, page: nil, basisIds: []),
            .init(operation: .omit, window: nil, page: 1, basisIds: []),
            .init(operation: .omit, window: day(3), page: nil, basisIds: []),
            .init(operation: .unrecognized("choose"), window: day(4), page: nil, basisIds: []),
        ]
        let context = s.command(2)
        let same = try event(update(original, entry(2), entry(3)), context: context)
        rows.append(entry(3, basis: [same.id]))
        for wrong in rows {
            let malformed = try event(update(original, entry(2), wrong), context: context)
            #expect(DocumentProjector.reduce(doc, applying: malformed) == doc)
        }
        let noOp = try event(update(original, nil, nil))
        #expect(DocumentProjector.reduce(doc, applying: noOp) == doc)
        let large = QuoteFigureHistory.sorted(Set((0...QuoteFigureHistory.maximumBasis).map { _ in UUID() }))
        #expect(entry(3, basis: Array(large.dropLast())).valid(pageCount: 1))
        #expect(!entry(3, basis: large).valid(pageCount: 1))
        #expect(entry(3, page: 1000).valid(pageCount: 1000))
        #expect(!entry(3, page: 1001).valid(pageCount: 1001))
    }

    @Test func aMissingParentOrCycleCannotBeClearedByAnUnrelatedEdit() throws {
        let source = try s.reading(s.pages)
        let id1 = UUID()
        let id2 = UUID()
        var h = QuoteScheduleHistory()
        #expect(h.apply(update(source, entry(3, basis: [id2]), nil), id: id1, pageCount: 4) == true)
        #expect(h.apply(update(source, entry(4, basis: [id1]), nil), id: id2, pageCount: 4) == true)
        #expect(h.apply(update(source, entry(5), entry(8)), id: UUID(), pageCount: 4) == true)
        #expect(h.resolve(.pickup, reading: source.id, known: [source.id], pageCount: 4)?.state == .waiting)
        #expect(h.resolve(.delivery, reading: source.id, known: [source.id], pageCount: 4)?.state == .recorded)
        var separate = QuoteScheduleHistory()
        #expect(separate.apply(update(source, entry(3, basis: [id2]), nil), id: id1, pageCount: 4) == true)
        #expect(separate.apply(update(source, nil, entry(4)), id: id2, pageCount: 4) == true)
        #expect(separate.resolve(.pickup, reading: source.id, known: [source.id], pageCount: 4)?.state == .waiting)
    }
}
