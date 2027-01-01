import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private let deviceId = UUID()
private let hlcGenerator = HLCGenerator()

private func context(commandId: UUID) -> CommandContext {
    CommandContext(commandId: commandId, deviceId: deviceId, hlcGenerator: hlcGenerator)
}

// MARK: - Fix round 1 item 5: idempotent import - retrying produces no duplicate

/// The exact scenario item 5 names: a failure *after* `document.received` is saved (here,
/// simulated by just calling `recordDocumentReceived` + `append` twice in a row, the same way a
/// crash-then-relaunch retry would) must never create a second document. `documentId` and the
/// command id are both derived from the plaintext's SHA-256 - the same file always produces the
/// same envelope id, and `HouseholdStore.append` already treats re-appending a known id as a
/// no-op (not a new row, not a second projector pass).
@Test func retryingDocumentReceivedAfterTheSameFileProducesNoDuplicate() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let sha256 = String(repeating: "c", count: 64)
    let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)

    func ingestOnce() throws -> UUID {
        let envelope = try DocumentCommands.recordDocumentReceived(
            householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 2, byteCount: 500,
            channel: .shareSheet, receivedAt: Date(), context: context(commandId: commandId),
        )
        try store.append([envelope])
        guard case .documentReceived(let payload) = envelope.event else {
            Issue.record("expected documentReceived")
            return UUID()
        }
        return payload.documentId
    }

    let firstAttemptId = try ingestOnce()
    // The "retry": same file, same sha256, so the same commandId/documentId - simulating a
    // relaunch after a crash between document.received and the classify/extract calls.
    let secondAttemptId = try ingestOnce()

    #expect(firstAttemptId == secondAttemptId)
    #expect(try store.documents(moveId: moveId).count == 1)
}

@Test func differentFilesProduceDifferentDocumentIds() throws {
    let householdId = UUID()
    let moveId = UUID()

    func documentId(forSHA256 sha256: String) throws -> UUID {
        let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)
        let envelope = try DocumentCommands.recordDocumentReceived(
            householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 1,
            channel: .fileImport, receivedAt: Date(), context: context(commandId: commandId),
        )
        guard case .documentReceived(let payload) = envelope.event else {
            Issue.record("expected documentReceived")
            return UUID()
        }
        return payload.documentId
    }

    let a = try documentId(forSHA256: String(repeating: "a", count: 64))
    let b = try documentId(forSHA256: String(repeating: "b", count: 64))
    #expect(a != b)
}

// MARK: - Fix round 1 items 5/8: attempt caps and quarantine

@Test func beginProcessingAttemptIncrementsAndPersists() throws {
    let store = try HouseholdStore()
    let documentId = UUID()
    let householdId = UUID()

    let first = try store.beginProcessingAttempt(documentId: documentId, householdId: householdId)
    #expect(first.processingAttempts == 1)
    #expect(first.quarantined == false)

    let second = try store.beginProcessingAttempt(documentId: documentId, householdId: householdId)
    #expect(second.processingAttempts == 2)

    let read = try store.documentProcessingAttempts(documentId: documentId)
    #expect(read?.processingAttempts == 2)
}

/// Item 5's other named test: "the cap is honored" - after `DocumentProcessingPolicy.maxAttempts`
/// processing attempts, `shouldAttemptProcessing` (fed this store's own counts) says stop.
@Test func theProcessingAttemptCapIsHonored() throws {
    let store = try HouseholdStore()
    let documentId = UUID()
    let householdId = UUID()

    var attempts = 0
    var quarantined = false
    for _ in 0..<DocumentProcessingPolicy.maxAttempts {
        #expect(DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: attempts, quarantined: quarantined, alreadyProcessed: false))
        let result = try store.beginProcessingAttempt(documentId: documentId, householdId: householdId)
        attempts = result.processingAttempts
        quarantined = result.quarantined
        try store.recordProcessingFailure(documentId: documentId, error: "simulated gateway failure")
    }

    #expect(attempts == DocumentProcessingPolicy.maxAttempts)
    #expect(!DocumentProcessingPolicy.shouldAttemptProcessing(attemptsSoFar: attempts, quarantined: quarantined, alreadyProcessed: false))
    #expect(DocumentProcessingPolicy.needsManualRetry(processingAttempts: attempts, quarantined: quarantined, alreadyProcessed: false))
}

@Test func importAttemptsQuarantineAfterTheCapAndStayQuarantined() throws {
    let store = try HouseholdStore()
    let documentId = UUID()
    let householdId = UUID()

    var quarantined = false
    for _ in 0..<DocumentProcessingPolicy.maxAttempts {
        let result = try store.beginImportAttempt(documentId: documentId, householdId: householdId)
        let shouldQuarantine = DocumentProcessingPolicy.shouldQuarantineAfterImportFailure(attemptsAfterThisOne: result.importAttempts)
        try store.recordImportFailure(documentId: documentId, error: "simulated disk failure", quarantine: shouldQuarantine)
        quarantined = shouldQuarantine || result.quarantined
    }

    #expect(quarantined)
    let read = try store.documentProcessingAttempts(documentId: documentId)
    #expect(read?.quarantined == true)
    #expect(read?.importAttempts == DocumentProcessingPolicy.maxAttempts)
    // Once quarantined, policy says never retry again, however the counts look.
    #expect(!DocumentProcessingPolicy.shouldAttemptImport(attemptsSoFar: read?.importAttempts ?? 0, quarantined: read?.quarantined ?? false))
}

@Test func documentProcessingAttemptsIsNilForADocumentNeverAttempted() throws {
    let store = try HouseholdStore()
    #expect(try store.documentProcessingAttempts(documentId: UUID()) == nil)
}

// MARK: - Fix round 1 item 6: resume on launch/foreground

@Test func documentIdsNeedingProcessingExcludesDocumentsAlreadyExtractedAndQuarantinedOnes() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()

    func receiveDocument(sha256: String) throws -> UUID {
        let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)
        let envelope = try DocumentCommands.recordDocumentReceived(
            householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 1,
            channel: .fileImport, receivedAt: Date(), context: context(commandId: commandId),
        )
        try store.append([envelope])
        guard case .documentReceived(let payload) = envelope.event else {
            Issue.record("expected documentReceived")
            return UUID()
        }
        return payload.documentId
    }

    let neverProcessed = try receiveDocument(sha256: String(repeating: "1", count: 64))
    // Fix round 1 item L4 (security review): "needs processing" now requires a local
    // `DocumentProcessingAttemptRow` at all, not just an under-the-cap one - `AppEnvironment.
    // ingestDocument` always calls `beginImportAttempt` before `document.received` ever commits
    // (this is what tells "this device imported it" apart from "a document synced in from
    // another device"), so this fixture does the same for the one document this test expects to
    // stay eligible.
    try store.beginImportAttempt(documentId: neverProcessed, householdId: householdId)
    let quarantinedId = try receiveDocument(sha256: String(repeating: "2", count: 64))
    let fullyExtracted = try receiveDocument(sha256: String(repeating: "3", count: 64))

    // Quarantine one of them.
    for _ in 0..<DocumentProcessingPolicy.maxAttempts {
        let result = try store.beginProcessingAttempt(documentId: quarantinedId, householdId: householdId)
        try store.recordProcessingFailure(documentId: quarantinedId, error: "x")
        if DocumentProcessingPolicy.shouldQuarantineAfterImportFailure(attemptsAfterThisOne: result.processingAttempts) {
            try store.recordImportFailure(documentId: quarantinedId, error: "x", quarantine: true)
        }
    }

    // Fully extract one of them.
    let extraction = QuoteExtraction(
        vendor: QuoteVendor(name: nil, usdot: nil, mcNumber: nil, role: SourcedVendorRole(value: .unknown, span: nil)),
        quoteType: SourcedQuoteType(value: .unknown, span: nil), total: nil, lineItems: [], includedServices: [],
        excludedServices: [], inventory: [], basis: SourcedQuoteBasis(value: .unknown, span: nil),
        estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: SourcedValuationType(value: .unknown, span: nil),
        pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let decision = CommitPolicy.decideQuoteExtraction(documentId: fullyExtracted, extraction: extraction, sourceText: "irrelevant")
    let extractedEnvelope = try DocumentCommands.commitQuoteExtraction(
        householdId: householdId, documentId: fullyExtracted, decision: decision,
        proposalId: UUID(), task: "extract_quote", taskVersion: "1", model: "claude-sonnet-5", runId: UUID(),
        context: context(commandId: UUID()),
    )
    try store.append([extractedEnvelope])

    let needingProcessing = Set(try store.documentIdsNeedingProcessing(householdId: householdId))
    #expect(needingProcessing.contains(neverProcessed))
    #expect(!needingProcessing.contains(quarantinedId))
    #expect(!needingProcessing.contains(fullyExtracted))
}

/// Fix round 1 item L4 (security review): a document synced in from another device - a real
/// `document.received` committed to the household log, but no local `DocumentProcessingAttemptRow`
/// at all, since attempt counters are local-only and never sync - must never be auto-resumed.
/// Before this fix, the missing row's defaulted-to-zero counts made it indistinguishable from a
/// genuinely never-tried document, so a second device would silently extract (and send to the
/// gateway) a document the importing device might still be processing or had already given up
/// on.
@Test func documentIdsNeedingProcessingExcludesADocumentThisDeviceNeverImported() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let sha256 = String(repeating: "5", count: 64)
    let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)

    // Exactly what a second device sees after a sync pass: `document.received` landed, but
    // nothing on this device ever called `beginImportAttempt` for it.
    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 100,
        channel: .fileImport, receivedAt: Date(),
        context: CommandContext(commandId: commandId, deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([envelope])
    guard case .documentReceived(let payload) = envelope.event else {
        Issue.record("expected documentReceived")
        return
    }

    #expect(try store.documentProcessingAttempts(documentId: payload.documentId) == nil)  // no local attempt row at all
    #expect(!Set(try store.documentIdsNeedingProcessing(householdId: householdId)).contains(payload.documentId))
}

// MARK: - Fix round 2 item 6: single-flight processing

/// The exact scenario item 6 names: "a foreground resume during an in-flight extract produces no
/// duplicate events or attempts." Simulates `AppEnvironment.processDocument`'s own composition -
/// a `DocumentProcessingGate` checked before ever calling `beginProcessingAttempt`/
/// `saveProposal` - without needing `AppEnvironment` itself, which has no test target of its own
/// (see `HouseholdBootstrapper`'s own doc comment on this same split). A second, overlapping call
/// for the same documentId, arriving while the first is still "in flight" (not yet released),
/// must be a complete no-op: no attempt counted, no Proposal saved.
@Test func aForegroundResumeDuringAnInFlightExtractProducesNoDuplicateAttemptsOrProposals() throws {
    let store = try HouseholdStore()
    let gate = DocumentProcessingGate()
    let documentId = UUID()
    let householdId = UUID()

    func attemptAndProposalCounts() throws -> (attempts: Int, hasProposal: Bool) {
        let attempts = try store.documentProcessingAttempts(documentId: documentId)?.processingAttempts ?? 0
        let hasProposal = try store.proposal(documentId: documentId, task: "extract_quote") != nil
        return (attempts, hasProposal)
    }

    func simulateProcessDocument() throws {
        guard gate.beginIfNotInFlight(documentId) else { return }
        defer { gate.release(documentId) }
        try store.beginProcessingAttempt(documentId: documentId, householdId: householdId)
        try store.saveProposal(
            Proposal(
                id: UUID(), householdId: householdId, documentId: documentId, moveId: nil, task: "extract_quote",
                model: "claude-sonnet-5", runId: UUID(), candidates: [], arithmeticInconsistency: nil,
                status: .pending, createdAt: Date(),
            )
        )
    }

    // The in-flight extract: begins (marks the gate) but has not released yet - modeling a call
    // still awaiting its gateway response.
    #expect(gate.beginIfNotInFlight(documentId))

    // A foreground resume racing in while that is still held must be a complete no-op.
    try simulateProcessDocument()
    var counts = try attemptAndProposalCounts()
    #expect(counts.attempts == 0)
    #expect(counts.hasProposal == false)

    // The original in-flight call finishes and releases.
    gate.release(documentId)

    // Now a real attempt proceeds, exactly once.
    try simulateProcessDocument()
    counts = try attemptAndProposalCounts()
    #expect(counts.attempts == 1)
    #expect(counts.hasProposal == true)

    // A later, fully-sequential call (another resume after the first genuinely finished) is
    // still allowed - the gate only blocks *overlapping* calls, never legitimate retries.
    try simulateProcessDocument()
    counts = try attemptAndProposalCounts()
    #expect(counts.attempts == 2)
}

/// Fix round 2 item 6: "Proposal lookup orders newest first by createdAt" - a retried
/// `processDocument` saves a *fresh* Proposal (a new id) rather than replacing the stale one from
/// the first attempt, so the newest `createdAt` must win.
@Test func proposalLookupReturnsTheNewestWhenTwoShareTheSameDocumentAndTask() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let documentId = UUID()

    let stale = Proposal(
        id: UUID(), householdId: householdId, documentId: documentId, moveId: nil, task: "extract_quote",
        model: "claude-sonnet-5", runId: UUID(),
        candidates: [Proposal.Candidate(factPath: "total", displayValue: "$1.00", verified: false, reason: "stale attempt")],
        arithmeticInconsistency: nil, status: .pending, createdAt: Date(timeIntervalSince1970: 1000),
    )
    let fresh = Proposal(
        id: UUID(), householdId: householdId, documentId: documentId, moveId: nil, task: "extract_quote",
        model: "claude-sonnet-5", runId: UUID(),
        candidates: [Proposal.Candidate(factPath: "total", displayValue: "$2,450.00", verified: true, reason: nil)],
        arithmeticInconsistency: nil, status: .pending, createdAt: Date(timeIntervalSince1970: 2000),
    )

    // Saved out of chronological order, to prove this is a genuine `createdAt` comparison and not
    // merely "whichever was saved last."
    try store.saveProposal(fresh)
    try store.saveProposal(stale)

    let fetched = try store.proposal(documentId: documentId, task: "extract_quote")
    #expect(fetched?.id == fresh.id)
    #expect(fetched?.candidates.first?.displayValue == "$2,450.00")

    try store.updateProposalStatus(documentId: documentId, task: "extract_quote", status: .edited)
    let afterUpdate = try store.proposal(documentId: documentId, task: "extract_quote")
    // Updating must only ever touch the newest row: still the same (fresh) id, now `.edited`,
    // with its own candidates untouched - never the stale row resurrected or shown instead.
    #expect(afterUpdate?.id == fresh.id)
    #expect(afterUpdate?.status == .edited)
    #expect(afterUpdate?.candidates.first?.displayValue == "$2,450.00")
}

// MARK: - Fix round 2 item 4: undeliverable imports (quarantined before document.received)

/// The exact shape item 4 asks for: a permanently-quarantined import that never reached a
/// successful `document.received` shows up with its hash and error - "keep only the hash plus
/// the error."
@Test func undeliverableImportsListsAQuarantinedDocumentWithNoDocumentRow() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let documentId = UUID()
    let sha256 = String(repeating: "e", count: 64)

    try store.beginImportAttempt(documentId: documentId, householdId: householdId, sha256: sha256)
    try store.recordImportFailure(documentId: documentId, error: "tooLong", quarantine: true)

    let undeliverable = try store.undeliverableImports(householdId: householdId)
    #expect(undeliverable.count == 1)
    #expect(undeliverable.first?.documentId == documentId)
    #expect(undeliverable.first?.sha256 == sha256)
    #expect(undeliverable.first?.lastError == "tooLong")
}

/// A document that ingested fine (it has a `DocumentRow`) but is quarantined on *processing*
/// never appears here, even though its attempts row's own `quarantined` flag is also `true` -
/// that document has its own `DocumentProjection` and its own "Couldn't read this quote - Retry"
/// card (`documentNeedsManualRetry`); showing it in *both* places would be confusing and
/// redundant.
@Test func undeliverableImportsExcludesADocumentThatHasADocumentRowEvenIfQuarantined() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let sha256 = String(repeating: "f", count: 64)
    let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)

    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 100,
        channel: .fileImport, receivedAt: Date(),
        context: CommandContext(commandId: commandId, deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([envelope])
    guard case .documentReceived(let payload) = envelope.event else {
        Issue.record("expected documentReceived")
        return
    }

    for _ in 0..<DocumentProcessingPolicy.maxAttempts {
        try store.beginProcessingAttempt(documentId: payload.documentId, householdId: householdId)
        try store.recordProcessingFailure(documentId: payload.documentId, error: "gateway error")
    }
    try store.recordImportFailure(documentId: payload.documentId, error: "gateway error", quarantine: true)

    #expect(try store.undeliverableImports(householdId: householdId).isEmpty)
}

/// Oversize/too-long quarantines immediately, on the first failure - never wastes the whole
/// attempt cap retrying a file whose size can never change.
@Test func tooLongStyleFailureQuarantinesOnTheFirstAttemptNotAfterTheWholeCap() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let documentId = UUID()

    let result = try store.beginImportAttempt(documentId: documentId, householdId: householdId, sha256: "abc")
    #expect(result.importAttempts == 1)
    try store.recordImportFailure(documentId: documentId, error: "tooLong", quarantine: true)

    #expect(try store.documentProcessingAttempts(documentId: documentId)?.quarantined == true)
    #expect(try store.undeliverableImports(householdId: householdId).count == 1)
}

// MARK: - Deliverable 3 (testflight-review-flows.md): the quarantine card's Try again/Remove

/// "Try again": clears the import attempt count *and* the quarantine flag itself, unlike
/// `resetProcessingAttempts` - a document quarantined on *import* never un-quarantines from that
/// one alone.
@Test func resetImportAttemptsClearsBothTheCountAndTheQuarantineFlag() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let documentId = UUID()

    for _ in 0..<DocumentProcessingPolicy.maxAttempts {
        let result = try store.beginImportAttempt(documentId: documentId, householdId: householdId, sha256: "abc")
        try store.recordImportFailure(documentId: documentId, error: "x", quarantine: DocumentProcessingPolicy.shouldQuarantineAfterImportFailure(attemptsAfterThisOne: result.importAttempts))
    }
    #expect(try store.documentProcessingAttempts(documentId: documentId)?.quarantined == true)

    try store.resetImportAttempts(documentId: documentId)

    let afterReset = try store.documentProcessingAttempts(documentId: documentId)
    #expect(afterReset?.quarantined == false)
    #expect(afterReset?.importAttempts == 0)
}

@Test func resetImportAttemptsIsANoOpForADocumentWithNoAttemptRow() throws {
    let store = try HouseholdStore()
    // Must not throw, and must not fabricate a row.
    try store.resetImportAttempts(documentId: UUID())
}

/// "Remove": deletes the tracking row for an undeliverable import, so it stops appearing in
/// `undeliverableImports` at all.
@Test func removeUndeliverableImportDeletesTheRow() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let documentId = UUID()

    try store.beginImportAttempt(documentId: documentId, householdId: householdId, sha256: "abc")
    try store.recordImportFailure(documentId: documentId, error: "tooLong", quarantine: true)
    #expect(try store.undeliverableImports(householdId: householdId).count == 1)

    try store.removeUndeliverableImport(documentId: documentId)

    #expect(try store.undeliverableImports(householdId: householdId).isEmpty)
    #expect(try store.documentProcessingAttempts(documentId: documentId) == nil)
}

/// Safety: never deletes a document's real, in-progress attempt-tracking row just because a
/// caller passed the wrong id - only ever a row `undeliverableImports` would itself return
/// (quarantined, no `DocumentRow`).
@Test func removeUndeliverableImportNeverDeletesARowThatIsNotActuallyUndeliverable() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let documentId = UUID()

    // Not quarantined at all.
    try store.beginProcessingAttempt(documentId: documentId, householdId: householdId)
    try store.removeUndeliverableImport(documentId: documentId)
    #expect(try store.documentProcessingAttempts(documentId: documentId) != nil)
}

// MARK: - Deliverable 2 (testflight-review-flows.md): a document awaiting the classification
// question is never resumed as if it were failing

/// `classify_document` already ran and came back "needs a question" (kind stays nil forever,
/// per `CommitPolicy.decideClassification`) - resuming it automatically would only burn its
/// attempt cap for no reason and eventually mislabel it as a failure.
@Test func documentIdsNeedingProcessingExcludesADocumentAwaitingTheClassificationQuestion() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let sha256 = String(repeating: "9", count: 64)
    let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)

    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 100,
        channel: .fileImport, receivedAt: Date(),
        context: CommandContext(commandId: commandId, deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([envelope])
    guard case .documentReceived(let payload) = envelope.event else {
        Issue.record("expected documentReceived")
        return
    }

    // A single, non-quote-or-low-confidence classification attempt: a Proposal is saved (as
    // `AppEnvironment.runClassification` always does) but no `document.classified` ever commits
    // - `kind` stays nil.
    try store.beginProcessingAttempt(documentId: payload.documentId, householdId: householdId)
    try store.saveProposal(
        Proposal(
            id: UUID(), householdId: householdId, documentId: payload.documentId, moveId: moveId, task: "classify_document",
            model: "claude-haiku-4.5", runId: UUID(),
            candidates: [Proposal.Candidate(factPath: "kind", displayValue: "bill_of_lading", verified: false, reason: "confidence below auto-commit threshold")],
            arithmeticInconsistency: nil, status: .pending, createdAt: Date(),
        )
    )

    #expect(try store.document(id: payload.documentId)?.kind == nil)
    #expect(!Set(try store.documentIdsNeedingProcessing(householdId: householdId)).contains(payload.documentId))
}

/// A document that genuinely has *never* been classified at all (no Proposal of any kind yet -
/// still mid-first-attempt, or the app was killed before `runClassification` ever saved one)
/// keeps being resumed, same as before this deliverable.
// MARK: - Fix round 1 finding 4 (testflight-review-flows.md's PR): a document already answered
// as non-quote never comes back for another automatic attempt.

/// The exact scenario finding 4 names: the user already answered "What is this document?" with
/// "Contract or bill of lading" (`DocumentCommands.recordUserClassification`, committing `kind:
/// .billOfLading` with `user` provenance) - under the attempt cap and not quarantined, so before
/// this fix it kept being decrypted and OCR'd again on every launch/foreground for no reason,
/// until the attempt cap was spent.
@Test func documentIdsNeedingProcessingExcludesADocumentAlreadyAnsweredAsNonQuote() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let sha256 = String(repeating: "7", count: 64)
    let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)

    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 100,
        channel: .fileImport, receivedAt: Date(),
        context: CommandContext(commandId: commandId, deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([envelope])
    guard case .documentReceived(let payload) = envelope.event else {
        Issue.record("expected documentReceived")
        return
    }

    let classifiedEnvelope = try DocumentCommands.recordUserClassification(
        householdId: householdId, documentId: payload.documentId, kind: .billOfLading,
        context: CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([classifiedEnvelope])

    #expect(try store.document(id: payload.documentId)?.kind == .billOfLading)
    #expect(!Set(try store.documentIdsNeedingProcessing(householdId: householdId)).contains(payload.documentId))
}

/// A document the user answered "Moving quote" for, still waiting on extraction (no
/// `quoteExtraction` committed yet), keeps being resumed exactly as before - only a non-`quote`
/// answer stops it.
@Test func documentIdsNeedingProcessingStillIncludesADocumentAnsweredAsQuote() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let sha256 = String(repeating: "6", count: 64)
    let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)

    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 100,
        channel: .fileImport, receivedAt: Date(),
        context: CommandContext(commandId: commandId, deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([envelope])
    guard case .documentReceived(let payload) = envelope.event else {
        Issue.record("expected documentReceived")
        return
    }
    // Fix round 1 item L4 (security review): this device's own attempt row - the signal
    // "needs processing" now requires - see `documentIdsNeedingProcessingExcludesDocumentsAlreadyExtractedAndQuarantinedOnes`'s
    // own comment on `neverProcessed`.
    try store.beginImportAttempt(documentId: payload.documentId, householdId: householdId)

    let classifiedEnvelope = try DocumentCommands.recordUserClassification(
        householdId: householdId, documentId: payload.documentId, kind: .quote,
        context: CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([classifiedEnvelope])

    #expect(try store.document(id: payload.documentId)?.kind == .quote)
    #expect(Set(try store.documentIdsNeedingProcessing(householdId: householdId)).contains(payload.documentId))
}

@Test func documentIdsNeedingProcessingStillIncludesADocumentNeverClassifiedAtAll() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let sha256 = String(repeating: "8", count: 64)
    let commandId = DeterministicID.deriveFromSHA256(sha256, salt: "document.received", householdId: householdId, householdKey: nil)

    let envelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 100,
        channel: .fileImport, receivedAt: Date(),
        context: CommandContext(commandId: commandId, deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([envelope])
    guard case .documentReceived(let payload) = envelope.event else {
        Issue.record("expected documentReceived")
        return
    }
    // Fix round 1 item L4: this device's own attempt row.
    try store.beginImportAttempt(documentId: payload.documentId, householdId: householdId)

    #expect(Set(try store.documentIdsNeedingProcessing(householdId: householdId)).contains(payload.documentId))
}
