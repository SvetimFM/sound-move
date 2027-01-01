import Foundation
import HomerContracts
import HomerDomain

extension WalkthroughStepInput: GatewayTaskInput {}

/// Only step-local indices and approved compact context cross this boundary.
/// A local keyframe id is never an input. A bad action is isolated from its
/// safe siblings, even when they came from the same HTTP response.
enum WalkthroughBridge {
    typealias Step = WalkthroughStep
    private typealias Privacy = WalkthroughPrivacy
    static func request(_ input: Step.Input) throws -> WalkthroughStepInput {
        let done = Set(input.guidanceHistory.filter { $0.outcome == .done }.map(\.id))
        let responses = input.frames.compactMap(\.respondingToGuidanceId)
        guard Set(responses).count == responses.count, (1...Step.maxFramesPerStep).contains(input.frames.count),
            input.frames.reduce(0, { $0 + $1.data.utf8.count }) <= Step.maxEncodedFrameBytes,
            input.frames.enumerated().allSatisfy({ index, frame in
                index == frame.index && frame.mediaType == "image_jpeg" && !frame.data.isEmpty
                    && (frame.respondingToGuidanceId.map(done.contains) ?? true)
            }),
            Set(input.knownItems.map(\.ref)).count == input.knownItems.count,
            Set(input.guidanceHistory.map(\.id)).count == input.guidanceHistory.count,
            Set(input.answers.map(\.questionId)).count == input.answers.count,
            input.knownItems.allSatisfy({ Privacy.identifier($0.ref) }),
            input.guidanceHistory.allSatisfy({ Privacy.identifier($0.id) && Privacy.instruction($0.target) }),
            input.answers.allSatisfy({
                Privacy.identifier($0.questionId) && Privacy.instruction($0.question) && Privacy.instruction($0.answer)
            })
        else { throw GatewayError.invalid(message: "Review this room before sending another view.", details: []) }
        func clean(_ raw: String, _ bound: Int) -> String {
            Privacy.context(raw, maximum: bound) ?? "[REDACTED]"
        }
        return WalkthroughStepInput(
            roomKind: input.roomKind, roomLabel: clean(input.roomLabel, Step.maxRoomLabelLength),
            stepIndex: input.stepIndex,
            frames: input.frames.map {
                WalkthroughFrame(
                    index: $0.index, mediaType: .imageJpeg, data: $0.data,
                    respondingToGuidanceId: $0.respondingToGuidanceId)
            },
            knownItems: input.knownItems.map {
                WalkthroughKnownItem(
                    ref: $0.ref, label: clean($0.label, Step.maxKnownItemLabelLength),
                    category: $0.category, quantity: $0.quantity, status: .init(rawValue: $0.status.rawValue))
            },
            guidanceHistory: input.guidanceHistory.map {
                WalkthroughGuidanceRecord(
                    id: $0.id, kind: .init(rawValue: $0.kind.rawValue),
                    target: clean($0.target, Step.maxGuidanceTargetLength),
                    outcome: .init(rawValue: $0.outcome.rawValue))
            },
            answers: input.answers.map {
                WalkthroughAnswer(
                    questionId: $0.questionId, question: clean($0.question, Step.maxQuestionLength),
                    answer: clean($0.answer, Step.maxAnswerTextLength))
            },
            notes: input.notes.compactMap { Privacy.context($0, maximum: Step.maxNoteLength) },
            roomPlanSummary: input.roomPlanSummary
        )
    }

    static func result(_ response: WalkthroughStepResponse, frameCount: Int, runID: UUID = UUID()) throws -> Step.Output
    {
        guard response.output.actions.count <= Step.maxActionsPerStep else {
            throw GatewayError.decoding(message: "Too many instructions in one view.")
        }
        try response.verification.validate()
        for attempt in response.attempts { try attempt.validate() }
        let receipt = response.attempts.last.flatMap { Step.Receipt(last: $0, runID: runID) }
        let flags = response.verification.flags.filter { !$0.passed }
        func valid(_ index: Int?, _ box: BoundingBox?) -> Bool {
            guard let index else { return box == nil }
            guard index >= 0 && index < frameCount else { return false }
            guard let box else { return true }
            return box.width > 0 && box.height > 0 && box.x >= 0 && box.y >= 0 && box.x + box.width <= 1
                && box.y + box.height <= 1
        }
        func reference(_ index: Int?, _ box: BoundingBox?) -> Step.FrameReference? {
            index.map { .init(frameIndex: $0, boundingBox: box) }
        }
        let actions = response.output.actions.enumerated().compactMap { index, action -> Step.Action? in
            guard (try? action.validate()) != nil else { return nil }
            switch action {
            case .walkthroughProposeItemAction(let p):
                guard Privacy.identifier(p.ref), p.refines.map(Privacy.identifier) ?? true,
                    let basis = Step.Basis(rawValue: p.basis.rawValue), (basis == .seen) == (p.frameIndex != nil),
                    valid(p.frameIndex, p.boundingBox), p.volume.lowCuFt <= p.volume.highCuFt,
                    p.weight.lowLb <= p.weight.highLb,
                    p.dimensionRange.map({ $0.lowIn <= $0.highIn }) ?? true, ItemCategory.allKnown.contains(p.category),
                    let label = Privacy.context(p.label, maximum: 200)
                else { return nil }
                let reason = p.basisReason.flatMap { Privacy.context($0, maximum: Step.maxBasisReasonLength) }
                guard basis != .inferred || reason != nil else { return nil }
                let warning = flags.first { $0.actionIndices.contains(index) }
                return .proposeItem(
                    .init(
                        ref: p.ref, label: label, category: p.category, quantity: p.quantity,
                        quantityIsEstimate: p.quantityIsEstimate, volume: p.volume, weight: p.weight,
                        dimensionRange: p.dimensionRange, fragile: p.fragile,
                        disassemblyNotes: p.disassemblyNotes.flatMap { Privacy.context($0, maximum: 500) },
                        confidence: p.confidence, basis: basis, basisReason: reason,
                        frameReference: reference(p.frameIndex, p.boundingBox), refines: p.refines,
                        reviewReason: warning.map {
                            Privacy.context($0.reason ?? $0.description, maximum: 240) ?? "Check this estimate"
                        }))
            case .walkthroughGuideAction(let g):
                guard Privacy.identifier(g.id), Privacy.instruction(g.target), Privacy.instruction(g.reason),
                    valid(g.frameIndex, g.boundingBox)
                else { return nil }
                return .guide(
                    .init(
                        id: g.id, kind: .init(rawValue: g.kind.rawValue) ?? .other, target: g.target,
                        reason: g.reason, frameReference: reference(g.frameIndex, g.boundingBox),
                        priority: .init(rawValue: g.priority.rawValue) ?? .normal))
            case .walkthroughAskUserAction(let q):
                guard Privacy.identifier(q.id), q.aboutRef.map(Privacy.identifier) ?? true,
                    Privacy.instruction(q.question),
                    q.options.allSatisfy(Privacy.instruction)
                else { return nil }
                return .askUser(.init(id: q.id, question: q.question, options: q.options, aboutRef: q.aboutRef))
            case .walkthroughNoteAction(let n):
                guard let text = Privacy.context(n.text, maximum: Step.maxNoteLength) else { return nil }
                return .note(.init(text: text))
            case .walkthroughRoomStatusAction(let s):
                guard let coverage = Step.Coverage(rawValue: s.coverage.rawValue) else { return nil }
                return .roomStatus(
                    .init(
                        coverage: coverage,
                        remainingAreas: s.remainingAreas.filter(Privacy.instruction),
                        summary: Privacy.context(s.summary, maximum: Step.maxRoomStatusSummaryLength) ?? ""))
            case .unrecognized: return nil
            }
        }
        // An intentionally empty observation is legitimate. Losing every
        // actionable instruction to the safety checks is an interruption.
        let hadKnown = response.output.actions.contains { action in
            if case .unrecognized = action { return false }
            return true
        }
        if actions.isEmpty && (hadKnown || !response.verification.rejectedActions.isEmpty) {
            throw GatewayError.decoding(message: "This view returned no usable response.")
        }
        return .init(actions: actions, receipt: receipt, attempts: response.attempts)
    }
}
