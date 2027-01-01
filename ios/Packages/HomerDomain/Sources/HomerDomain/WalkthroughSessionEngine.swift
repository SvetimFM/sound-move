import Foundation
import HomerContracts

/// The reducer over `walkthrough_step` results (docs/briefs/core-1-guided-walkthrough.md W2;
/// ADR-0009): every decision about a walkthrough session's state lives here, pure and tested -
/// `WalkthroughSession`'s own fields are `internal(set)`, so nothing outside this file (in this
/// module) can produce a new session state, and nothing in `ios/Homer/` can produce one at all.
///
/// Mirrors `AppEnvironment.findItems`'s shape (decrypt/prepare captures, call the task, build a
/// proposal from the response) but split so every one of those steps is independently testable:
/// `beginStep` decides *whether* and *what* to send, the caller performs the actual
/// `WalkthroughStepping.step` call (I/O, not this module's job), and `applyStepResult` folds the
/// response back in.
public enum WalkthroughSessionEngine {
    // --- starting a session -------------------------------------------------------------------

    public static func start(
        roomKind: RoomKind, roomLabel: String, roomPlanSummary: RoomPlanSummary? = nil,
        seededKnownItems: [WalkthroughStep.KnownItem] = [],
    ) -> WalkthroughSession {
        WalkthroughSession(
            roomKind: roomKind, roomLabel: String(roomLabel.prefix(WalkthroughStep.maxRoomLabelLength)),
            roomPlanSummary: roomPlanSummary,
            seededKnownItems: Array(seededKnownItems.prefix(WalkthroughStep.maxKnownItems)),
            stepIndex: 0, items: [], guidance: [], pendingQuestions: [], answers: [], notes: [],
            roomStatus: nil, pendingFrames: [], isStepInFlight: false, lastStepSentAt: nil,
        )
    }

    // --- frames --------------------------------------------------------------------------------

    /// A fresh keyframe arrived from the camera pipeline (HomerData) - queued for the next step.
    /// Caps at `WalkthroughStep.maxFramesPerStep`: scene-change sampling can run faster than
    /// steps go out (cadence is at most one step per ~2s), so once the queue is full this keeps
    /// the freshest look by dropping the oldest still-pending frame rather than refusing the new
    /// one or growing past what one step can carry.
    public static func addFrame(
        _ session: WalkthroughSession, data: String, keyframeId: UUID, respondingToGuidanceId: String? = nil,
    ) -> WalkthroughSession {
        var session = session
        let response = respondingToGuidanceId.flatMap { id in
            session.guidance.contains(where: { $0.id == id && $0.outcome == .done }) ? id : nil
        }
        session.pendingFrames.append(.init(keyframeId: keyframeId, data: data, respondingToGuidanceId: response))
        if session.pendingFrames.count > WalkthroughStep.maxFramesPerStep {
            session.pendingFrames.removeFirst()
        }
        return session
    }

    /// What `beginStep` hands the caller: the request to actually send, plus everything
    /// `applyStepResult`/`failStep` need back once that call returns or fails.
    public struct StepRequest: Sendable {
        let id: UUID
        public let input: WalkthroughStep.Input
        /// This step's own `WalkthroughFrame.index` -> the keyframe it came from, so a
        /// `propose_item`/`guide` action's `frameReference.frameIndex` in the *response* can be
        /// resolved back to a real keyframe for display or (once confirmed) persistence.
        public let keyframeIdsByFrameIndex: [Int: UUID]
        let sentFrames: [WalkthroughSession.PendingFrame]
    }

    static func framesToSend(_ pending: [WalkthroughSession.PendingFrame], limit: Int) -> [WalkthroughSession
        .PendingFrame]
    {
        var remaining = limit
        return Array(
            pending.prefix { frame in
                let count = frame.data.utf8.count
                guard remaining >= count else { return false }
                remaining -= count
                return true
            })
    }

    /// Cadence (the brief: "send a step only when there are new frames, at most one in flight,
    /// and at most one step every ~2 s" - `WalkthroughStepCadence`). Returns `nil` when this
    /// isn't a good moment to send a step; otherwise the session with this step marked in
    /// flight (its pending frames consumed) and the request to actually perform.
    public static func beginStep(_ session: WalkthroughSession, now: Date = Date()) -> (
        session: WalkthroughSession, request: StepRequest
    )? {
        guard
            WalkthroughStepCadence.shouldSendStep(
                hasNewFrames: !session.pendingFrames.isEmpty, isStepInFlight: session.isStepInFlight,
                lastStepSentAt: session.lastStepSentAt, now: now,
            )
        else {
            return nil
        }

        var session = session
        let sentFrames = framesToSend(session.pendingFrames, limit: WalkthroughStep.maxEncodedFrameBytes)
        guard !sentFrames.isEmpty else { return nil }
        let frames = sentFrames.enumerated().map { index, pending in
            WalkthroughStep.Frame(
                index: index, data: pending.data, respondingToGuidanceId: pending.respondingToGuidanceId)
        }
        let keyframeIdsByFrameIndex = Dictionary(
            uniqueKeysWithValues: sentFrames.enumerated().map { ($0.offset, $0.element.keyframeId) })

        let input = WalkthroughStep.Input(
            roomKind: session.roomKind, roomLabel: session.roomLabel, stepIndex: session.stepIndex, frames: frames,
            knownItems: knownItemsForContext(session), guidanceHistory: guidanceHistoryForContext(session),
            answers: Array(session.answers.suffix(WalkthroughStep.maxAnswers)),
            notes: Array(session.notes.suffix(WalkthroughStep.maxNotes)), roomPlanSummary: session.roomPlanSummary,
        )

        session.pendingFrames.removeFirst(sentFrames.count)
        session.isStepInFlight = true
        session.lastStepSentAt = now
        let id = UUID()
        session.awaiting = id
        return (
            session,
            StepRequest(id: id, input: input, keyframeIdsByFrameIndex: keyframeIdsByFrameIndex, sentFrames: sentFrames)
        )
    }

    /// The call failed (network, timeout, a thrown structural error) - re-queues the frames this
    /// attempt sent, ahead of whatever the camera captured meanwhile, so a transient failure
    /// doesn't just lose the room's own keyframes; the next `beginStep` retries them.
    public static func failStep(_ session: WalkthroughSession, request: StepRequest) -> WalkthroughSession {
        guard session.isStepInFlight, session.awaiting == request.id else { return session }
        var session = session
        session.awaiting = nil
        session.isStepInFlight = false
        session.pendingFrames = request.sentFrames + session.pendingFrames
        if session.pendingFrames.count > WalkthroughStep.maxFramesPerStep {
            session.pendingFrames = Array(session.pendingFrames.suffix(WalkthroughStep.maxFramesPerStep))
        }
        return session
    }

    /// Folds one step's response back into the session, action by action, in order. Caps at
    /// `WalkthroughStep.maxActionsPerStep` and skips `.unrecognized` the same way a generated
    /// `.unrecognized` enum case would (ADR-0009: "older apps ignore types they don't know").
    public static func accept(
        _ session: WalkthroughSession, response: WalkthroughStep.Output,
        for request: StepRequest
    ) -> WalkthroughSession {
        guard session.isStepInFlight, session.awaiting == request.id else { return session }
        return applyStepResult(session, output: response, keyframeIdsByFrameIndex: request.keyframeIdsByFrameIndex)
    }

    public static func stopSending(_ session: WalkthroughSession) -> WalkthroughSession {
        var session = session
        session.awaiting = nil
        session.isStepInFlight = false
        session.pendingFrames = []
        return session
    }

    public static func applyStepResult(
        _ session: WalkthroughSession, output: WalkthroughStep.Output, keyframeIdsByFrameIndex: [Int: UUID],
    ) -> WalkthroughSession {
        var session = session
        session.isStepInFlight = false
        session.awaiting = nil
        let stepIndex = session.stepIndex
        session.stepIndex += 1

        for action in output.actions.prefix(WalkthroughStep.maxActionsPerStep) {
            switch action {
            case .proposeItem(let item):
                session = apply(
                    session, proposeItem: item, receipt: output.receipt, stepIndex: stepIndex,
                    keyframeIdsByFrameIndex: keyframeIdsByFrameIndex)
            case .guide(let guide):
                session = apply(
                    session, guide: guide, stepIndex: stepIndex, keyframeIdsByFrameIndex: keyframeIdsByFrameIndex)
            case .askUser(let askUser):
                session = apply(session, askUser: askUser, stepIndex: stepIndex)
            case .note(let note):
                session = apply(session, note: note)
            case .roomStatus(let roomStatus):
                session = apply(session, roomStatus: roomStatus)
            case .unrecognized:
                continue
            }
        }
        if let usage = output.usage { session.usage[usage.receipt.runID] = usage }
        let referenced = Set(session.items.compactMap(\.receipt?.runID))
        session.usage = session.usage.filter { referenced.contains($0.key) }
        return session
    }

    // --- user actions on guidance/questions -----------------------------------------------------

    public static func markGuidanceDone(_ session: WalkthroughSession, guidanceId: String) -> WalkthroughSession {
        setOutcome(session, guidanceId: guidanceId, outcome: .done)
    }

    public static func markGuidanceSkipped(_ session: WalkthroughSession, guidanceId: String) -> WalkthroughSession {
        setOutcome(session, guidanceId: guidanceId, outcome: .skipped)
    }

    /// Require exactly the displayed card, even if a later action uses
    /// the same identifier or a higher-priority request has arrived.
    public static func respond(
        _ session: WalkthroughSession, to displayed: WalkthroughSession.GuidanceEntry,
        outcome: WalkthroughStep.GuidanceOutcome
    ) -> WalkthroughSession {
        guard session.activeGuidance == displayed, displayed.outcome == .pending, outcome != .pending else {
            return session
        }
        return setOutcome(session, guidanceId: displayed.id, outcome: outcome)
    }

    /// Withdraw a request to tag the next sample before that sample
    /// exists. Other completed requests stay closed.
    public static func cancelNextView(_ original: WalkthroughSession, for id: String) -> WalkthroughSession {
        guard let i = original.guidance.firstIndex(where: { $0.id == id && $0.outcome == .done }),
            !original.pendingFrames.contains(where: { $0.respondingToGuidanceId == id })
        else { return original }
        var state = original
        state.guidance[i].outcome = .pending
        return setOutcome(state, guidanceId: id, outcome: .skipped)
    }

    private static func setOutcome(
        _ session: WalkthroughSession, guidanceId: String, outcome: WalkthroughStep.GuidanceOutcome
    ) -> WalkthroughSession {
        var session = session
        guard let i = session.guidance.firstIndex(where: { $0.id == guidanceId && $0.outcome == .pending }) else {
            return session
        }
        let target = GuidedInventory.key(session.guidance[i].target)
        for j in session.guidance.indices where session.guidance[j].outcome == .pending {
            if i == j || (outcome == .skipped && GuidedInventory.key(session.guidance[j].target) == target) {
                session.guidance[j].outcome = outcome
                session.guidance[j].keyframeId = nil
                session.guidance[j].frameReference = nil
            }
        }
        return session
    }
    private static func prompt(_ q: WalkthroughSession.PendingQuestion) -> WalkthroughSession.Prompt {
        .init(item: q.aboutRef, text: GuidedInventory.key(q.question))
    }

    /// Skipping records only a local decision. No placeholder answer is
    /// sent to the service. A changed card needs a new tap.
    public static func reply(
        _ session: WalkthroughSession, to question: WalkthroughSession.PendingQuestion,
        answer: String?
    ) throws -> WalkthroughSession {
        guard session.activeQuestion == question else { throw WalkthroughReplyError.replaced }
        var session = session
        if let answer {
            let value = try WalkthroughPrivacy.reply(answer, to: question)
            session.answers.append(.init(questionId: question.id, question: question.question, answer: value))
            session.answers = Array(session.answers.suffix(WalkthroughStep.maxAnswers))
        }
        session.pendingQuestions.removeFirst()
        session.closedQuestions.insert(question.id)
        session.closedQuestionsByItem.insert(prompt(question))
        return session
    }

    public static func answerQuestion(_ session: WalkthroughSession, questionId: String, answer: String)
        -> WalkthroughSession
    {
        guard let q = session.activeQuestion, q.id == questionId else { return session }
        return (try? reply(session, to: q, answer: answer)) ?? session
    }

    // --- applying one action -------------------------------------------------------------------

    /// `propose_item`: `refines` replaces the named earlier proposal in place (same position,
    /// under the new ref); otherwise a repeated `ref` with no `refines` updates that same
    /// proposal in place too ("dedupe by ref" - the brief's own phrase); anything else is a new
    /// item, appended. An unknown `refines` target (should already be rejected by W1's own hard
    /// check - "refines is a known ref" - before this ever runs) falls back to dedupe-by-ref,
    /// then to a fresh append, rather than losing the proposal.
    static func apply(
        _ session: WalkthroughSession, proposeItem item: WalkthroughStep.ProposeItem, receipt: WalkthroughStep.Receipt?,
        stepIndex: Int, keyframeIdsByFrameIndex: [Int: UUID],
    ) -> WalkthroughSession {
        var session = session
        let ref = item.ref
        guard WalkthroughPrivacy.identifier(ref), !ref.hasPrefix("prior-"),
            item.refines.map(WalkthroughPrivacy.identifier) ?? true,
            !session.seededKnownItems.contains(where: { $0.ref == ref }),
            (1...500).contains(item.quantity), (0...1).contains(item.confidence),
            !item.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return session }
        let refined = item.refines.flatMap { prior in session.items.firstIndex { $0.ref == prior } }
        let reused = session.items.firstIndex { $0.ref == ref }
        // A new reference may replace the old one. It cannot take the
        // identity of a second, distinct candidate in the same action.
        if let reused, item.refines != nil && refined != reused { return session }
        let known =
            session.seededKnownItems.contains { $0.ref == item.refines }
            || (refined ?? reused).map { session.items[$0].previouslyCounted } == true
        var volume = item.volume
        var weight = item.weight
        var size = item.dimensionRange
        if item.basis == .inferred {
            guard let reason = item.basisReason, !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return session
            }
            volume = .init(
                lowCuFt: volume.lowCuFt, highCuFt: volume.highCuFt, confidence: volume.confidence ?? item.confidence,
                method: "inferred")
            weight = .init(
                lowLb: weight.lowLb, highLb: weight.highLb, confidence: weight.confidence ?? item.confidence,
                method: "inferred")
            size = size.map {
                .init(
                    lowIn: $0.lowIn, highIn: $0.highIn, confidence: $0.confidence ?? item.confidence, method: "inferred"
                )
            }
        }
        let keyframeId = item.frameReference.flatMap { keyframeIdsByFrameIndex[$0.frameIndex] }
        let proposed = WalkthroughSession.ProposedItem(
            ref: ref, label: item.label, category: item.category, quantity: item.quantity,
            quantityIsEstimate: item.quantityIsEstimate, volume: volume, weight: weight,
            dimensionRange: size, fragile: item.fragile, disassemblyNotes: item.disassemblyNotes,
            confidence: item.confidence, basis: item.basis, basisReason: item.basisReason,
            reviewReason: item.reviewReason,
            receipt: receipt, previouslyCounted: known,
            frameReference: item.basis == .seen ? item.frameReference : nil,
            keyframeId: item.basis == .seen ? keyframeId : nil, stepIndex: stepIndex,
        )

        if let refines = item.refines, let targetIndex = session.items.firstIndex(where: { $0.ref == refines }) {
            session.items[targetIndex] = proposed
        } else if let existingIndex = session.items.firstIndex(where: { $0.ref == ref }) {
            session.items[existingIndex] = proposed
        } else {
            session.items.append(proposed)
        }
        return session
    }

    static func apply(
        _ session: WalkthroughSession, guide: WalkthroughStep.Guide, stepIndex: Int,
        keyframeIdsByFrameIndex: [Int: UUID],
    ) -> WalkthroughSession {
        var session = session
        guard WalkthroughPrivacy.identifier(guide.id), WalkthroughPrivacy.instruction(guide.target),
            WalkthroughPrivacy.instruction(guide.reason)
        else { return session }
        let label = WalkthroughPrivacy.limit(guide.target, WalkthroughStep.maxGuidanceTargetLength)
        let normalized = GuidedInventory.key(label)
        guard !normalized.isEmpty else { return session }
        let keyframe = guide.frameReference.flatMap { keyframeIdsByFrameIndex[$0.frameIndex] }
        if let i = session.guidance.firstIndex(where: { $0.id == guide.id }) {
            let previous = session.guidance[i]
            guard previous.outcome == .pending, previous.kind == guide.kind,
                GuidedInventory.key(previous.target) == normalized
            else { return session }
            session.guidance[i].frameReference = guide.frameReference
            session.guidance[i].keyframeId = keyframe
            return session
        }
        guard
            !session.guidance.contains(where: {
                GuidedInventory.key($0.target) == normalized && ($0.outcome == .skipped || $0.kind == guide.kind)
            })
        else { return session }
        session.guidance.append(
            .init(
                id: guide.id, kind: guide.kind, target: label,
                reason: WalkthroughPrivacy.limit(guide.reason, WalkthroughStep.maxGuidanceReasonLength),
                priority: guide.priority, outcome: .pending, frameReference: guide.frameReference, keyframeId: keyframe,
                stepIndex: stepIndex))
        return session
    }

    static func apply(_ session: WalkthroughSession, askUser: WalkthroughStep.AskUser, stepIndex: Int)
        -> WalkthroughSession
    {
        var session = session
        let id = askUser.id
        guard WalkthroughPrivacy.identifier(id), askUser.aboutRef.map(WalkthroughPrivacy.identifier) ?? true,
            WalkthroughPrivacy.instruction(askUser.question),
            askUser.options.allSatisfy(WalkthroughPrivacy.instruction),
            !session.closedQuestions.contains(id)
        else { return session }
        let question = WalkthroughPrivacy.limit(askUser.question, WalkthroughStep.maxQuestionLength)
        let options = askUser.options.prefix(WalkthroughStep.maxAskUserOptions).map {
            WalkthroughPrivacy.limit($0, WalkthroughStep.maxAskUserOptionLength)
        }
        guard Set(options).count == options.count else { return session }
        let pending = WalkthroughSession.PendingQuestion(
            id: id, question: question, options: options,
            aboutRef: askUser.aboutRef, stepIndex: stepIndex)
        let key = prompt(pending)
        guard !session.closedQuestionsByItem.contains(key),
            !session.pendingQuestions.contains(where: { $0.id != id && prompt($0) == key })
        else { return session }
        if let i = session.pendingQuestions.firstIndex(where: { $0.id == id }) {
            let previous = session.pendingQuestions[i]
            guard prompt(previous) == key else { return session }
            if previous.question != question || previous.options != options { session.pendingQuestions[i] = pending }
        } else {
            session.pendingQuestions.append(pending)
        }
        return session
    }

    static func apply(_ session: WalkthroughSession, note: WalkthroughStep.Note) -> WalkthroughSession {
        var session = session
        guard let text = WalkthroughPrivacy.context(note.text, maximum: WalkthroughStep.maxNoteLength) else {
            return session
        }
        session.notes.append(text)
        session.notes = Array(session.notes.suffix(WalkthroughStep.maxNotes))
        return session
    }

    static func apply(_ session: WalkthroughSession, roomStatus: WalkthroughStep.RoomStatus) -> WalkthroughSession {
        var session = session
        let remaining = roomStatus.remainingAreas.filter(WalkthroughPrivacy.instruction)
        session.roomStatus = WalkthroughStep.RoomStatus(
            coverage: roomStatus.coverage,
            remainingAreas: remaining.prefix(WalkthroughStep.maxRemainingAreas).map {
                WalkthroughPrivacy.limit($0, WalkthroughStep.maxRemainingAreaLength)
            },
            summary: WalkthroughPrivacy.context(roomStatus.summary, maximum: WalkthroughStep.maxRoomStatusSummaryLength)
                ?? "")
        return session
    }

    /// Preserve local references and reserve space in a crowded context
    /// for new observations. Context limits do not trim the review itself.
    static func knownItemsForContext(_ session: WalkthroughSession) -> [WalkthroughStep.KnownItem] {
        let live = session.items.compactMap { item -> WalkthroughStep.KnownItem? in
            guard let label = WalkthroughPrivacy.context(item.label, maximum: WalkthroughStep.maxKnownItemLabelLength)
            else { return nil }
            return .init(
                ref: item.ref, label: label, category: item.category, quantity: item.quantity, status: .proposed)
        }
        let limit = WalkthroughStep.maxKnownItems
        let saved = session.seededKnownItems.prefix(limit - min(live.count, limit / 2))
        return Array(saved) + Array(live.suffix(limit - saved.count))
    }

    static func guidanceHistoryForContext(_ session: WalkthroughSession) -> [WalkthroughStep.GuidanceRecord] {
        let responding = Set(
            framesToSend(session.pendingFrames, limit: WalkthroughStep.maxEncodedFrameBytes).compactMap(
                \.respondingToGuidanceId))
        let include = session.guidance.filter { responding.contains($0.id) && $0.outcome == .done }
        let rest = session.guidance.filter { !responding.contains($0.id) }
        return (Array(rest.suffix(WalkthroughStep.maxGuidanceHistory - include.count)) + include).map {
            .init(id: $0.id, kind: $0.kind, target: $0.target, outcome: $0.outcome)
        }
    }

    // --- "Finish room": converting to the existing review proposal -----------------------------

    /// Turns this session into an `InventoryProposal` for the existing review screen
    /// (`InventoryReviewView`, unchanged) - every surviving proposal becomes a `.model` candidate
    /// carrying its `basis`/`basisReason` ("Homer's estimate" for `inferred`, review-UI badge).
    ///
    /// The memory-only proposal starts with no stored images. A pending
    /// keyframe may become a stored photo in a specific confirmed group.
    /// GuidedInventory handles evidence selection and reuse.
    ///
    /// Finding 2: `missingKeyframeIds` names any `referencedKeyframeIds` the caller found were no
    /// longer in the buffer (evicted past its hard cap, or otherwise never resolved) - those
    /// candidates get `evidenceMissing: true` and no `pendingKeyframeId`, instead of ever
    /// silently showing as a plain "seen" item with nothing to back it.
    ///
    /// Finding 3: `carriedForwardMeasured` is this room's still-pending RoomPlan-measured
    /// candidates from before the walkthrough started (`InventoryProposal.
    /// pendingMeasuredCandidates(validAgainst:)`, read by the caller exactly the way
    /// `AppEnvironment.findItems`/`scanRoomPlan` already do) - included in the built proposal
    /// unchanged, and deduped against (`InventoryDuplicateDetection.duplicateOfMeasured`) the
    /// same way a fresh "Find items" run's own candidates already are, so a room walked through
    /// after an earlier RoomPlan scan doesn't orphan it.
    public static func buildInventoryProposal(
        _ session: WalkthroughSession, householdId: UUID, homeId: UUID, roomId: UUID, model: String, runId: UUID,
        createdAt: Date, missingKeyframeIds: Set<UUID> = [], carriedForwardMeasured: [InventoryProposal.Candidate] = [],
        moveId: UUID? = nil,
    ) -> InventoryProposal {
        let measuredForDedup = carriedForwardMeasured.map {
            InventoryDuplicateDetection.MeasuredCandidate(id: $0.id, category: $0.category, label: $0.label)
        }
        let candidates: [InventoryProposal.Candidate] = session.items.map { item in
            let evidenceMissing =
                item.basis == .seen && (item.keyframeId.map { missingKeyframeIds.contains($0) } ?? true)
            let pendingKeyframeId = (item.basis == .seen && !evidenceMissing) ? item.keyframeId : nil
            let duplicateOfMeasuredId = InventoryDuplicateDetection.duplicateOfMeasured(
                label: item.label, category: item.category, measured: measuredForDedup)
            var candidate = InventoryProposal.Candidate(
                id: UUID(), label: item.label, category: item.category, quantity: item.quantity,
                quantityIsEstimate: item.quantityIsEstimate, volume: item.volume, weight: item.weight,
                dimensionRange: item.dimensionRange, seenIn: [], fragile: item.fragile,
                disassemblyNotes: item.disassemblyNotes, confidence: item.confidence,
                plausible: item.reviewReason == nil, implausibilityReason: item.reviewReason, structurallyValid: true,
                duplicateOfCandidateIds: duplicateOfMeasuredId.map { [$0] } ?? [],
                alreadyInInventory: item.previouslyCounted, status: .pending, committedItemId: nil, origin: .model,
                basis: candidateBasis(for: item.basis), basisReason: item.basisReason,
                pendingKeyframeId: pendingKeyframeId, pendingBoundingBox: item.frameReference?.boundingBox,
                evidenceMissing: evidenceMissing,
            )
            candidate.receipt = item.receipt
            return candidate
        }
        return InventoryProposal(
            id: UUID(), householdId: householdId, homeId: homeId, roomId: roomId, task: "walkthrough_step",
            model: model, runId: runId, roomNotes: session.roomStatus?.summary, images: [],
            candidates: carriedForwardMeasured + candidates, createdAt: createdAt, roomPlanCaptureId: nil,
            moveId: moveId,
        )
    }

    /// `WalkthroughStep.Basis` -> `InventoryProposal.Candidate.Basis` - two distinct types (the
    /// first a mirror of the not-yet-generated contract, the second the review model's own
    /// field) that happen to share a name and shape; this is the one place that one-line mapping
    /// lives, rather than either type reusing the other's.
    static func candidateBasis(for basis: WalkthroughStep.Basis) -> InventoryProposal.Candidate.Basis {
        switch basis {
        case .seen: return .seen
        case .inferred: return .inferred
        }
    }
}
