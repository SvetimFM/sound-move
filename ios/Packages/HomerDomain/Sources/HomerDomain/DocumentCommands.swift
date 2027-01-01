import Foundation
import HomerContracts

/// The commands Phase 1b-iOS adds: ingesting a document, committing what `classify_document` and
/// `extract_quote` produced (through `CommitPolicy`), the user's review decisions, and cost/
/// latency bookkeeping. Unlike every command in `Commands.swift`, several of these are
/// AI-sourced: `actor = ai` with `model`-kind provenance, built through `EventEnvelopeBuilder`
/// directly rather than `Commands`'s private (user/human-only) helper.
public enum DocumentCommands {
    /// Records that a document was ingested - the share extension's App Group inbox or an
    /// in-app file import. A direct user action (the user chose to share or import this file),
    /// so this uses the same user/human provenance every `Commands.swift` command does.
    public static func recordDocumentReceived(
        householdId: UUID,
        moveId: UUID,
        sha256: String,
        pageCount: Int,
        byteCount: Int,
        channel: DocumentReceivedChannel,
        receivedAt: Date,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let documentId = DeterministicID.derive(from: context.commandId, index: 0)
        let event = DocumentReceived(
            type: "document.received",
            documentId: documentId,
            moveId: moveId,
            sha256: sha256,
            pageCount: pageCount,
            byteCount: byteCount,
            channel: channel,
            receivedAt: receivedAt,
        )
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: householdId, streamType: .document, streamId: documentId,
            event: .documentReceived(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Deletes a document (docs/briefs/testflight-document-sync-and-household-setup.md): a single
    /// content-free `subject.deleted` tombstone on the document's own stream, direct user
    /// provenance like every other command in this file keyed on a user action. Unlike
    /// `Commands.deleteCapture`, there is no paired `*.deleted` event first - this one event is
    /// the whole command. Fix round 1 (M2, security review): the caller
    /// (`HouseholdSyncer.deleteDocument`, via `HouseholdStore.append`'s own reaction to seeing
    /// this tombstone) purges every *other* event already on the document's stream, its blob, its
    /// Proposals and its attempt row - the full privacy-deletion exception to "the log is
    /// append-only" (CLAUDE.md invariant 3), not merely the blob. An earlier version of this
    /// comment said the event history stayed; that was reverted (`docs/architecture/domain-
    /// model.md`'s own "Privacy deletion" section) once review found classification, extraction
    /// and review events all carry verbatim document content.
    public static func deleteDocument(
        householdId: UUID,
        documentId: UUID,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let event = SubjectDeleted(type: "subject.deleted", subjectType: .document, subjectId: documentId)
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .subjectDeleted(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// AI-sourced provenance for a fact this device re-verified from a gateway task's output:
    /// the document is the source, the task/model/run is the extractor.
    private static func modelProvenance(documentId: UUID, task: String, taskVersion: String?, model: String, runId: UUID, confidence: Double?) -> [Provenance] {
        [
            Provenance(
                source: SourceRef(kind: .document, id: documentId.uuidString, locator: nil),
                extractor: Extractor(kind: .model, task: task, taskVersion: taskVersion, model: model, promptVersion: nil, runId: runId),
                confidence: confidence,
            )
        ]
    }

    /// Commits `classify_document`'s output if `CommitPolicy` decided to auto-commit it. Returns
    /// `nil` when the decision was `needs_review` (confidence below threshold) - there is nothing
    /// to commit yet.
    public static func commitClassification(
        householdId: UUID,
        documentId: UUID,
        decision: CommitPolicy.ClassificationDecision,
        proposalId: UUID,
        task: String,
        taskVersion: String?,
        model: String,
        runId: UUID,
        context: CommandContext,
    ) throws -> EventEnvelope? {
        guard let event = decision.event else { return nil }
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .documentClassified(event),
            actor: Actor(kind: .ai, id: nil, displayName: nil),
            provenance: modelProvenance(documentId: documentId, task: task, taskVersion: taskVersion, model: model, runId: runId, confidence: event.confidence),
            proposalId: proposalId, context: context,
        )
    }

    /// Commits `extract_quote`'s re-verified output (verified facts only; see `CommitPolicy`).
    /// Always produces an event, even if every fact needed review - there is no reliable single
    /// confidence number for the whole extraction (unlike classification), so the envelope's
    /// provenance carries `confidence: nil`; per-fact grounding is each `Sourced*` field's own
    /// `span`, not a number here.
    public static func commitQuoteExtraction(
        householdId: UUID,
        documentId: UUID,
        decision: CommitPolicy.QuoteExtractionDecision,
        proposalId: UUID,
        task: String,
        taskVersion: String?,
        model: String,
        runId: UUID,
        context: CommandContext,
    ) throws -> EventEnvelope {
        var provenance = modelProvenance(
            documentId: documentId, task: task, taskVersion: taskVersion, model: model, runId: runId, confidence: nil)
        if let figures = decision.figures, task == "extract_quote" {
            provenance.append(figures.provenance(for: documentId, run: runId))
        }
        if let review = decision.pageReview, let count = decision.inventoryRowsChecked,
            (0...500).contains(count), task == "extract_quote"
        {
            provenance.append(InventoryEvidence.marker(document: documentId, count: count, run: runId, review: review))
        }
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .quoteExtracted(decision.event),
            actor: Actor(kind: .ai, id: nil, displayName: nil),
            provenance: provenance,
            proposalId: proposalId, context: context,
        )
    }

    /// Deliverable 2 ("low-confidence classification"): the user answered "What is this
    /// document?" directly, because `classify_document` either returned low confidence or a kind
    /// this phase doesn't process. Reuses `DocumentClassified` - the same event a confident
    /// `classify_document` call commits - since only the envelope's provenance actually differs:
    /// `actor: user`, `extractor: human`, `source: userInput`, and `confidence: 1.0` (the user's
    /// own say-so, not a model's estimate - still within `DocumentClassified.confidence`'s
    /// `0...1` range, so no schema change is needed). Idempotency (never committing a second
    /// answer once the user has already given one) is the caller's job, the same as every other
    /// user-sourced command here.
    public static func recordUserClassification(householdId: UUID, documentId: UUID, kind: DocumentKind, context: CommandContext) throws -> EventEnvelope {
        let event = DocumentClassified(type: "document.classified", documentId: documentId, kind: kind, confidence: 1.0)
        let provenance = [
            Provenance(
                source: SourceRef(kind: .userInput, id: context.commandId.uuidString, locator: nil),
                extractor: Extractor(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ]
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .documentClassified(event), actor: Actor(kind: .user, id: nil, displayName: nil),
            provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// The user confirmed a review item's model-suggested value as-is. Provenance carries both:
    /// the model's original suggestion, and the user's confirmation of it (docs/briefs/
    /// phase-1b-ios-quote-flow.md: "provenance: user input plus the model's suggestion").
    public static func confirmQuoteFact(
        householdId: UUID,
        documentId: UUID,
        candidate: Proposal.Candidate,
        task: String,
        model: String,
        runId: UUID,
        context: CommandContext,
    ) throws -> EventEnvelope {
        guard QuoteStop(rawValue: candidate.factPath) == nil else { throw MoveInputError.invalid }
        var value = candidate.displayValue
        if CommitPolicy.isFigure(candidate.factPath) {
            guard let checked = CommitPolicy.normalizedCorrection(factPath: candidate.factPath, input: value),
                checked != CommitPolicy.lineItemExcludedValue
            else { throw MoveInputError.invalid }
            value = checked
        }
        let event = QuoteFactConfirmed(type: "quote.fact_confirmed", documentId: documentId, factPath: candidate.factPath, value: value)
        let provenance = modelProvenance(documentId: documentId, task: task, taskVersion: nil, model: model, runId: runId, confidence: nil)
            + userConfirmationProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .quoteFactConfirmed(event), actor: Actor(kind: .user, id: nil, displayName: nil),
            provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// The user corrected a review item (or added a fact the extraction missed - `previousValue`
    /// is `nil` for that case) to a different value than the model suggested.
    public static func correctQuoteFact(
        householdId: UUID,
        documentId: UUID,
        factPath: String,
        correctedValue: String,
        previousValue: String?,
        task: String,
        model: String,
        runId: UUID,
        context: CommandContext,
    ) throws -> EventEnvelope {
        guard QuoteStop(rawValue: factPath) == nil else { throw MoveInputError.invalid }
        var value = correctedValue
        var previous = previousValue
        if CommitPolicy.isFigure(factPath) {
            guard let checked = CommitPolicy.normalizedCorrection(factPath: factPath, input: value)
            else { throw MoveInputError.invalid }
            value = checked
            previous = previousValue.flatMap { ClassERedaction.redactClassE($0) == $0 ? $0 : nil }
        }
        let event = QuoteFactCorrected(type: "quote.fact_corrected", documentId: documentId, factPath: factPath, value: value, previousValue: previous)
        let provenance = modelProvenance(documentId: documentId, task: task, taskVersion: nil, model: model, runId: runId, confidence: nil)
            + userConfirmationProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .quoteFactCorrected(event), actor: Actor(kind: .user, id: nil, displayName: nil),
            provenance: provenance, proposalId: nil, context: context,
        )
    }

    private static func userConfirmationProvenance(context: CommandContext) -> [Provenance] {
        [
            Provenance(
                source: SourceRef(kind: .userInput, id: context.commandId.uuidString, locator: nil),
                extractor: Extractor(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ]
    }

    /// Commits a quote's vendor FMCSA registration (docs/briefs/phase-1d-wiring.md deliverable 1:
    /// "look it up once per vendor and commit vendor.verified with the VendorRegistration and
    /// external_api provenance"). `actor = system`: nothing a person typed or a model proposed -
    /// deterministic code looked this up from a public registry on the household's behalf, the
    /// same actor `DocumentCommands.recordTaskRun`/`ItemCommands.recordObservation` use for their
    /// own rule-produced facts.
    public static func commitVendorVerification(
        householdId: UUID, documentId: UUID, registration: VendorRegistration, context: CommandContext,
    ) throws -> EventEnvelope {
        let event = VendorVerified(type: "vendor.verified", documentId: documentId, registration: registration)
        let provenance = [
            Provenance(
                source: SourceRef(kind: .externalApi, id: registration.source.rawValue, locator: nil),
                extractor: Extractor(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ]
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .vendorVerified(event), actor: Actor(kind: .system, id: nil, displayName: nil),
            provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Legacy event builder for compatibility tests. Current clients keep
    /// a dated vendor.verified record and never write this as a quote fact.
    public static func resolveVendorRoleFromRegistry(
        householdId: UUID, documentId: UUID, role: VendorRole, context: CommandContext,
    ) throws -> EventEnvelope {
        let event = QuoteFactConfirmed(type: "quote.fact_confirmed", documentId: documentId, factPath: "vendor.role", value: role.rawValue)
        let provenance = [
            Provenance(
                source: SourceRef(kind: .externalApi, id: VendorRegistrationSource.fmcsaQcmobile.rawValue, locator: nil),
                extractor: Extractor(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ]
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .quoteFactConfirmed(event), actor: Actor(kind: .system, id: nil, displayName: nil),
            provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Commits `quote.analyzed` only when `analysis` differs from `previousAnalysis`
    /// (docs/briefs/phase-1d-wiring.md deliverable 2: "deterministic and idempotent") - returns
    /// `nil`, building nothing, when nothing changed. `derived` provenance: the analysis is
    /// computed from already-committed facts and events (the quote, its verified facts, the
    /// household's items, the vendor registration), not asserted by a person, model or external
    /// source of its own.
    public static func commitQuoteAnalysisIfChanged(
        householdId: UUID, documentId: UUID, analysis: QuoteAnalysis, previousAnalysis: QuoteAnalysis?,
        inventoryIDs: Set<UUID>? = nil, context: CommandContext,
    ) throws -> EventEnvelope? {
        guard analysis != previousAnalysis else { return nil }
        let event = QuoteAnalyzed(type: "quote.analyzed", documentId: documentId, analysis: analysis)
        let provenance = [
            Provenance(
                source: SourceRef(kind: .derived, id: "quote_analysis", locator: nil),
                extractor: Extractor(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ] + (inventoryIDs.map { [InventoryReferences.quote.source($0)] } ?? [])
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .quoteAnalyzed(event), actor: Actor(kind: .system, id: nil, displayName: nil),
            provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Drafts a "Questions to send this mover" email (docs/briefs/phase-2c-questions-to-send.md):
    /// a deterministic template over already-committed facts (`MessageDraftBuilder.draft`), never
    /// a model call - `derived`/`rule` provenance and `actor: system`, the same pairing
    /// `commitQuoteAnalysisIfChanged` uses for its own rule-derived event (the user's tap and
    /// which questions they kept ticked chose *when* this fires and *which* questions are in it;
    /// the draft's actual text is still deterministically derived, not something the user typed).
    /// `messageId` is a new id, derived the same way `recordDocumentReceived` derives
    /// `documentId`: from this command's own id, so a retried command produces the same id rather
    /// than a duplicate draft.
    public static func draftMessage(
        householdId: UUID, documentId: UUID, moveId: UUID, vendorName: String?, subject: String, body: String,
        questionIds: [String], recipientEmail: String?, userEdited: Bool, context: CommandContext,
    ) throws -> EventEnvelope {
        let messageId = DeterministicID.derive(from: context.commandId, index: 0)
        // The one choke point every caller goes through: class E never reaches the synced log, even
        // when the user typed it into the editable preview (review of PR #35).
        let event = MessageDrafted(
            type: "message.drafted", messageId: messageId, documentId: documentId, moveId: moveId, vendorName: vendorName,
            subject: ClassERedaction.redactClassE(subject), body: ClassERedaction.redactClassE(body), questionIds: questionIds,
            recipientEmail: recipientEmail, userEdited: userEdited,
        )
        let provenance = [
            Provenance(
                source: SourceRef(kind: .derived, id: "message_draft", locator: nil),
                extractor: Extractor(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ]
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: householdId, streamType: .document, streamId: documentId,
            event: .messageDrafted(event), actor: Actor(kind: .system, id: nil, displayName: nil),
            provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Records that a drafted message was actually sent (docs/briefs/phase-2c-questions-to-
    /// send.md: "committed only when the mail composer reports *sent*"). A direct user action -
    /// the user tapped Send and the mail composer confirmed it - so this uses the same user/human
    /// provenance every `Commands.swift` command does, like `recordDocumentReceived`.
    public static func recordMessageSent(
        householdId: UUID, documentId: UUID, messageId: UUID, sentAt: Date, context: CommandContext,
    ) throws -> EventEnvelope {
        let event = MessageSent(type: "message.sent", messageId: messageId, documentId: documentId, sentAt: sentAt)
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .document, streamId: documentId,
            event: .messageSent(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// One report per call on the move stream. Document checks record
    /// this on receipt. Live room reviews wait until the first confirmed
    /// item from that response (see docs/architecture/ai-layer.md).
    public static func recordTaskRun(
        householdId: UUID,
        moveId: UUID,
        documentId: UUID?,
        task: String,
        runId: UUID,
        attempts: [GatewayAttempt],
        context: CommandContext,
    ) throws -> EventEnvelope {
        let packing = task == "packing_guidance" || task == "plan_packing"
        if packing {
            guard documentId == nil, PackingReview.attempts(attempts,task:task) else {throw PackingPlanError.invalid}
        }
        let event = TaskRunRecorded(type: "task.run_recorded", moveId: moveId, documentId: documentId, task: task, runId: runId, attempts: attempts)
        let provenance = [
            Provenance(
                source: SourceRef(kind: .derived, id: runId.uuidString, locator: nil),
                extractor: Extractor(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                confidence: nil,
            )
        ]
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .move, streamId: moveId,
            event: .taskRunRecorded(event), actor: Actor(kind: .system, id: nil, displayName: nil),
            // The same approved packing request always has one usage event, even if retried with a new clock.
            provenance: provenance, proposalId: nil, context: packing ? context.retrying(runId) : context,
        )
    }
}
