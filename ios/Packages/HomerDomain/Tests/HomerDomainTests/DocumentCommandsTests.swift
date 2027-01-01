import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private let deviceId = UUID()
private let fixedHLC = HLC(millis: 1_790_000_000_000, counter: 0)

private func context(commandId: UUID = UUID()) -> CommandContext {
    CommandContext(commandId: commandId, deviceId: deviceId, hlc: fixedHLC)
}

/// Fix round 1 item 5 ("idempotent import"): pins down the exact convention a caller that needs
/// to know the documentId *before* calling `recordDocumentReceived` (to name a blob file ahead of
/// committing the event - `AppEnvironment.ingestDocument`) must follow to actually get the same
/// id the command commits. This is a real regression test: `AppEnvironment` once pre-computed its
/// documentId as `DeterministicID.deriveFromSHA256(sha256, salt:)` alone, one derivation short of
/// what this command actually produces (`derive(from: commandId, index: 0)`, "slot 0" of the
/// command - `CommandContext`'s own doc comment) - every lookup by that wrong, pre-computed id
/// then failed (`store.document(id:)`, `documentBlobStore.decryptedData(documentId:)`), even
/// though the import had genuinely succeeded. A caller must derive the commandId from the
/// content hash, *then* apply `DeterministicID.derive(from:index:)` to that same commandId - not
/// stop at the first derivation.
@Test func theDocumentIdACallerMustPrecomputeIsDeriveFromCommandIdAtIndexZero() throws {
    let sha256 = String(repeating: "d", count: 64)
    let householdId = UUID()
    let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)
    let correctlyPrecomputedDocumentId = DeterministicID.derive(from: commandId, index: 0)

    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: UUID(), sha256: sha256, pageCount: 1, byteCount: 100,
        channel: .fileImport, receivedAt: Date(), context: context(commandId: commandId),
    )

    guard case .documentReceived(let payload) = envelope.event else {
        Issue.record("expected a documentReceived event")
        return
    }
    #expect(payload.documentId == correctlyPrecomputedDocumentId)
    #expect(envelope.streamId == correctlyPrecomputedDocumentId)

    // The bug this guards against: stopping at the first derivation produces a *different*,
    // wrong id that no lookup by the command's actual documentId will ever match.
    let theBuggyShortcut = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)
    #expect(theBuggyShortcut != payload.documentId)
}

@Test func recordDocumentReceivedProducesAUserSourcedEnvelopeOnItsOwnDocumentStream() throws {
    let householdId = UUID()
    let moveId = UUID()
    let receivedAt = Date(timeIntervalSince1970: 1_790_000_000)
    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: String(repeating: "a", count: 64),
        pageCount: 3, byteCount: 184_320, channel: .shareSheet, receivedAt: receivedAt, context: context(),
    )

    #expect(envelope.streamType == .document)
    #expect(envelope.householdId == householdId)
    #expect(envelope.actor.kind == .user)
    #expect(envelope.provenance.first?.extractor.kind == .human)
    #expect(envelope.proposalId == nil)
    guard case .documentReceived(let payload) = envelope.event else {
        Issue.record("expected a documentReceived event")
        return
    }
    #expect(payload.documentId == envelope.streamId)
    #expect(payload.moveId == moveId)
    #expect(payload.channel == .shareSheet)
    #expect(payload.pageCount == 3)
    try envelope.validate()
}

@Test func commitClassificationReturnsNilWhenTheDecisionDidNotAutoCommit() throws {
    let decision = CommitPolicy.decideClassification(documentId: UUID(), kind: .quote, confidence: 0.5)
    let envelope = try DocumentCommands.commitClassification(
        householdId: UUID(), documentId: UUID(), decision: decision, proposalId: UUID(),
        task: "classify_document", taskVersion: "1", model: "claude-haiku-4-5", runId: UUID(), context: context(),
    )
    #expect(envelope == nil)
}

@Test func commitClassificationBuildsAnAiSourcedEnvelopeWhenAutoCommitted() throws {
    let documentId = UUID()
    let proposalId = UUID()
    let runId = UUID()
    let decision = CommitPolicy.decideClassification(documentId: documentId, kind: .quote, confidence: 0.97)
    let envelope = try DocumentCommands.commitClassification(
        householdId: UUID(), documentId: documentId, decision: decision, proposalId: proposalId,
        task: "classify_document", taskVersion: "1", model: "claude-haiku-4-5", runId: runId, context: context(),
    )

    let unwrapped = try #require(envelope)
    #expect(unwrapped.streamType == .document)
    #expect(unwrapped.streamId == documentId)
    #expect(unwrapped.actor.kind == .ai)
    #expect(unwrapped.proposalId == proposalId)
    #expect(unwrapped.provenance.count == 1)
    #expect(unwrapped.provenance[0].source.kind == .document)
    #expect(unwrapped.provenance[0].source.id == documentId.uuidString)
    #expect(unwrapped.provenance[0].extractor.kind == .model)
    #expect(unwrapped.provenance[0].extractor.task == "classify_document")
    #expect(unwrapped.provenance[0].extractor.model == "claude-haiku-4-5")
    #expect(unwrapped.provenance[0].extractor.runId == runId)
    #expect(unwrapped.provenance[0].confidence == 0.97)
    try unwrapped.validate()
}

@Test func commitQuoteExtractionBuildsAnAiSourcedEnvelopeWithNilConfidence() throws {
    let documentId = UUID()
    let extraction = try loadBindingQuoteExtraction()
    let decision = CommitPolicy.decideQuoteExtraction(documentId: documentId, extraction: extraction, sourceText: bindingQuoteSourceText)
    let envelope = try DocumentCommands.commitQuoteExtraction(
        householdId: UUID(), documentId: documentId, decision: decision, proposalId: UUID(),
        task: "extract_quote", taskVersion: "1", model: "claude-sonnet-5", runId: UUID(), context: context(),
    )

    #expect(envelope.streamType == .document)
    #expect(envelope.streamId == documentId)
    #expect(envelope.actor.kind == .ai)
    #expect(envelope.provenance.first?.confidence == nil)
    guard case .quoteExtracted(let payload) = envelope.event else {
        Issue.record("expected a quoteExtracted event")
        return
    }
    #expect(payload.documentId == documentId)
    #expect(payload.extraction.total?.value.amountCents == 245000)
    try envelope.validate()
}

@Test func confirmQuoteFactCarriesBothTheModelsSuggestionAndTheUsersConfirmation() throws {
    let documentId = UUID()
    let runId = UUID()
    let candidate = Proposal.Candidate(factPath: "total", displayValue: "$2,450.00", verified: false, reason: "quote not found, whitespace-normalized, on the stated page")
    let envelope = try DocumentCommands.confirmQuoteFact(
        householdId: UUID(), documentId: documentId, candidate: candidate, task: "extract_quote",
        model: "claude-sonnet-5", runId: runId, context: context(),
    )

    #expect(envelope.actor.kind == .user)
    #expect(envelope.provenance.count == 2)
    #expect(envelope.provenance[0].extractor.kind == .model)
    #expect(envelope.provenance[0].extractor.runId == runId)
    #expect(envelope.provenance[1].extractor.kind == .human)
    #expect(envelope.provenance[1].source.kind == .userInput)
    guard case .quoteFactConfirmed(let payload) = envelope.event else {
        Issue.record("expected a quoteFactConfirmed event")
        return
    }
    #expect(payload.factPath == "total")
    #expect(payload.value == "$2,450.00")
    try envelope.validate()
}

@Test func correctQuoteFactKeepsThePreviousModelSuggestionAlongsideTheCorrection() throws {
    let documentId = UUID()
    let envelope = try DocumentCommands.correctQuoteFact(
        householdId: UUID(), documentId: documentId, factPath: "vendor.name", correctedValue: "Smith Movers, LLC",
        previousValue: "Smith Movers LLC", task: "extract_quote", model: "claude-sonnet-5", runId: UUID(), context: context(),
    )

    guard case .quoteFactCorrected(let payload) = envelope.event else {
        Issue.record("expected a quoteFactCorrected event")
        return
    }
    #expect(payload.value == "Smith Movers, LLC")
    #expect(payload.previousValue == "Smith Movers LLC")
    #expect(envelope.actor.kind == .user)
    #expect(envelope.provenance.count == 2)
    try envelope.validate()
}

@Test func correctQuoteFactAllowsANilPreviousValueForAFactTheExtractionMissedEntirely() throws {
    let envelope = try DocumentCommands.correctQuoteFact(
        householdId: UUID(), documentId: UUID(), factPath: "deposit", correctedValue: "$250.00",
        previousValue: nil, task: "extract_quote", model: "claude-sonnet-5", runId: UUID(), context: context(),
    )
    guard case .quoteFactCorrected(let payload) = envelope.event else {
        Issue.record("expected a quoteFactCorrected event")
        return
    }
    #expect(payload.previousValue == nil)
    try envelope.validate()
}

@Test func recordTaskRunLivesOnTheMoveStreamNotTheDocumentStream() throws {
    let moveId = UUID()
    let documentId = UUID()
    let runId = UUID()
    let attempts = [
        GatewayAttempt(task: "extract_quote", taskVersion: "1", adapter: "anthropic", model: "claude-sonnet-5", inputTokens: 1800, outputTokens: 650, costMicroUsd: 10100, latencyMs: 2200, outcome: .valid)
    ]
    let envelope = try DocumentCommands.recordTaskRun(
        householdId: UUID(), moveId: moveId, documentId: documentId, task: "extract_quote",
        runId: runId, attempts: attempts, context: context(),
    )

    #expect(envelope.streamType == .move)
    #expect(envelope.streamId == moveId)
    #expect(envelope.actor.kind == .system)
    #expect(envelope.provenance.first?.extractor.kind == .rule)
    #expect(envelope.provenance.first?.source.kind == .derived)
    guard case .taskRunRecorded(let payload) = envelope.event else {
        Issue.record("expected a taskRunRecorded event")
        return
    }
    #expect(payload.documentId == documentId)
    #expect(payload.attempts.count == 1)
    try envelope.validate()
}

// MARK: - vendor verification and quote analysis (docs/briefs/phase-1d-wiring.md)

private func sampleRegistration() -> VendorRegistration {
    VendorRegistration(
        source: .fmcsaQcmobile, usdot: "1234567", legalName: "Smith Movers LLC", dbaName: nil, mcNumbers: ["654321"],
        allowedToOperate: true, operatingStatus: .active,
        authorities: [
            VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
            VendorRegistrationAuthority(kind: .carrierContract, status: .none),
            VendorRegistrationAuthority(kind: .broker, status: .none),
        ],
        householdGoods: true, outOfServiceOn: nil, safetyRating: nil, checkedAt: Date(),
    )
}

@Test func commitVendorVerificationCommitsOnTheDocumentStreamWithSystemActorAndExternalApiProvenance() throws {
    let documentId = UUID()
    let registration = sampleRegistration()
    let envelope = try DocumentCommands.commitVendorVerification(householdId: UUID(), documentId: documentId, registration: registration, context: context())

    #expect(envelope.streamType == .document)
    #expect(envelope.streamId == documentId)
    #expect(envelope.actor.kind == .system)
    #expect(envelope.provenance.first?.source.kind == .externalApi)
    #expect(envelope.provenance.first?.extractor.kind == .rule)
    guard case .vendorVerified(let payload) = envelope.event else {
        Issue.record("expected a vendorVerified event")
        return
    }
    #expect(payload.documentId == documentId)
    #expect(payload.registration == registration)
    try envelope.validate()
}

@Test func resolveVendorRoleFromRegistryCommitsAQuoteFactConfirmedWithSystemActorAndExternalApiProvenance() throws {
    let documentId = UUID()
    let envelope = try DocumentCommands.resolveVendorRoleFromRegistry(householdId: UUID(), documentId: documentId, role: .carrier, context: context())

    #expect(envelope.actor.kind == .system)
    #expect(envelope.provenance.first?.source.kind == .externalApi)
    #expect(envelope.provenance.first?.extractor.kind == .rule)
    guard case .quoteFactConfirmed(let payload) = envelope.event else {
        Issue.record("expected a quoteFactConfirmed event")
        return
    }
    #expect(payload.documentId == documentId)
    #expect(payload.factPath == "vendor.role")
    #expect(payload.value == "carrier")
    try envelope.validate()
}

@Test func resolveVendorRoleFromRegistryCanResolveToBroker() throws {
    let envelope = try DocumentCommands.resolveVendorRoleFromRegistry(householdId: UUID(), documentId: UUID(), role: .broker, context: context())
    guard case .quoteFactConfirmed(let payload) = envelope.event else {
        Issue.record("expected a quoteFactConfirmed event")
        return
    }
    #expect(payload.value == "broker")
}

@Test func commitQuoteAnalysisIfChangedReturnsNilWhenTheAnalysisIsUnchanged() throws {
    let analysis = QuoteAnalysis(inventoryComparison: nil, flags: [], checkNotes: [], costRange: nil)
    let envelope = try DocumentCommands.commitQuoteAnalysisIfChanged(
        householdId: UUID(), documentId: UUID(), analysis: analysis, previousAnalysis: analysis, context: context(),
    )
    #expect(envelope == nil)
}

@Test func commitQuoteAnalysisIfChangedCommitsOnTheFirstRunEvenWhenTheAnalysisItselfIsTrivial() throws {
    // There is no previous `quote.analyzed` event at all the first time a quote is analyzed
    // (`previousAnalysis: nil`) - "no new event when nothing changed" is about an unchanged
    // *second* run, not about whether the analysis itself found anything interesting, so this
    // must still commit even though `analysis` has no flags, comparison or cost range.
    let analysis = QuoteAnalysis(inventoryComparison: nil, flags: [], checkNotes: [], costRange: nil)
    let envelope = try DocumentCommands.commitQuoteAnalysisIfChanged(
        householdId: UUID(), documentId: UUID(), analysis: analysis, previousAnalysis: nil, context: context(),
    )
    #expect(envelope != nil)
}

@Test func commitQuoteAnalysisIfChangedCommitsOnTheDocumentStreamWithSystemActorAndDerivedProvenanceWhenItDiffers() throws {
    let documentId = UUID()
    let previous = QuoteAnalysis(inventoryComparison: nil, flags: [], checkNotes: [], costRange: nil)
    let next = QuoteAnalysis(
        inventoryComparison: nil,
        flags: [QuoteAnalysisFlag(rule: .noTotalStated, severity: .medium, explanation: "no total", sourceFactPaths: ["total"])],
        checkNotes: [], costRange: nil,
    )
    let envelope = try DocumentCommands.commitQuoteAnalysisIfChanged(
        householdId: UUID(), documentId: documentId, analysis: next, previousAnalysis: previous, context: context(),
    )

    let unwrapped = try #require(envelope)
    #expect(unwrapped.streamType == .document)
    #expect(unwrapped.streamId == documentId)
    #expect(unwrapped.actor.kind == .system)
    #expect(unwrapped.provenance.first?.source.kind == .derived)
    #expect(unwrapped.provenance.first?.extractor.kind == .rule)
    guard case .quoteAnalyzed(let payload) = unwrapped.event else {
        Issue.record("expected a quoteAnalyzed event")
        return
    }
    #expect(payload.documentId == documentId)
    #expect(payload.analysis == next)
    try unwrapped.validate()
}

@Test func commitQuoteAnalysisIfChangedCommitsWhenThereWasNoPreviousAnalysisAtAll() throws {
    let next = QuoteAnalysis(
        inventoryComparison: nil, flags: [], checkNotes: [],
        costRange: QuoteAnalysisCostRange(low: Money(amountCents: 100, currency: "USD"), high: Money(amountCents: 110, currency: "USD"), confidence: 0.8, method: "binding_plus_10pct"),
    )
    let envelope = try DocumentCommands.commitQuoteAnalysisIfChanged(
        householdId: UUID(), documentId: UUID(), analysis: next, previousAnalysis: nil, context: context(),
    )
    #expect(envelope != nil)
}

// --- deleteDocument (docs/briefs/testflight-document-sync-and-household-setup.md) -------------

@Test func deleteDocumentProducesASingleSubjectDeletedTombstoneOnTheDocumentsOwnStream() throws {
    let householdId = UUID()
    let documentId = UUID()

    let envelope = try DocumentCommands.deleteDocument(householdId: householdId, documentId: documentId, context: context())

    #expect(envelope.householdId == householdId)
    #expect(envelope.streamType == .document)
    #expect(envelope.streamId == documentId)
    #expect(envelope.actor.kind == .user)
    #expect(envelope.provenance.first?.extractor.kind == .human)
    guard case .subjectDeleted(let payload) = envelope.event else {
        Issue.record("expected a subjectDeleted event")
        return
    }
    #expect(payload.subjectType == .document)
    #expect(payload.subjectId == documentId)
    try envelope.validate()
}

// --- "Questions to send this mover" (docs/briefs/phase-2c-questions-to-send.md) ----------------

@Test func draftMessageCommitsOnTheDocumentStreamWithSystemActorAndDerivedRuleProvenance() throws {
    let householdId = UUID()
    let documentId = UUID()
    let moveId = UUID()

    let envelope = try DocumentCommands.draftMessage(
        householdId: householdId, documentId: documentId, moveId: moveId, vendorName: "Smith Movers LLC",
        subject: "Questions about your quote", body: "Hi Smith Movers LLC,\n\n1. Are you the carrier?\n\nThanks.",
        questionIds: ["broker_only_0"], recipientEmail: nil, userEdited: false, context: context(),
    )

    #expect(envelope.householdId == householdId)
    #expect(envelope.streamType == .document)
    #expect(envelope.streamId == documentId)
    #expect(envelope.actor.kind == .system)
    #expect(envelope.provenance.first?.source.kind == .derived)
    #expect(envelope.provenance.first?.extractor.kind == .rule)
    guard case .messageDrafted(let payload) = envelope.event else {
        Issue.record("expected a messageDrafted event")
        return
    }
    #expect(payload.documentId == documentId)
    #expect(payload.moveId == moveId)
    #expect(payload.vendorName == "Smith Movers LLC")
    #expect(payload.subject == "Questions about your quote")
    #expect(payload.questionIds == ["broker_only_0"])
    #expect(payload.recipientEmail == nil)
    try envelope.validate()
}

/// The same "idempotent id derivation" convention `theDocumentIdACallerMustPrecomputeIsDerive...`
/// pins down for `recordDocumentReceived` - a retried `draftMessage` call with the same commandId
/// must produce the same `messageId`, so `HouseholdStore.append`'s own id-dedup actually catches
/// a retry rather than creating a second, duplicate draft.
@Test func draftMessageDerivesItsMessageIdFromTheCommandIdSoARetryIsIdempotent() throws {
    let commandId = UUID()
    let envelope = try DocumentCommands.draftMessage(
        householdId: UUID(), documentId: UUID(), moveId: UUID(), vendorName: nil, subject: "Questions", body: "Hi,\n\nThanks.",
        questionIds: [], recipientEmail: nil, userEdited: false, context: context(commandId: commandId),
    )
    guard case .messageDrafted(let payload) = envelope.event else {
        Issue.record("expected a messageDrafted event")
        return
    }
    #expect(payload.messageId == DeterministicID.derive(from: commandId, index: 0))
}

@Test func recordMessageSentCommitsOnTheDocumentStreamWithUserActorAndHumanProvenance() throws {
    let householdId = UUID()
    let documentId = UUID()
    let messageId = UUID()
    let sentAt = Date(timeIntervalSince1970: 1_790_000_000)

    let envelope = try DocumentCommands.recordMessageSent(householdId: householdId, documentId: documentId, messageId: messageId, sentAt: sentAt, context: context())

    #expect(envelope.householdId == householdId)
    #expect(envelope.streamType == .document)
    #expect(envelope.streamId == documentId)
    #expect(envelope.actor.kind == .user)
    #expect(envelope.provenance.first?.extractor.kind == .human)
    guard case .messageSent(let payload) = envelope.event else {
        Issue.record("expected a messageSent event")
        return
    }
    #expect(payload.messageId == messageId)
    #expect(payload.documentId == documentId)
    #expect(payload.sentAt == sentAt)
    try envelope.validate()
}

/// Review of PR #35: the preview is editable, so a code the user typed must not reach the synced log.
@Test func draftMessageRedactsAnAccessCodeTheUserTypedIntoTheBody() throws {
    let envelope = try DocumentCommands.draftMessage(
        householdId: UUID(), documentId: UUID(), moveId: UUID(), vendorName: "Smith Movers LLC",
        subject: "Questions about your quote",
        body: "Hi,\n\n1. Are you the carrier?\n\nWe'll leave the gate code: 4521 for your crew.\n\nThanks.",
        questionIds: [], recipientEmail: nil, userEdited: false, context: context(),
    )
    guard case .messageDrafted(let payload) = envelope.event else {
        Issue.record("expected a messageDrafted event")
        return
    }
    #expect(!payload.body.contains("4521"))
    #expect(payload.body.contains("[REDACTED]"))
    #expect(payload.body.contains("Are you the carrier?"))
}

@Test func draftMessageCarriesTheUserEditedFlag() throws {
    let envelope = try DocumentCommands.draftMessage(
        householdId: UUID(), documentId: UUID(), moveId: UUID(), vendorName: nil, subject: "Questions", body: "Hi",
        questionIds: [], recipientEmail: nil, userEdited: true, context: context(),
    )
    guard case .messageDrafted(let payload) = envelope.event else {
        Issue.record("expected a messageDrafted event")
        return
    }
    #expect(payload.userEdited)
}

/// Messages stored before `userEdited` existed decode as not edited.
@Test func aStoredMessageWithoutUserEditedDecodesAsNotEdited() throws {
    let json = """
    {"id":"c3d4e5f6-a7b8-4c9d-9e0f-2a3b4c5d6e7f","documentId":"b2c3d4e5-f6a7-4b8c-9d0e-1f2a3b4c5d6e",
     "moveId":"da5ddaa8-5684-4ce8-b261-dce64b680f5f","vendorName":null,"subject":"Q","body":"B",
     "questionIds":[],"recipientEmail":null,"draftedAt":0,"sentAt":null}
    """
    let message = try JSONDecoder().decode(MessageProjection.self, from: Data(json.utf8))
    #expect(!message.userEdited)
}
