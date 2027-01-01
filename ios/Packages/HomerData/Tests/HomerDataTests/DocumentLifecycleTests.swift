import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private let deviceId = UUID()
// A *shared*, freely-advancing generator across every `context()` call in a test - matching how
// `AppEnvironment.context()` really works (one generator for the app's lifetime). The one-shot
// pinned-HLC initializer `CommandContext(commandId:deviceId:hlc:)` (as `DocumentCommandsTests`
// uses) is fine when each call's *own* output is checked independently, but is wrong here: two
// sequential commands to the *same* document stream need strictly increasing HLCs, or a tie
// falls back to an (effectively random, since it's keyed by each command's own random id)
// deviceId/id tiebreak that can fold them out of order.
private let hlcGenerator = HLCGenerator()

private func context(commandId: UUID = UUID()) -> CommandContext {
    CommandContext(commandId: commandId, deviceId: deviceId, hlcGenerator: hlcGenerator)
}

/// The full document stream, end to end through `HouseholdStore` - `document.received` ->
/// `document.classified` -> `quote.extracted` -> `quote.fact_confirmed`, each folded by
/// `DocumentProjector` into one `DocumentProjection` row (docs/briefs/
/// phase-1b-ios-quote-flow.md). Exercises the real `DocumentCommands`/`CommitPolicy`, not a
/// hand-built envelope, so this also proves the whole chain agrees on documentId.
@Test func appendAndProjectADocumentThroughItsWholeLifecycle() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()

    let receivedEnvelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: String(repeating: "a", count: 64),
        pageCount: 4, byteCount: 12345, channel: .shareSheet, receivedAt: Date(), context: context(),
    )
    try store.append([receivedEnvelope])
    guard case .documentReceived(let receivedPayload) = receivedEnvelope.event else {
        Issue.record("expected documentReceived")
        return
    }
    let documentId = receivedPayload.documentId

    var document = try store.document(id: documentId)
    #expect(document?.channel == .shareSheet)
    #expect(document?.kind == nil)

    let classification = CommitPolicy.decideClassification(documentId: documentId, kind: .quote, confidence: 0.95)
    let classifiedEnvelope = try DocumentCommands.commitClassification(
        householdId: householdId, documentId: documentId, decision: classification, proposalId: UUID(),
        task: "classify_document", taskVersion: "1", model: "claude-haiku-4-5", runId: UUID(), context: context(),
    )
    try store.append([classifiedEnvelope!])

    document = try store.document(id: documentId)
    #expect(document?.kind == .quote)
    #expect(document?.classificationConfidence == 0.95)

    let extraction = QuoteExtraction(
        vendor: QuoteVendor(name: nil, usdot: nil, mcNumber: nil, role: SourcedVendorRole(value: .unknown, span: nil)),
        quoteType: SourcedQuoteType(value: .unknown, span: nil), total: nil, lineItems: [], includedServices: [],
        excludedServices: [], inventory: [], basis: SourcedQuoteBasis(value: .unknown, span: nil),
        estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: SourcedValuationType(value: .unknown, span: nil),
        pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let extractionDecision = CommitPolicy.decideQuoteExtraction(documentId: documentId, extraction: extraction, sourceText: "irrelevant for this test")
    let extractedEnvelope = try DocumentCommands.commitQuoteExtraction(
        householdId: householdId, documentId: documentId, decision: extractionDecision, proposalId: UUID(),
        task: "extract_quote", taskVersion: "1", model: "claude-sonnet-5", runId: UUID(), context: context(),
    )
    try store.append([extractedEnvelope])

    document = try store.document(id: documentId)
    #expect(document?.quoteExtraction?.quoteType.value == .unknown)
    #expect(document?.confirmedFacts.isEmpty == true)

    let candidate = Proposal.Candidate(factPath: "total", displayValue: "$2,450.00", verified: false, reason: "quote not found")
    let confirmedEnvelope = try DocumentCommands.confirmQuoteFact(
        householdId: householdId, documentId: documentId, candidate: candidate, task: "extract_quote",
        model: "claude-sonnet-5", runId: UUID(), context: context(),
    )
    try store.append([confirmedEnvelope])

    document = try store.document(id: documentId)
    #expect(document?.confirmedFacts["total"] == "$2,450.00")

    // Phase 1d-wiring: vendor.verified and quote.analyzed continue the same stream and fold into
    // the same projection row, alongside everything folded above - neither resets the other.
    // `checkedAt` is a fixed, whole-second `Date` (not `Date()`) so the equality check below
    // survives the JSON round-trip through `DocumentRow` - `date-time` encodes to millisecond
    // precision (schemas/README.md), which a sub-millisecond `Date()` would silently lose.
    let registration = VendorRegistration(
        source: .fmcsaQcmobile, usdot: "1234567", legalName: "Smith Movers LLC", dbaName: nil, mcNumbers: ["654321"],
        allowedToOperate: true, operatingStatus: .active,
        authorities: [
            VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
            VendorRegistrationAuthority(kind: .carrierContract, status: .none),
            VendorRegistrationAuthority(kind: .broker, status: .none),
        ],
        householdGoods: true, outOfServiceOn: nil, safetyRating: nil, checkedAt: Date(timeIntervalSince1970: 1_790_000_000),
    )
    let verifiedEnvelope = try DocumentCommands.commitVendorVerification(householdId: householdId, documentId: documentId, registration: registration, context: context())
    try store.append([verifiedEnvelope])

    document = try store.document(id: documentId)
    #expect(document?.vendorRegistration == registration)
    #expect(document?.quoteExtraction?.quoteType.value == .unknown)  // untouched by vendor.verified
    #expect(document?.confirmedFacts["total"] == "$2,450.00")  // untouched by vendor.verified

    let analysis = QuoteAnalysis(
        inventoryComparison: nil,
        flags: [QuoteAnalysisFlag(rule: .noTotalStated, severity: .medium, explanation: "no total stated", sourceFactPaths: ["total"])],
        checkNotes: [], costRange: nil,
    )
    let analyzedEnvelope = try DocumentCommands.commitQuoteAnalysisIfChanged(
        householdId: householdId, documentId: documentId, analysis: analysis, previousAnalysis: nil, context: context(),
    )
    try store.append([try #require(analyzedEnvelope)])

    document = try store.document(id: documentId)
    #expect(document?.analysis == analysis)
    #expect(document?.vendorRegistration == registration)  // untouched by quote.analyzed
}

/// `DocumentRow.vendorRegistrationJSON`/`analysisJSON` round-trip through a full close-and-reopen
/// of the on-disk database (not just the in-memory store every other test here uses), proving the
/// v10 migration's two new columns persist correctly rather than only ever being exercised fresh.
@Test func vendorRegistrationAndAnalysisPersistAcrossAStoreReopen() throws {
    let path = NSTemporaryDirectory() + "homer-test-\(UUID().uuidString).sqlite"
    defer { try? FileManager.default.removeItem(atPath: path) }

    let householdId = UUID()
    let documentId: UUID
    do {
        let store = try HouseholdStore(path: path)
        let receivedEnvelope = try DocumentCommands.recordDocumentReceived(
            householdId: householdId, moveId: UUID(), sha256: String(repeating: "c", count: 64),
            pageCount: 1, byteCount: 100, channel: .fileImport, receivedAt: Date(), context: context(),
        )
        try store.append([receivedEnvelope])
        guard case .documentReceived(let payload) = receivedEnvelope.event else {
            Issue.record("expected documentReceived")
            return
        }
        documentId = payload.documentId

        let registration = VendorRegistration(
            source: .fmcsaQcmobile, usdot: "1234567", legalName: "Smith Movers LLC", dbaName: nil, mcNumbers: [],
            allowedToOperate: true, operatingStatus: .active,
            authorities: [
                VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
                VendorRegistrationAuthority(kind: .carrierContract, status: .none),
                VendorRegistrationAuthority(kind: .broker, status: .none),
            ],
            householdGoods: nil, outOfServiceOn: nil, safetyRating: nil, checkedAt: Date(),
        )
        let verifiedEnvelope = try DocumentCommands.commitVendorVerification(householdId: householdId, documentId: documentId, registration: registration, context: context())
        try store.append([verifiedEnvelope])
    }

    let reopened = try HouseholdStore(path: path)
    let document = try reopened.document(id: documentId)
    #expect(document?.vendorRegistration?.legalName == "Smith Movers LLC")
}

@Test func documentsFilterByMoveId() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveA = UUID()
    let moveB = UUID()

    let envelopeA = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveA, sha256: String(repeating: "a", count: 64),
        pageCount: 1, byteCount: 100, channel: .fileImport, receivedAt: Date(), context: context(),
    )
    let envelopeB = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveB, sha256: String(repeating: "b", count: 64),
        pageCount: 1, byteCount: 100, channel: .fileImport, receivedAt: Date(), context: context(),
    )
    try store.append([envelopeA, envelopeB])

    let documentsForMoveA = try store.documents(moveId: moveA)
    #expect(documentsForMoveA.count == 1)
    #expect(documentsForMoveA.first?.moveId == moveA)
}

@Test func saveAndFetchAProposalThenUpdateItsStatus() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let documentId = UUID()
    let proposal = Proposal(
        id: UUID(), householdId: householdId, documentId: documentId, moveId: nil, task: "extract_quote",
        model: "claude-sonnet-5", runId: UUID(),
        candidates: [Proposal.Candidate(factPath: "total", displayValue: "$2,450.00", verified: false, reason: "quote not found")],
        arithmeticInconsistency: nil, status: .pending, createdAt: Date(),
    )

    try store.saveProposal(proposal)
    var fetched = try store.proposal(documentId: documentId, task: "extract_quote")
    #expect(fetched?.status == .pending)
    #expect(fetched?.candidates.first?.factPath == "total")

    try store.updateProposalStatus(documentId: documentId, task: "extract_quote", status: .edited)
    fetched = try store.proposal(documentId: documentId, task: "extract_quote")
    #expect(fetched?.status == .edited)
    // The candidates themselves are untouched - only status changes (the model's original
    // suggestion stays in the audit trail).
    #expect(fetched?.candidates.first?.displayValue == "$2,450.00")
}

/// Fix round 1 item 11: a real document has *two* Proposals sharing the same documentId - one
/// from `classify_document`, one from `extract_quote` - saved in that order, exactly like
/// `AppEnvironment.importDocument` actually does it. `proposal(documentId:task:)` must return
/// the one actually asked for, not whichever GRDB happens to fetch first with no `ORDER BY`
/// (which, saved in this order, is always the classify one) - the bug that made "Check this"
/// badges and the inconsistency card unreachable for a real quote.
@Test func proposalLookupReturnsTheRightTaskWhenADocumentHasBothClassifyAndExtractProposals() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let documentId = UUID()

    let classifyProposal = Proposal(
        id: UUID(), householdId: householdId, documentId: documentId, moveId: nil, task: "classify_document",
        model: "claude-haiku-4-5", runId: UUID(),
        candidates: [Proposal.Candidate(factPath: "kind", displayValue: "quote", verified: true, reason: nil)],
        arithmeticInconsistency: nil, status: .committed, createdAt: Date(),
    )
    let extractProposal = Proposal(
        id: UUID(), householdId: householdId, documentId: documentId, moveId: nil, task: "extract_quote",
        model: "claude-sonnet-5", runId: UUID(),
        candidates: [Proposal.Candidate(factPath: "quoteType", displayValue: "binding", verified: false, reason: "needs review")],
        arithmeticInconsistency: ArithmeticCheck(description: "line items vs total", expectedCents: 100, actualCents: 200, toleranceCents: 1, passed: false),
        status: .pending, createdAt: Date(),
    )
    // Saved in the same order the real pipeline does: classify_document first, extract_quote
    // second.
    try store.saveProposal(classifyProposal)
    try store.saveProposal(extractProposal)

    let fetchedExtract = try store.proposal(documentId: documentId, task: "extract_quote")
    #expect(fetchedExtract?.task == "extract_quote")
    #expect(fetchedExtract?.candidates.first?.factPath == "quoteType")
    #expect(fetchedExtract?.arithmeticInconsistency?.passed == false)

    let fetchedClassify = try store.proposal(documentId: documentId, task: "classify_document")
    #expect(fetchedClassify?.task == "classify_document")
    #expect(fetchedClassify?.candidates.first?.factPath == "kind")

    try store.updateProposalStatus(documentId: documentId, task: "extract_quote", status: .edited)
    #expect(try store.proposal(documentId: documentId, task: "extract_quote")?.status == .edited)
    // Updating extract_quote's status must never touch classify_document's own row.
    #expect(try store.proposal(documentId: documentId, task: "classify_document")?.status == .committed)
}

// --- "Questions to send this mover" drafts and sends (docs/briefs/phase-2c-questions-to-
// send.md): message.drafted/message.sent fold into DocumentProjection.messages ------------------

/// The exit criterion's own words: "the projections for both events, and the history order."
/// Two drafts for the same quote, then the first one sent - `messages` keeps both, oldest first,
/// and sending one never touches the other, or anything else already folded onto this document's
/// stream (classification, extraction, a confirmed fact - threaded through `DocumentProjector`
/// exactly like `vendorRegistration`/`analysis` already were).
@Test func messageDraftedAndSentFoldIntoTheDocumentsMessagesHistoryInOrder() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()

    let receivedEnvelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: String(repeating: "a", count: 64),
        pageCount: 4, byteCount: 12345, channel: .shareSheet, receivedAt: Date(), context: context(),
    )
    try store.append([receivedEnvelope])
    guard case .documentReceived(let receivedPayload) = receivedEnvelope.event else {
        Issue.record("expected documentReceived")
        return
    }
    let documentId = receivedPayload.documentId

    // Classify first, so the test can prove a later message.drafted leaves it untouched - the
    // same "nothing else resets" shape `vendorRegistrationJSON`/`analysisJSON` already needed.
    let classification = CommitPolicy.decideClassification(documentId: documentId, kind: .quote, confidence: 0.95)
    let classifiedEnvelope = try DocumentCommands.commitClassification(
        householdId: householdId, documentId: documentId, decision: classification, proposalId: UUID(),
        task: "classify_document", taskVersion: "1", model: "claude-haiku-4-5", runId: UUID(), context: context(),
    )
    try store.append([try #require(classifiedEnvelope)])

    let firstDraftEnvelope = try DocumentCommands.draftMessage(
        householdId: householdId, documentId: documentId, moveId: moveId, vendorName: "Smith Movers LLC",
        subject: "Questions about your quote", body: "Hi Smith Movers LLC,\n\n1. Are you the carrier?\n\nThanks.",
        questionIds: ["broker_only_0"], recipientEmail: nil, userEdited: false, context: context(),
    )
    try store.append([firstDraftEnvelope])
    guard case .messageDrafted(let firstPayload) = firstDraftEnvelope.event else {
        Issue.record("expected messageDrafted")
        return
    }

    var document = try store.document(id: documentId)
    #expect(document?.kind == .quote)  // untouched by message.drafted
    #expect(document?.messages.count == 1)
    #expect(document?.messages.first?.id == firstPayload.messageId)
    #expect(document?.messages.first?.sentAt == nil)
    #expect(document?.messages.first?.subject == "Questions about your quote")
    #expect(document?.messages.first?.questionIds == ["broker_only_0"])

    let secondDraftEnvelope = try DocumentCommands.draftMessage(
        householdId: householdId, documentId: documentId, moveId: moveId, vendorName: "Smith Movers LLC",
        subject: "A follow-up question", body: "Hi Smith Movers LLC,\n\n1. One more thing.\n\nThanks.",
        questionIds: [], recipientEmail: nil, userEdited: false, context: context(),
    )
    try store.append([secondDraftEnvelope])
    guard case .messageDrafted(let secondPayload) = secondDraftEnvelope.event else {
        Issue.record("expected messageDrafted")
        return
    }

    document = try store.document(id: documentId)
    #expect(document?.messages.count == 2)
    #expect(document?.messages.map(\.id) == [firstPayload.messageId, secondPayload.messageId])  // oldest first

    // Sending the *first* draft only updates that one entry's `sentAt`.
    let sentEnvelope = try DocumentCommands.recordMessageSent(
        householdId: householdId, documentId: documentId, messageId: firstPayload.messageId, sentAt: Date(), context: context(),
    )
    try store.append([sentEnvelope])

    document = try store.document(id: documentId)
    #expect(document?.messages.count == 2)
    #expect(document?.messages.first?.id == firstPayload.messageId)
    #expect(document?.messages.first?.sentAt != nil)
    #expect(document?.messages.last?.id == secondPayload.messageId)
    #expect(document?.messages.last?.sentAt == nil)  // the second draft is still unsent
    #expect(document?.kind == .quote)  // still untouched
}

/// `DocumentRow.messagesJSON` round-trips through a full close-and-reopen of the on-disk
/// database, the same proof `vendorRegistrationAndAnalysisPersistAcrossAStoreReopen` gives its
/// own two columns - the v16 migration's new column persists correctly, not just in-memory.
@Test func messagesPersistAcrossAStoreReopen() throws {
    let path = NSTemporaryDirectory() + "homer-test-\(UUID().uuidString).sqlite"
    defer { try? FileManager.default.removeItem(atPath: path) }

    let householdId = UUID()
    let documentId: UUID
    let messageId: UUID
    do {
        let store = try HouseholdStore(path: path)
        let receivedEnvelope = try DocumentCommands.recordDocumentReceived(
            householdId: householdId, moveId: UUID(), sha256: String(repeating: "e", count: 64),
            pageCount: 1, byteCount: 100, channel: .fileImport, receivedAt: Date(), context: context(),
        )
        try store.append([receivedEnvelope])
        guard case .documentReceived(let payload) = receivedEnvelope.event else {
            Issue.record("expected documentReceived")
            return
        }
        documentId = payload.documentId

        let draftEnvelope = try DocumentCommands.draftMessage(
            householdId: householdId, documentId: documentId, moveId: payload.moveId, vendorName: "Smith Movers LLC",
            subject: "Questions about your quote", body: "Hi Smith Movers LLC,\n\nThanks.",
            questionIds: [], recipientEmail: nil, userEdited: false, context: context(),
        )
        try store.append([draftEnvelope])
        guard case .messageDrafted(let draftPayload) = draftEnvelope.event else {
            Issue.record("expected messageDrafted")
            return
        }
        messageId = draftPayload.messageId

        let sentEnvelope = try DocumentCommands.recordMessageSent(
            householdId: householdId, documentId: documentId, messageId: messageId, sentAt: Date(timeIntervalSince1970: 1_790_000_000), context: context(),
        )
        try store.append([sentEnvelope])
    }

    let reopened = try HouseholdStore(path: path)
    let document = try reopened.document(id: documentId)
    #expect(document?.messages.count == 1)
    #expect(document?.messages.first?.id == messageId)
    #expect(document?.messages.first?.sentAt != nil)
}

// --- document blobs through CloudKit (docs/briefs/testflight-document-sync-and-household-
// setup.md): CaptureLifecycleTests's own blob-sync tests, mirrored for documents -------------

/// `CaptureLifecycleTests.makeHouseholdWithOneCapture`'s exact counterpart: a household with one
/// document (event appended, PDF blob encrypted and saved locally, upload queued) on a fresh
/// store/syncer pair sharing `cloud`.
private func makeHouseholdWithOneDocument(cloud: InMemoryCloud, plaintext: Data = Data("%PDF-1.7 a moving quote, allegedly".utf8)) throws -> (
    store: HouseholdStore, syncer: HouseholdSyncer, keyStore: any HouseholdKeyStoring,
    blobStore: DocumentBlobStore, householdId: UUID, moveId: UUID, documentId: UUID, sha256: String,
    hlcGen: HLCGenerator, deviceId: UUID,
) {
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let blobStore = try makeTestDocumentBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStore,
        blobStore: try makeTestBlobStore(), documentBlobStore: blobStore,
    )

    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let householdEnvelopes = try Commands.createHousehold(context: ctx())
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)

    let move = try Commands.createMove(householdId: householdId, originHomeId: UUID(),
        destinationHomeId: UUID(), dateWindow: nil, captureIntent: .quickEstimate, context: ctx())
    try store.append(move)
    let moveId = move[0].streamId
    // `DocumentBlobStore.sha256Hex` ahead of knowing the real documentId
    // (`recordDocumentReceived` derives its own, "slot 0" of the command - `DocumentCommandsTests`
    // pins down the exact two-step derivation a caller needing it early must follow), so the hash
    // committed below is computed the same way `AppEnvironment.ingestDocument` really gets it.
    let sha256 = DocumentBlobStore.sha256Hex(plaintext)

    let receivedEnvelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: plaintext.count,
        channel: .fileImport, receivedAt: Date(), context: ctx(),
    )
    try store.append([receivedEnvelope])
    guard case .documentReceived(let payload) = receivedEnvelope.event else {
        struct Unexpected: Error {}
        throw Unexpected()
    }
    let documentId = payload.documentId

    try blobStore.encryptAndSave(plaintext: plaintext, householdId: householdId, documentId: documentId)
    try store.insertPendingDocumentBlobUpload(documentId: documentId, householdId: householdId, byteCount: plaintext.count)

    return (store, syncer, keyStore, blobStore, householdId, moveId, documentId, sha256, hlcGen, deviceId)
}

/// Upload, download on a second simulated device, and hash verification, all in one flow
/// (exit criteria): device A uploads its document's blob; device B - a fresh store/syncer pair
/// sharing the same fake "cloud" - downloads and decrypts it, and the result's SHA-256 matches
/// what `document.received` committed, proving device B is looking at the actual document
/// content, not merely *some* bytes.
@Test func documentBlobUploadsThenDownloadsOnASecondDeviceWithHashVerification() async throws {
    let cloud = InMemoryCloud()
    let plaintext = Data("%PDF-1.7 the real quote, honest".utf8)
    let (_, syncerA, _, _, householdId, _, documentId, sha256, _, _) = try makeHouseholdWithOneDocument(cloud: cloud, plaintext: plaintext)

    try await syncerA.syncOnce()  // uploads the household key, document.received, and the blob

    let keyStoreB = InMemoryHouseholdKeyStore()
    let storeB = try HouseholdStore()
    let blobStoreB = try makeTestDocumentBlobStore(keyStore: keyStoreB)
    let syncerB = HouseholdSyncer(
        store: storeB, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStoreB,
        blobStore: try makeTestBlobStore(), documentBlobStore: blobStoreB,
    )
    try await syncerB.syncOnce()

    #expect(try storeB.document(id: documentId) != nil)  // the event arrived
    #expect(blobStoreB.hasLocalFile(documentId: documentId))  // ... and so did the blob
    let decrypted = try blobStoreB.decryptedData(householdId: householdId, documentId: documentId)
    #expect(decrypted == plaintext)
    let decryptedHash = SHA256.hash(data: decrypted!).map { String(format: "%02x", $0) }.joined()
    #expect(decryptedHash == sha256)
    #expect(try storeB.document(id: documentId)?.sha256 == sha256)
}

/// SECURITY_BAR item 7 ("a blob that fails to decrypt or authenticate is never treated as
/// plaintext... the app doesn't crash, and other records keep syncing"): a ciphertext that
/// arrives corrupted (bit flip in transit, or a storage fault) must throw, not return garbage
/// that gets shown as the document, and must not stop any other sync work.
@Test func aTamperedDownloadedDocumentBlobFailsToDecryptAndIsNeverTreatedAsPlaintext() async throws {
    let cloud = InMemoryCloud()
    let (_, syncerA, _, _, householdId, _, documentId, _, _, _) = try makeHouseholdWithOneDocument(cloud: cloud)
    try await syncerA.syncOnce()

    let keyStoreB = InMemoryHouseholdKeyStore()
    let storeB = try HouseholdStore()
    let blobStoreB = try makeTestDocumentBlobStore(keyStore: keyStoreB)
    let syncerB = HouseholdSyncer(
        store: storeB, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStoreB,
        blobStore: try makeTestBlobStore(), documentBlobStore: blobStoreB,
    )
    try await syncerB.syncOnce()
    #expect(blobStoreB.hasLocalFile(documentId: documentId))

    // Simulates corruption after the download landed on disk (the same place a flipped bit in
    // transit, or a storage fault, would show up) - one byte in the authentication tag.
    var ciphertext = try blobStoreB.loadCiphertext(documentId: documentId)!
    ciphertext[ciphertext.count - 1] ^= 0xFF
    try blobStoreB.saveDownloadedCiphertext(ciphertext, documentId: documentId)

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        try blobStoreB.decryptedData(householdId: householdId, documentId: documentId)
    }

    // Another sync pass (standing in for "other records keep syncing") still succeeds - a
    // corrupted blob for one document never throws out of `syncOnce` or blocks the pass.
    try await syncerB.syncOnce()
}

/// The wrong-AAD exit criterion, through the full store and transport (not just `BlobCipher`
/// directly, as `BlobCipherTests`/`DocumentBlobStoreTests` already cover): ciphertext sealed for
/// a *different* document's AAD, delivered as if it were this document's own blob, must still
/// fail to decrypt under this document's real id - a ciphertext can never be moved onto another
/// subject's metadata even by going through the whole upload/download round trip.
@Test func aDocumentBlobSealedForADifferentDocumentFailsToDecryptUnderThisOnesAAD() async throws {
    let cloud = InMemoryCloud()
    let (_, syncerA, keyStoreA, _, householdId, _, documentId, _, _, _) = try makeHouseholdWithOneDocument(cloud: cloud)
    try await syncerA.syncOnce()
    let key = try keyStoreA.loadKey(householdId: householdId)!
    let otherDocumentId = UUID()
    let misseal = try BlobCipher.seal(plaintext: Data("wrong subject".utf8), key: key, kind: .document, householdId: householdId, recordId: otherDocumentId)

    let keyStoreB = InMemoryHouseholdKeyStore()
    try keyStoreB.store(key, householdId: householdId)
    let blobStoreB = try makeTestDocumentBlobStore(keyStore: keyStoreB)
    // Simulates `CloudKitSyncTransport.consumeDocumentBlob` having written a mis-sealed
    // ciphertext straight to disk for `documentId` (the AAD check only happens at decrypt time,
    // never at write time - matching `saveDownloadedCiphertext`'s own contract for both kinds).
    try blobStoreB.saveDownloadedCiphertext(misseal, documentId: documentId)

    #expect(throws: BlobCipher.Error.decryptionFailed) {
        try blobStoreB.decryptedData(householdId: householdId, documentId: documentId)
    }
}

/// Deletion propagation (exit criteria): `deletingACapturePropagatesToTheCloudRecordAndToOtherDevices`'s
/// exact counterpart for documents - a device that already has the document (event and blob)
/// purges its local file on learning of the deletion, and a brand-new device never sees the
/// blob record, or any content event, at all. Fix round 1 (M2, security review): the document's
/// own event history is *not* untouched any more - only the content-free `subject.deleted`
/// tombstone survives (`DocumentCommands.deleteDocument`'s own doc comment).
@Test func documentDeletionPropagatesToTheCloudRecordAndToOtherDevices() async throws {
    let cloud = InMemoryCloud()
    let (_, syncer, _, _, householdId, _, documentId, _, hlcGen, deviceId) = try makeHouseholdWithOneDocument(cloud: cloud)
    try await syncer.syncOnce()

    // A second device catches up *before* the deletion, so it genuinely has the document's event
    // and its blob, locally.
    let observerKeyStore = InMemoryHouseholdKeyStore()
    let observerStore = try HouseholdStore()
    let observerBlobStore = try makeTestDocumentBlobStore(keyStore: observerKeyStore)
    let observerSyncer = HouseholdSyncer(
        store: observerStore, transport: InMemorySyncTransport(cloud: cloud), keyStore: observerKeyStore,
        blobStore: try makeTestBlobStore(), documentBlobStore: observerBlobStore,
    )
    try await observerSyncer.syncOnce()
    #expect(try observerStore.document(id: documentId) != nil)
    #expect(observerBlobStore.hasLocalFile(documentId: documentId))

    try syncer.deleteDocument(householdId: householdId, documentId: documentId, context: CommandContext(deviceId: deviceId, hlc: hlcGen.now()))
    try await syncer.syncOnce()  // propagates the blob deletion and the purged `document.received`'s own event deletion.

    #expect(try await InMemorySyncTransport(cloud: cloud).downloadDocumentBlob(documentId: documentId) == nil)

    // The observer device re-syncs, learns of the deletion it didn't initiate, and must purge
    // its local ciphertext file too.
    try await observerSyncer.syncOnce()
    #expect(!observerBlobStore.hasLocalFile(documentId: documentId))
    #expect(try observerStore.document(id: documentId) == nil)  // projection row gone too

    // A brand new (third) device, syncing from scratch, never sees a blob record for it, or
    // `document.received` itself, at all - proving the cloud's own records are really gone, not
    // just locally hidden. Only the content-free tombstone survives (fix round 1, M2).
    let freshStore = try HouseholdStore()
    let freshBlobStore = try makeTestDocumentBlobStore()
    let freshSyncer = HouseholdSyncer(
        store: freshStore, transport: InMemorySyncTransport(cloud: cloud), keyStore: InMemoryHouseholdKeyStore(),
        blobStore: try makeTestBlobStore(), documentBlobStore: freshBlobStore,
    )
    try await freshSyncer.syncOnce()
    #expect(!freshBlobStore.hasLocalFile(documentId: documentId))
    #expect(try freshStore.document(id: documentId) == nil)
    let freshEvents = try freshStore.envelopes(streamId: documentId).map(\.event)
    #expect(!freshEvents.contains { if case .documentReceived = $0 { return true } else { return false } })
    #expect(freshEvents.contains { if case .subjectDeleted = $0 { return true } else { return false } })
}

/// Fix round 1 (notes, security review): `HouseholdSyncer.status` must not say "synced" while a
/// document blob is still genuinely pending upload, even when every *event* has already synced
/// cleanly - isolates the document-blob-only case (no pending events, no pending capture blobs)
/// so this actually exercises the fix rather than merely overlapping with the pending-events
/// check that already existed.
@Test func statusIsSyncingWhileADocumentBlobUploadIsStillPendingEvenWithNoPendingEvents() async throws {
    let cloud = InMemoryCloud()
    let keyStore = InMemoryHouseholdKeyStore()
    let store = try HouseholdStore()
    let blobStore = try makeTestDocumentBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: cloud), keyStore: keyStore,
        blobStore: try makeTestBlobStore(), documentBlobStore: blobStore,
    )
    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let householdEnvelopes = try Commands.createHousehold(context: ctx())
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)

    let receivedEnvelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: UUID(), sha256: String(repeating: "a", count: 64), pageCount: 1, byteCount: 10,
        channel: .fileImport, receivedAt: Date(), context: ctx(),
    )
    try store.append([receivedEnvelope])
    guard case .documentReceived(let payload) = receivedEnvelope.event else {
        struct Unexpected: Error {}
        throw Unexpected()
    }
    // Pending-upload bookkeeping exists, but no local blob file was ever written - the "missing
    // file" case `uploadPendingDocumentBlobs` already handles by leaving the row `pendingUpload`
    // forever, rather than ever resolving it either way.
    try store.insertPendingDocumentBlobUpload(documentId: payload.documentId, householdId: householdId, byteCount: 10)

    try await syncer.syncOnce()  // events + key upload fine; the document blob stays pending (no file to upload).

    #expect(try store.pendingEnvelopes().isEmpty)
    #expect(await syncer.status == .syncing)
}

/// Fix round 1 item M2 (security review): the full privacy-deletion promise, not just the blob -
/// a document with *every* content-bearing event type (classification, extraction, a confirmed
/// fact, vendor verification, analysis), a Proposal and an attempt row, all gone after deletion -
/// locally, through a sync pass, and in the fake cloud a brand-new device would see.
@Test func documentDeletionRemovesEveryContentBearingRowAndEventLocallyAndInTheFakeCloud() async throws {
    let cloud = InMemoryCloud()
    let plaintext = Data("%PDF-1.7 a fully-processed quote".utf8)
    let (store, syncer, _, blobStore, householdId, moveId, documentId, _, hlcGen, deviceId) = try makeHouseholdWithOneDocument(cloud: cloud, plaintext: plaintext)
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    // Attempt tracking - as real as `AppEnvironment.ingestDocument` would leave it.
    try store.beginImportAttempt(documentId: documentId, householdId: householdId, sha256: DocumentBlobStore.sha256Hex(plaintext))
    try store.beginProcessingAttempt(documentId: documentId, householdId: householdId)

    // Classification.
    let classification = CommitPolicy.decideClassification(documentId: documentId, kind: .quote, confidence: 0.95)
    let classifyProposal = Proposal(
        id: UUID(), householdId: householdId, documentId: documentId, moveId: moveId, task: "classify_document",
        model: "claude-haiku-4-5", runId: UUID(), candidates: [], arithmeticInconsistency: nil, status: .committed, createdAt: Date(),
    )
    try store.saveProposal(classifyProposal)
    let classifiedEnvelope = try DocumentCommands.commitClassification(
        householdId: householdId, documentId: documentId, decision: classification, proposalId: classifyProposal.id,
        task: "classify_document", taskVersion: "1", model: "claude-haiku-4-5", runId: UUID(), context: ctx(),
    )
    try store.append([try #require(classifiedEnvelope)])

    // Extraction.
    let extraction = QuoteExtraction(
        vendor: QuoteVendor(name: nil, usdot: nil, mcNumber: nil, role: SourcedVendorRole(value: .carrier, span: nil)),
        quoteType: SourcedQuoteType(value: .binding, span: nil), total: nil, lineItems: [], includedServices: [],
        excludedServices: [], inventory: [], basis: SourcedQuoteBasis(value: .unknown, span: nil),
        estimatedWeightLb: nil, estimatedVolumeCuFt: nil, valuation: SourcedValuationType(value: .unknown, span: nil),
        pickupWindow: nil, deliveryWindow: nil, deposit: nil, cancellationTerms: nil,
    )
    let extractionDecision = CommitPolicy.decideQuoteExtraction(documentId: documentId, extraction: extraction, sourceText: "irrelevant")
    let extractProposal = Proposal(
        id: UUID(), householdId: householdId, documentId: documentId, moveId: moveId, task: "extract_quote",
        model: "claude-sonnet-5", runId: UUID(), candidates: extractionDecision.reviewItems, arithmeticInconsistency: nil,
        status: extractionDecision.proposalStatus, createdAt: Date(),
    )
    try store.saveProposal(extractProposal)
    let extractedEnvelope = try DocumentCommands.commitQuoteExtraction(
        householdId: householdId, documentId: documentId, decision: extractionDecision, proposalId: extractProposal.id,
        task: "extract_quote", taskVersion: "1", model: "claude-sonnet-5", runId: UUID(), context: ctx(),
    )
    try store.append([extractedEnvelope])

    // A confirmed fact.
    let candidate = Proposal.Candidate(factPath: "total", displayValue: "$2,450.00", verified: false, reason: "quote not found")
    let confirmedEnvelope = try DocumentCommands.confirmQuoteFact(
        householdId: householdId, documentId: documentId, candidate: candidate, task: "extract_quote",
        model: "claude-sonnet-5", runId: UUID(), context: ctx(),
    )
    try store.append([confirmedEnvelope])

    // Vendor verification.
    let registration = VendorRegistration(
        source: .fmcsaQcmobile, usdot: "1234567", legalName: "Smith Movers LLC", dbaName: nil, mcNumbers: [],
        allowedToOperate: true, operatingStatus: .active,
        authorities: [
            VendorRegistrationAuthority(kind: .carrierCommon, status: .active),
            VendorRegistrationAuthority(kind: .carrierContract, status: .none),
            VendorRegistrationAuthority(kind: .broker, status: .none),
        ],
        householdGoods: nil, outOfServiceOn: nil, safetyRating: nil, checkedAt: Date(timeIntervalSince1970: 1_790_000_000),
    )
    let verifiedEnvelope = try DocumentCommands.commitVendorVerification(householdId: householdId, documentId: documentId, registration: registration, context: ctx())
    try store.append([verifiedEnvelope])

    // Analysis.
    let analysis = QuoteAnalysis(
        inventoryComparison: nil,
        flags: [QuoteAnalysisFlag(rule: .noTotalStated, severity: .medium, explanation: "no total stated", sourceFactPaths: ["total"])],
        checkNotes: [], costRange: nil,
    )
    let analyzedEnvelope = try DocumentCommands.commitQuoteAnalysisIfChanged(householdId: householdId, documentId: documentId, analysis: analysis, previousAnalysis: nil, context: ctx())
    try store.append([try #require(analyzedEnvelope)])

    // Sanity: every content-bearing piece is genuinely there before deletion.
    #expect(try store.document(id: documentId)?.vendorRegistration == registration)
    #expect(try store.proposal(documentId: documentId, task: "classify_document") != nil)
    #expect(try store.proposal(documentId: documentId, task: "extract_quote") != nil)
    #expect(try store.documentProcessingAttempts(documentId: documentId) != nil)
    #expect(try store.envelopes(streamId: documentId).count == 6)  // received, classified, extracted, fact_confirmed, vendor_verified, analyzed

    try await syncer.syncOnce()  // uploads everything above.

    try syncer.deleteDocument(householdId: householdId, documentId: documentId, context: ctx())

    // Locally: only the tombstone event survives; everything content-bearing is gone.
    let remainingEvents = try store.envelopes(streamId: documentId).map(\.event)
    #expect(remainingEvents.count == 1)
    #expect(remainingEvents.allSatisfy { if case .subjectDeleted = $0 { return true } else { return false } })
    #expect(try store.document(id: documentId) == nil)
    #expect(try store.proposal(documentId: documentId, task: "classify_document") == nil)
    #expect(try store.proposal(documentId: documentId, task: "extract_quote") == nil)
    #expect(try store.documentProcessingAttempts(documentId: documentId) == nil)
    #expect(!blobStore.hasLocalFile(documentId: documentId))

    try await syncer.syncOnce()  // propagates every event deletion and the blob deletion.

    // In the fake cloud: a brand-new device, syncing from scratch, sees only the tombstone - no
    // classification, extraction, confirmed fact, vendor verification or analysis, and no blob.
    let freshStore = try HouseholdStore()
    let freshBlobStore = try makeTestDocumentBlobStore()
    let freshSyncer = HouseholdSyncer(
        store: freshStore, transport: InMemorySyncTransport(cloud: cloud), keyStore: InMemoryHouseholdKeyStore(),
        blobStore: try makeTestBlobStore(), documentBlobStore: freshBlobStore,
    )
    try await freshSyncer.syncOnce()
    let freshEvents = try freshStore.envelopes(streamId: documentId).map(\.event)
    #expect(freshEvents.count == 1)
    #expect(freshEvents.allSatisfy { if case .subjectDeleted = $0 { return true } else { return false } })
    #expect(try freshStore.document(id: documentId) == nil)
    #expect(!freshBlobStore.hasLocalFile(documentId: documentId))
}

/// Fix round 1 item L5 (security review): re-sharing the exact same content after its original
/// document was deleted must never collide with the already-tombstoned stream -
/// `HouseholdStore.documentReceivedCommandId` gives it a genuinely new identity instead, and a
/// real import under that new id actually succeeds.
@Test func documentReceivedCommandIdGivesAFreshIdAfterTheOriginalWasDeleted() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let moveId = UUID()
    let sha256 = String(repeating: "d", count: 64)

    let firstCommandId = try store.documentReceivedCommandId(sha256: sha256, householdId: householdId, householdKey: nil)
    let firstDocumentId = DeterministicID.derive(from: firstCommandId, index: 0)
    let receivedEnvelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 10, channel: .fileImport, receivedAt: Date(),
        context: CommandContext(commandId: firstCommandId, deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([receivedEnvelope])
    #expect(try store.document(id: firstDocumentId) != nil)

    // Before deletion: the ordinary idempotent-import behavior - the exact same content always
    // resolves to the exact same id, so a crash-recovery retry of the original import can never
    // duplicate it.
    #expect(try store.documentReceivedCommandId(sha256: sha256, householdId: householdId, householdKey: nil) == firstCommandId)

    let deleteEnvelope = try DocumentCommands.deleteDocument(
        householdId: householdId, documentId: firstDocumentId, context: CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([deleteEnvelope])
    #expect(try store.document(id: firstDocumentId) == nil)
    #expect(try store.isDocumentTombstoned(documentId: firstDocumentId))

    // After deletion: the same content now gets a genuinely different id - never collides with
    // the tombstoned stream.
    let afterDeleteCommandId = try store.documentReceivedCommandId(sha256: sha256, householdId: householdId, householdKey: nil)
    #expect(afterDeleteCommandId != firstCommandId)
    let afterDeleteDocumentId = DeterministicID.derive(from: afterDeleteCommandId, index: 0)
    #expect(afterDeleteDocumentId != firstDocumentId)
    #expect(try !store.isDocumentTombstoned(documentId: afterDeleteDocumentId))

    // A real re-import under that new id actually succeeds - no invisible orphan, a genuine live
    // document.
    let reimportEnvelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: moveId, sha256: sha256, pageCount: 1, byteCount: 10, channel: .fileImport, receivedAt: Date(),
        context: CommandContext(commandId: afterDeleteCommandId, deviceId: UUID(), hlcGenerator: HLCGenerator()),
    )
    try store.append([reimportEnvelope])
    #expect(try store.document(id: afterDeleteDocumentId) != nil)
}

/// Fix round 1 item L1 (security review): an oversized ciphertext - larger than the committed
/// `byteCount` plus the GCM overhead would ever allow - is never written to disk, through
/// `HouseholdSyncer.consumeDocumentBlobCiphertext` (the fake transport's own path, since
/// `InMemorySyncTransport` hands over `Data` directly with no file to check first the way
/// `CloudKitSyncTransport.consumeDocumentBlob`'s metadata-only check does). A document with no
/// local blob file at all yet - the ordinary "this device hasn't downloaded it" case - so the
/// only reason the file stays missing afterward is the size check, not a pre-existing local copy.
@Test func anOversizedDocumentBlobCiphertextIsNeverWrittenToDisk() async throws {
    let store = try HouseholdStore()
    let keyStore = InMemoryHouseholdKeyStore()
    let blobStore = try makeTestDocumentBlobStore(keyStore: keyStore)
    let syncer = HouseholdSyncer(
        store: store, transport: InMemorySyncTransport(cloud: InMemoryCloud()), keyStore: keyStore,
        blobStore: try makeTestBlobStore(), documentBlobStore: blobStore,
    )
    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let householdEnvelopes = try Commands.createHousehold(context: ctx())
    try store.append(householdEnvelopes)
    let householdId = householdEnvelopes[0].householdId
    try keyStore.store(SymmetricKey(size: .bits256), householdId: householdId)

    // A committed document with a small byteCount - well under what `BlobSizeLimit` would ever
    // allow for it - but no local blob file at all yet.
    let receivedEnvelope = try DocumentCommands.recordDocumentReceived(
        householdId: householdId, moveId: UUID(), sha256: String(repeating: "a", count: 64), pageCount: 1, byteCount: 35,
        channel: .fileImport, receivedAt: Date(), context: ctx(),
    )
    try store.append([receivedEnvelope])
    guard case .documentReceived(let payload) = receivedEnvelope.event else {
        struct Unexpected: Error {}
        throw Unexpected()
    }
    let documentId = payload.documentId
    #expect(!blobStore.hasLocalFile(documentId: documentId))

    // Far larger than 35 bytes plus `BlobSizeLimit.gcmOverheadBytes` could ever allow.
    let oversizedCiphertext = Data(repeating: 0, count: 10_000)
    try syncer.consumeDocumentBlobCiphertext(documentId: documentId, ciphertext: oversizedCiphertext)

    #expect(!blobStore.hasLocalFile(documentId: documentId))
}

/// Quota exceeded and retry (exit criteria): `quotaExceededKeepsTheBlobLocalAndSurfacesStatusThenRetriesSuccessfully`'s
/// exact counterpart for documents.
@Test func documentQuotaExceededKeepsTheBlobLocalAndSurfacesStatusThenRetriesSuccessfully() async throws {
    let cloud = InMemoryCloud()
    cloud.setQuotaRemainingBytes(5)  // smaller than the blob about to be uploaded
    let (_, syncer, _, blobStore, _, _, documentId, _, _, _) = try makeHouseholdWithOneDocument(cloud: cloud)

    try await syncer.syncOnce()

    #expect(await syncer.status == .quotaExceeded)
    #expect(blobStore.hasLocalFile(documentId: documentId))  // kept locally, not lost
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadDocumentBlob(documentId: documentId) == nil)

    // Space frees up; the same pending upload is retried like any other, with no special action
    // needed from the caller.
    cloud.setQuotaRemainingBytes(nil)
    try await syncer.syncOnce()

    #expect(await syncer.status != .quotaExceeded)
    #expect(try await InMemorySyncTransport(cloud: cloud).downloadDocumentBlob(documentId: documentId) != nil)
}
