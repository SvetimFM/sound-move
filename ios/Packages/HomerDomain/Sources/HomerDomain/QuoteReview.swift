import Foundation
import HomerContracts

public enum QuoteEdit: Sendable, Equatable {
    case schedule(QuoteScheduleEdit)
    case valuation(ValuationType)
    /// Nil records an explicit decision to leave a number or line out.
    case figure(path: String, value: String?)
    case checkPriceLines
    case confirm(Proposal.Candidate)
    case correct(Proposal.Candidate, String)
}

/// Snapshot of the reading the person actually saw. A retry can leave
/// unused proposals on this phone. Another device may have no proposal.
public struct QuoteReview: Sendable, Equatable {
    public let document: DocumentProjection
    public let proposal: Proposal?
    public let readingID: UUID
    private let eventIDs: Set<UUID>

    public init(document: DocumentProjection, readings: [EventEnvelope], proposal: Proposal?) throws {
        guard document.kind == .quote, let facts = document.quoteExtraction,
            readings.allSatisfy({
                $0.householdId == document.householdId && $0.streamId == document.id && $0.streamType == .document
            }),
            let reading = EventOrder.sorted(readings).last(where: { event in
                if case .quoteExtracted = event.event { return true }
                return false
            }), case .quoteExtracted(let result) = reading.event, result.documentId == document.id,
            result.extraction == facts
        else { throw MoveInputError.reference }
        self.document = document
        readingID = reading.id
        eventIDs = Set(readings.map(\.id))
        // Device time is not a revision identifier. Require the original
        // proposal and run referenced by this extraction, or omit the hint.
        if let suggestion = proposal,
            suggestion.id == reading.proposalId, suggestion.task == "extract_quote",
            suggestion.documentId == document.id, suggestion.householdId == document.householdId,
            suggestion.moveId == document.moveId, [.pending, .committed, .edited].contains(suggestion.status),
            reading.provenance.contains(where: { p in
                p.extractor.kind == .model && p.extractor.runId == suggestion.runId
                    && p.extractor.task == suggestion.task && p.extractor.model == suggestion.model
            })
        {
            self.proposal = suggestion
        } else {
            self.proposal = nil
        }
    }

    public var recorded: ValuationType? {
        document.confirmedFacts["valuation"].map { ValuationType(rawValue: $0) }.map { selection in
            switch selection {
            case .releasedValue, .fullValue, .other: selection
            default: .unknown
            }
        }
    }

    public var proposed: ValuationType? {
        let original = document.quoteExtraction?.valuation.value ?? .unknown
        let local = proposal?.candidates.first { $0.factPath == "valuation" }?.displayValue
        let value = local.map { ValuationType(rawValue: $0) } ?? original
        switch value {
        case .releasedValue, .fullValue, .other: return value
        default: return nil
        }
    }

    /// Record what the text says. This never chooses a service, edits a
    /// booked agreement, accepts a waiver or purports to sign anything.
    public func event(_ edit: QuoteEdit, context: CommandContext) throws -> EventEnvelope {
        let h = document.householdId
        let id = document.id
        if case .schedule(let changes) = edit { return try scheduleEvent(changes, context: context) }
        if case .checkPriceLines = edit { return try checkListEvent(context: context) }
        if case .figure(let path, let value) = edit {
            guard let row = figures.figure(path) else { throw MoveInputError.reference }
            return try figureEvent(row, value: value, context: context)
        }
        if case .valuation(let selected) = edit {
            switch selected {
            case .releasedValue, .fullValue, .other, .unknown: break
            default: throw MoveInputError.invalid
            }
            guard document.confirmedFacts["valuation"] != selected.rawValue else { throw MoveInputError.invalid }
            let (human, input) = EventEnvelopeBuilder.userActionProvenance(context: context)
            let source = Provenance(
                source: .init(kind: .document, id: id.uuidString, locator: nil),
                extractor: .init(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil)
            let before = document.confirmedFacts["valuation"] ?? proposed?.rawValue
            let event: HomerEvent
            if selected != .unknown && before == selected.rawValue {
                event = .quoteFactConfirmed(
                    .init(type: "quote.fact_confirmed", documentId: id, factPath: "valuation", value: selected.rawValue)
                )
            } else {
                event = .quoteFactCorrected(
                    .init(
                        type: "quote.fact_corrected", documentId: id, factPath: "valuation", value: selected.rawValue,
                        previousValue: before))
            }
            // A local suggestion is additional evidence, never the source
            // of the person's decision. No synthetic model on another phone.
            let model: [Provenance]
            if let p = proposal, p.candidates.contains(where: { $0.factPath == "valuation" }) {
                model = [
                    .init(
                        source: source.source,
                        extractor: .init(
                            kind: .model, task: p.task, taskVersion: nil,
                            model: p.model, promptVersion: nil, runId: p.runId), confidence: nil)
                ]
            } else {
                model = []
            }
            return try EventEnvelopeBuilder.makeEnvelope(
                index: 0, householdId: h, streamType: .document,
                streamId: id, event: event, actor: human, provenance: input + [source] + model,
                proposalId: model.isEmpty ? nil : proposal?.id, context: context)
        }
        guard let proposal else { throw MoveInputError.reference }
        func verify(_ candidate: Proposal.Candidate) throws {
            guard candidate.factPath != "valuation", QuoteStop(rawValue: candidate.factPath) == nil,
                !candidate.verified, proposal.candidates.contains(candidate)
            else { throw MoveInputError.reference }
        }
        switch edit {
        case .confirm(let candidate):
            try verify(candidate)
            if CommitPolicy.isFigure(candidate.factPath) {
                guard let row = figures.row(for: candidate), row.canConfirm else { throw MoveInputError.reference }
                return try figureEvent(row, value: candidate.displayValue, context: context)
            }
            return try DocumentCommands.confirmQuoteFact(
                householdId: h, documentId: id, candidate: candidate,
                task: proposal.task, model: proposal.model, runId: proposal.runId, context: context)
        case .correct(let candidate, let text):
            try verify(candidate)
            let key = candidate.factPath
            if CommitPolicy.isFigure(key) {
                guard let row = figures.row(for: candidate) else { throw MoveInputError.reference }
                return try figureEvent(
                    row, value: text == CommitPolicy.lineItemExcludedValue ? nil : text, context: context)
            }
            guard let value = CommitPolicy.normalizedCorrection(factPath: key, input: text) else {
                throw MoveInputError.invalid
            }
            return try DocumentCommands.correctQuoteFact(
                householdId: h, documentId: id, factPath: key, correctedValue: value,
                previousValue: document.confirmedFacts[key] ?? candidate.displayValue, task: proposal.task,
                model: proposal.model,
                runId: proposal.runId, context: context)
        case .schedule, .valuation, .figure, .checkPriceLines: throw MoveInputError.invalid
        }
    }
}

/// The editable preview can remain open during a sync. Rebuild its basis
/// before committing a draft or handing the person's text to a composer.
public struct QuoteLetter: Sendable, Equatable {
    public let documentID: UUID
    public let moveID: UUID
    public let content: MessageDraftContent
    private let householdID: UUID
    private let readingID: UUID
    private let source: QuoteDraftSource
    private let assessment: QuoteAnalysis
    private let inventory: Set<UUID>
    private let registry: VendorRegistration?

    public init(_ review: QuoteReview, board: MoveBoard, household: HouseholdProjection, now: Date) throws {
        let doc = review.document
        guard doc.householdId == household.id, let origin = board.origin, let destination = board.destination,
            let current = board.currentQuote(doc.id, now: now), current.document == doc
        else { throw MoveInputError.reference }
        documentID = doc.id
        moveID = doc.moveId
        householdID = household.id
        readingID = review.readingID
        source = QuoteDraftSource(doc)
        assessment = current.analysis
        inventory = current.inventoryIDs
        registry = doc.vendorRegistration
        content = MessageDraftBuilder.draft(
            extraction: current.effective, flags: current.flags, checkNotes: current.notes,
            move: board.plannedMove, originAddress: origin.address, destinationAddress: destination.address,
            household: household, documentReceivedAt: doc.receivedAt)
    }

    public func draft(keeping selected: Set<String>, text: String, context: CommandContext) throws -> EventEnvelope {
        guard selected.isSubset(of: Set(content.questions.map(\.id))),
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw MoveInputError.invalid }
        guard ClassERedaction.canShareDraft(text), ClassERedaction.canShareDraft(content.finalizedSubject)
        else { throw MoveInputError.access }
        let committed = content.committedBody(selectedQuestionIds: selected, editedText: text)
        return try DocumentCommands.draftMessage(
            householdId: householdID, documentId: documentID, moveId: moveID,
            vendorName: content.vendorName, subject: content.finalizedSubject, body: committed.body,
            questionIds: selected.sorted(),
            recipientEmail: content.recipientEmail, userEdited: committed.userEdited, context: context)
    }
}
