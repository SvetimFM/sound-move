import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// --- fixtures ----------------------------------------------------------------------------------

private func proposeItem(
    ref: String, label: String = "Item", category: ItemCategory = .furniture, quantity: Int = 1,
    quantityIsEstimate: Bool = false, confidence: Double = 0.8, basis: WalkthroughStep.Basis = .seen,
    basisReason: String? = nil, frameIndex: Int? = 0, boundingBox: BoundingBox? = nil, refines: String? = nil,
) -> WalkthroughStep.Action {
    .proposeItem(
        WalkthroughStep.ProposeItem(
            ref: ref, label: label, category: category, quantity: quantity, quantityIsEstimate: quantityIsEstimate,
            volume: VolumeRange(lowCuFt: 1, highCuFt: 2, confidence: 0.5, method: "test"),
            weight: WeightRange(lowLb: 1, highLb: 2, confidence: 0.5, method: "test"), dimensionRange: nil,
            fragile: false, disassemblyNotes: nil, confidence: confidence, basis: basis, basisReason: basisReason,
            frameReference: frameIndex.map { WalkthroughStep.FrameReference(frameIndex: $0, boundingBox: boundingBox) }, refines: refines,
        )
    )
}

private func guideAction(
    id: String, kind: WalkthroughStep.GuidanceKind = .zoomIn, target: String, reason: String = "reason",
    priority: WalkthroughStep.GuidancePriority = .normal, frameIndex: Int? = nil,
) -> WalkthroughStep.Action {
    .guide(
        WalkthroughStep.Guide(
            id: id, kind: kind, target: target, reason: reason,
            frameReference: frameIndex.map { WalkthroughStep.FrameReference(frameIndex: $0, boundingBox: nil) }, priority: priority,
        )
    )
}

private func askUserAction(id: String, question: String = "Question?", options: [String] = ["Yes", "No"], aboutRef: String? = nil) -> WalkthroughStep.Action {
    .askUser(WalkthroughStep.AskUser(id: id, question: question, options: options, aboutRef: aboutRef))
}

private func noteAction(_ text: String) -> WalkthroughStep.Action {
    .note(WalkthroughStep.Note(text: text))
}

private func roomStatusAction(_ coverage: WalkthroughStep.Coverage, remaining: [String] = [], summary: String = "summary") -> WalkthroughStep.Action {
    .roomStatus(WalkthroughStep.RoomStatus(coverage: coverage, remainingAreas: remaining, summary: summary))
}

private func apply(_ session: WalkthroughSession, _ actions: [WalkthroughStep.Action], keyframeIdsByFrameIndex: [Int: UUID] = [:]) -> WalkthroughSession {
    WalkthroughSessionEngine.applyStepResult(session, output: WalkthroughStep.Output(actions: actions), keyframeIdsByFrameIndex: keyframeIdsByFrameIndex)
}

private func freshSession() -> WalkthroughSession {
    WalkthroughSessionEngine.start(roomKind: .living, roomLabel: "Living room")
}

// --- refines -------------------------------------------------------------------------------------

@Test func refinesReplacesTheEarlierProposalInPlace() {
    var session = apply(freshSession(), [proposeItem(ref: "a", quantity: 1), proposeItem(ref: "b", quantity: 1)])
    #expect(session.items.map(\.ref) == ["a", "b"])

    session = apply(session, [proposeItem(ref: "a-2", quantity: 3, refines: "a")])

    #expect(session.items.map(\.ref) == ["a-2", "b"])
    #expect(session.items[0].quantity == 3)
}

@Test func refinesWithAnUnknownTargetFallsBackToAnAppend() {
    let session = apply(freshSession(), [proposeItem(ref: "a", quantity: 1, refines: "does-not-exist")])
    #expect(session.items.map(\.ref) == ["a"])
}

@Test func refinesCarriesTheNewBasisAndBasisReason() {
    var session = apply(freshSession(), [proposeItem(ref: "a", quantity: 1, basis: .seen)])
    session = apply(session, [proposeItem(ref: "a-2", quantity: 1, basis: .inferred, basisReason: "closed drawer", refines: "a")])

    #expect(session.items[0].basis == .inferred)
    #expect(session.items[0].basisReason == "closed drawer")
}

// --- dedupe by ref ---------------------------------------------------------------------------------

@Test func sameRefWithNoRefinesUpdatesInPlaceRatherThanDuplicating() {
    var session = apply(freshSession(), [proposeItem(ref: "a", label: "Sofa", quantity: 1)])
    session = apply(session, [proposeItem(ref: "a", label: "Sofa", quantity: 1, confidence: 0.95)])

    #expect(session.items.count == 1)
    #expect(session.items[0].confidence == 0.95)
}

// --- guidance queue: ordering and the no-nag rule ---------------------------------------------------

@Test func activeGuidancePrefersHighestPriorityThenNewest() {
    var session = apply(freshSession(), [guideAction(id: "g1", target: "the closet", priority: .normal)])
    session = apply(session, [guideAction(id: "g2", target: "the bookshelf", priority: .high)])
    session = apply(session, [guideAction(id: "g3", target: "under the bed", priority: .high)])

    // Both g2 and g3 are high priority; g3 arrived in a later step, so it wins.
    #expect(session.activeGuidance?.id == "g3")
}

@Test func activeGuidanceIgnoresDoneOrSkippedEntries() {
    var session = apply(freshSession(), [guideAction(id: "g1", target: "the closet", priority: .high)])
    session = WalkthroughSessionEngine.markGuidanceDone(session, guidanceId: "g1")

    #expect(session.activeGuidance == nil)
}

@Test func aSkippedTargetIsNeverShownAgainEvenUnderANewId() {
    var session = apply(freshSession(), [guideAction(id: "g1", target: "the closet", priority: .high)])
    session = WalkthroughSessionEngine.markGuidanceSkipped(session, guidanceId: "g1")

    // The model asks again, under a fresh id, for the same target (maybe differently cased).
    session = apply(session, [guideAction(id: "g2", target: "The Closet", priority: .high)])

    #expect(session.guidance.contains { $0.id == "g2" } == false)
    #expect(session.activeGuidance == nil)
}

@Test func aRepeatedGuidanceIdUpdatesInPlaceRatherThanDuplicating() {
    var session = apply(freshSession(), [guideAction(id: "g1", target: "the closet", priority: .normal, frameIndex: 0)])
    session = apply(session, [guideAction(id: "g1", target: "the closet", priority: .normal, frameIndex: 1)], keyframeIdsByFrameIndex: [1: UUID()])

    #expect(session.guidance.count == 1)
    #expect(session.guidance[0].frameReference?.frameIndex == 1)
}

// --- questions and answers --------------------------------------------------------------------------

@Test func askUserBecomesAPendingQuestionAndAnsweringRemovesIt() {
    var session = apply(freshSession(), [askUserAction(id: "q1", question: "Is this coming with you?", options: ["Yes", "No"])])
    #expect(session.activeQuestion?.id == "q1")

    session = WalkthroughSessionEngine.answerQuestion(session, questionId: "q1", answer: "No")

    #expect(session.activeQuestion == nil)
    #expect(session.answers == [WalkthroughStep.Answer(questionId: "q1", question: "Is this coming with you?", answer: "No")])
}

@Test func anAlreadyAnsweredQuestionIsNeverAskedAgain() {
    var session = apply(freshSession(), [askUserAction(id: "q1")])
    session = WalkthroughSessionEngine.answerQuestion(session, questionId: "q1", answer: "Yes")
    session = apply(session, [askUserAction(id: "q1")])

    #expect(session.pendingQuestions.isEmpty)
    #expect(session.answers.count == 1)
}

@Test func answeringAnUnknownQuestionIdIsANoOp() {
    let session = WalkthroughSessionEngine.answerQuestion(freshSession(), questionId: "does-not-exist", answer: "Yes")
    #expect(session.answers.isEmpty)
}

// --- notes round trip ------------------------------------------------------------------------------

@Test func notesAccumulateAndRoundTripVerbatimIntoTheNextStepsInput() {
    var session = apply(freshSession(), [noteAction("The closet door was closed.")])
    session = WalkthroughSessionEngine.addFrame(session, data: "base64", keyframeId: UUID())

    let begun = WalkthroughSessionEngine.beginStep(session, now: Date())
    #expect(begun?.request.input.notes == ["The closet door was closed."])
}

@Test func blankNotesAreDropped() {
    let session = apply(freshSession(), [noteAction("   ")])
    #expect(session.notes.isEmpty)
}

// --- cadence --------------------------------------------------------------------------------------

@Test func beginStepReturnsNilWithNoPendingFrames() {
    #expect(WalkthroughSessionEngine.beginStep(freshSession(), now: Date()) == nil)
}

@Test func beginStepSendsImmediatelyOnTheFirstFrame() {
    let session = WalkthroughSessionEngine.addFrame(freshSession(), data: "base64", keyframeId: UUID())
    let begun = WalkthroughSessionEngine.beginStep(session, now: Date())

    #expect(begun != nil)
    #expect(begun?.session.isStepInFlight == true)
    #expect(begun?.session.pendingFrames.isEmpty == true)
}

@Test func beginStepRefusesASecondStepAlreadyInFlight() {
    var session = WalkthroughSessionEngine.addFrame(freshSession(), data: "base64", keyframeId: UUID())
    let begun = WalkthroughSessionEngine.beginStep(session, now: Date())
    session = begun!.session
    session = WalkthroughSessionEngine.addFrame(session, data: "base64-2", keyframeId: UUID())

    #expect(WalkthroughSessionEngine.beginStep(session, now: Date()) == nil)
}

@Test func beginStepWaitsOutTheMinimumIntervalBetweenSteps() {
    let start = Date()
    var session = WalkthroughSessionEngine.addFrame(freshSession(), data: "base64", keyframeId: UUID())
    let first = WalkthroughSessionEngine.beginStep(session, now: start)!
    session = WalkthroughSessionEngine.applyStepResult(first.session, output: WalkthroughStep.Output(actions: []), keyframeIdsByFrameIndex: [:])
    session = WalkthroughSessionEngine.addFrame(session, data: "base64-2", keyframeId: UUID())

    // Too soon.
    #expect(WalkthroughSessionEngine.beginStep(session, now: start.addingTimeInterval(1)) == nil)
    // At the threshold.
    #expect(WalkthroughSessionEngine.beginStep(session, now: start.addingTimeInterval(2)) != nil)
}

@Test func failStepRequeuesTheFramesItSentAheadOfNewOnes() {
    let frameId = UUID()
    var session = WalkthroughSessionEngine.addFrame(freshSession(), data: "sent", keyframeId: frameId)
    let begun = WalkthroughSessionEngine.beginStep(session, now: Date())!
    session = begun.session
    session = WalkthroughSessionEngine.addFrame(session, data: "captured-during-the-call", keyframeId: UUID())

    session = WalkthroughSessionEngine.failStep(session, request: begun.request)

    #expect(session.isStepInFlight == false)
    #expect(session.pendingFrames.map(\.data) == ["sent", "captured-during-the-call"])
}

// --- conversion to InventoryProposal: keeping flags and badges --------------------------------------

private func buildProposal(
    _ session: WalkthroughSession, missingKeyframeIds: Set<UUID> = [], carriedForwardMeasured: [InventoryProposal.Candidate] = [],
) -> InventoryProposal {
    WalkthroughSessionEngine.buildInventoryProposal(
        session, householdId: UUID(), homeId: UUID(), roomId: UUID(), model: "fake", runId: UUID(),
        createdAt: Date(), missingKeyframeIds: missingKeyframeIds, carriedForwardMeasured: carriedForwardMeasured,
    )
}

// Fix round 1 finding 1 (ADR-0009 "only keyframes that support a confirmed item are kept, as
// encrypted captures"): `buildInventoryProposal` itself must never persist anything - a `.seen`
// candidate's evidence comes back as `pendingKeyframeId`, in memory only, with `seenIn`/`images`
// staying empty regardless of whether the user goes on to confirm or reject it. Persisting only
// happens later, through `InventoryProposal.resolvingPendingCapture` (below), called from the
// confirm path and nowhere else.
@Test func buildInventoryProposalCarriesBasisThroughAsAPendingKeyframeNeverEagerlyPersisted() {
    let keyframeId = UUID()
    var session = apply(freshSession(), [proposeItem(ref: "a", label: "Sofa", quantity: 1, basis: .seen, frameIndex: 0, boundingBox: BoundingBox(x: 0.1, y: 0.1, width: 0.2, height: 0.2))], keyframeIdsByFrameIndex: [0: keyframeId])
    session = apply(session, [proposeItem(ref: "b", label: "Winter coats", quantity: 1, basis: .inferred, basisReason: "closet was closed", frameIndex: nil)])

    let proposal = buildProposal(session)

    #expect(proposal.task == "walkthrough_step")
    #expect(proposal.images.isEmpty)

    let sofa = proposal.candidates.first { $0.label == "Sofa" }
    #expect(sofa?.basis == .seen)
    #expect(sofa?.pendingKeyframeId == keyframeId)
    #expect(sofa?.pendingBoundingBox == BoundingBox(x: 0.1, y: 0.1, width: 0.2, height: 0.2))
    #expect(sofa?.seenIn.isEmpty == true)
    #expect(sofa?.evidenceMissing == false)
    #expect(sofa?.status == .pending)

    let coats = proposal.candidates.first { $0.label == "Winter coats" }
    #expect(coats?.basis == .inferred)
    #expect(coats?.basisReason == "closet was closed")
    #expect(coats?.pendingKeyframeId == nil)
    #expect(coats?.seenIn.isEmpty == true)
}

// A rejected (or simply never-reviewed) candidate's keyframe is never persisted: nothing in
// `buildInventoryProposal` itself ever calls out to persist anything, and `rejectInventoryCandidate`
// (AppEnvironment) only ever flips `status`, never touches `pendingKeyframeId` - so the only way a
// walkthrough keyframe is ever turned into a real capture is the confirm path tested below.
@Test func aRejectedCandidatesPendingKeyframeIsNeverTurnedIntoACapture() {
    let keyframeId = UUID()
    let session = apply(freshSession(), [proposeItem(ref: "a", label: "Sofa", quantity: 1, basis: .seen, frameIndex: 0)], keyframeIdsByFrameIndex: [0: keyframeId])
    var proposal = buildProposal(session)
    let candidateId = proposal.candidates[0].id

    proposal.candidates[0].status = .rejected // mirrors AppEnvironment.rejectInventoryCandidate exactly.

    #expect(proposal.candidates[0].pendingKeyframeId == keyframeId)
    #expect(proposal.images.isEmpty)
    // Only a real confirm (`resolvingPendingCapture`, driven by `AppEnvironment.
    // confirmInventoryCandidate`) ever clears `pendingKeyframeId`/populates `images` - a rejected
    // candidate's own id is never passed to it, so this stays exactly as `buildProposal` built it.
    #expect(proposal.index(ofCandidateId: candidateId) != nil)
}

// A confirmed item's keyframe *is* persisted: `resolvingPendingCapture` is what
// `AppEnvironment.confirmInventoryCandidate` calls once it has actually written the keyframe's
// bytes as a real encrypted capture - this is the pure half of that confirm path.
@Test func resolvingPendingCaptureTurnsAConfirmedCandidatesPendingKeyframeIntoARealSeenInEntry() {
    let keyframeId = UUID()
    let session = apply(freshSession(), [proposeItem(ref: "a", label: "Sofa", quantity: 1, basis: .seen, frameIndex: 0, boundingBox: BoundingBox(x: 0.2, y: 0.2, width: 0.1, height: 0.1))], keyframeIdsByFrameIndex: [0: keyframeId])
    let proposal = buildProposal(session)
    let candidateId = proposal.candidates[0].id
    let captureId = UUID()
    let takenAt = Date()

    let resolved = proposal.resolvingPendingCapture(candidateId: candidateId, captureId: captureId, takenAt: takenAt)

    #expect(resolved.images.map(\.captureId) == [captureId])
    let candidate = resolved.candidates[0]
    #expect(candidate.pendingKeyframeId == nil)
    #expect(candidate.seenIn.first?.imageIndex == 0)
    #expect(candidate.seenIn.first?.boundingBox == BoundingBox(x: 0.2, y: 0.2, width: 0.1, height: 0.1))
}

@Test func resolvingPendingCaptureIsANoOpForACandidateWithNoPendingKeyframe() {
    let session = apply(freshSession(), [proposeItem(ref: "a", label: "Winter coats", quantity: 1, basis: .inferred, basisReason: "closed closet", frameIndex: nil)])
    let proposal = buildProposal(session)
    let candidateId = proposal.candidates[0].id

    let resolved = proposal.resolvingPendingCapture(candidateId: candidateId, captureId: UUID(), takenAt: Date())

    #expect(resolved == proposal)
}

// --- finding 2: a missing/evicted referenced keyframe is flagged, never silently "seen" ------------

@Test func aMissingReferencedKeyframeIsFlaggedEvidenceMissingRatherThanSilentlySeen() {
    let keyframeId = UUID()
    // Lead clarification (fix round 1): the flag keys off a missing/evicted *frame*, never a
    // missing box - this item has a frame reference and no box, which is the normal "seen, but
    // an amorphous pile with no meaningful box" shape.
    let session = apply(freshSession(), [proposeItem(ref: "a", label: "Sofa", quantity: 1, basis: .seen, frameIndex: 0, boundingBox: nil)], keyframeIdsByFrameIndex: [0: keyframeId])

    let proposal = buildProposal(session, missingKeyframeIds: [keyframeId])

    let candidate = proposal.candidates[0]
    #expect(candidate.evidenceMissing == true)
    #expect(candidate.pendingKeyframeId == nil)
    #expect(candidate.status == .pending)
}

@Test func aSeenItemWithAFrameButNoBoxIsNotFlaggedMissingEvidence() {
    let keyframeId = UUID()
    let session = apply(freshSession(), [proposeItem(ref: "a", label: "Loose clothes", quantity: 1, basis: .seen, frameIndex: 0, boundingBox: nil)], keyframeIdsByFrameIndex: [0: keyframeId])

    let proposal = buildProposal(session)

    let candidate = proposal.candidates[0]
    #expect(candidate.evidenceMissing == false)
    #expect(candidate.pendingKeyframeId == keyframeId)
    #expect(candidate.pendingBoundingBox == nil)
}

@Test func anInferredItemIsNeverFlaggedEvidenceMissingEvenWithNoKeyframe() {
    let session = apply(freshSession(), [proposeItem(ref: "a", label: "Winter coats", quantity: 1, basis: .inferred, basisReason: "closed closet", frameIndex: nil)])

    let proposal = buildProposal(session)

    #expect(proposal.candidates[0].evidenceMissing == false)
}

// --- finding 3: finish room carries forward and dedupes against pending measured candidates --------

@Test func buildInventoryProposalCarriesForwardPendingMeasuredCandidates() {
    let measured = InventoryProposal.Candidate(
        id: UUID(), label: "Sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
        volume: VolumeRange(lowCuFt: 1, highCuFt: 2, confidence: 0.9, method: "measured"),
        weight: WeightRange(lowLb: 1, highLb: 2, confidence: 0.9, method: "measured"), dimensionRange: nil,
        seenIn: [], fragile: false, disassemblyNotes: nil, confidence: 0.9, plausible: true, implausibilityReason: nil,
        duplicateOfCandidateIds: [], status: .pending, committedItemId: nil, origin: .measured, sourceCaptureId: UUID(),
    )
    let session = apply(freshSession(), [proposeItem(ref: "a", label: "Bookshelf", quantity: 1, basis: .seen, frameIndex: 0)], keyframeIdsByFrameIndex: [0: UUID()])

    let proposal = buildProposal(session, carriedForwardMeasured: [measured])

    #expect(proposal.candidates.contains { $0.id == measured.id && $0.origin == .measured })
    #expect(proposal.candidates.contains { $0.label == "Bookshelf" })
}

@Test func buildInventoryProposalDedupesAWalkthroughCandidateAgainstAPendingMeasuredOne() {
    let measured = InventoryProposal.Candidate(
        id: UUID(), label: "Sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
        volume: VolumeRange(lowCuFt: 1, highCuFt: 2, confidence: 0.9, method: "measured"),
        weight: WeightRange(lowLb: 1, highLb: 2, confidence: 0.9, method: "measured"), dimensionRange: nil,
        seenIn: [], fragile: false, disassemblyNotes: nil, confidence: 0.9, plausible: true, implausibilityReason: nil,
        duplicateOfCandidateIds: [], status: .pending, committedItemId: nil, origin: .measured, sourceCaptureId: UUID(),
    )
    // Same category, overlapping words with the measured candidate's generic label - exactly
    // `InventoryDuplicateDetection.duplicateOfMeasured`'s own "Gray sectional sofa" vs "Sofa" case.
    let session = apply(freshSession(), [proposeItem(ref: "a", label: "Gray sectional sofa", category: .furniture, quantity: 1, basis: .seen, frameIndex: 0)], keyframeIdsByFrameIndex: [0: UUID()])

    let proposal = buildProposal(session, carriedForwardMeasured: [measured])

    let walkthroughCandidate = proposal.candidates.first { $0.label == "Gray sectional sofa" }
    #expect(walkthroughCandidate?.duplicateOfCandidateIds == [measured.id])
}

// --- finding 4: a step in flight must be applied before building the room's proposal ----------------

// Encodes the exact bug fix round 1 finding 4 fixes: `WalkthroughSessionController.finishRoom`
// used to call `WalkthroughSessionEngine.beginStep` directly, which refuses while a step is
// already in flight (`beginStepRefusesASecondStepAlreadyInFlight` above) - so finishing while
// `tryBeginStep`'s own fire-and-forget `Task` was still running built the proposal from `session`
// as it stood *before* that step's response ever arrived, silently dropping it. The fix tracks
// and awaits that `Task` first (`WalkthroughSessionController.inFlightStepTask`); this test proves
// why that matters at the engine level - the step's own `applyStepResult` must run before
// `buildInventoryProposal` ever does, or its item is missing from the proposal.
@Test func buildInventoryProposalMustOnlyRunAfterAnInFlightStepsResultIsApplied() {
    var session = WalkthroughSessionEngine.addFrame(freshSession(), data: "base64", keyframeId: UUID())
    let begun = WalkthroughSessionEngine.beginStep(session, now: Date())!
    session = begun.session
    #expect(session.isStepInFlight == true)

    // Building the proposal while that step is still in flight (what the bug did) sees nothing
    // the step is about to propose.
    #expect(buildProposal(session).candidates.isEmpty)

    // Once the in-flight step's own result is folded in - what awaiting `inFlightStepTask` now
    // guarantees happens before `finishRoom` ever builds the proposal - the item is there.
    session = WalkthroughSessionEngine.applyStepResult(
        session, output: WalkthroughStep.Output(actions: [proposeItem(ref: "a", label: "Sofa", quantity: 1)]),
        keyframeIdsByFrameIndex: begun.request.keyframeIdsByFrameIndex,
    )
    #expect(buildProposal(session).candidates.map(\.label) == ["Sofa"])
}

@Test func referencedKeyframeIdsExcludesAnythingSupersededByARefine() {
    let keyframeA = UUID()
    let keyframeB = UUID()
    var session = apply(freshSession(), [proposeItem(ref: "a", quantity: 1, frameIndex: 0)], keyframeIdsByFrameIndex: [0: keyframeA])
    session = apply(session, [proposeItem(ref: "a-2", quantity: 2, frameIndex: 0, refines: "a")], keyframeIdsByFrameIndex: [0: keyframeB])

    #expect(session.referencedKeyframeIds == [keyframeB])
}
