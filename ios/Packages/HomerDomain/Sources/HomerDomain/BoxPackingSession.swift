import Foundation
import HomerContracts

/// One uncommitted open carton. A camera observation is never itself an assignment.
public struct BoxFinding: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let itemID: UUID?
    public let observation: BoxObservation
    public let frameID: UUID
    public let step: Int
    let check: CartonCheck
    public let plannedQuantity: Int?
    public let nameDiffers: Bool
    public var countDiffers: Bool { plannedQuantity.map { $0 != observation.quantity } ?? false }
    public var supportsLine: Bool { itemID != nil && !countDiffers && !nameDiffers && observation.confidence >= 0.5 }
    public var runID: UUID { check.runID }
    private var attempt: GatewayAttempt { check.final }

    public var label: String { "\(observation.quantity) × \(observation.label)" }

    func provenance(keptFrameID: UUID?, captureID: UUID?) -> Provenance {
        let saved = frameID == keptFrameID ? captureID : nil
        let locator = SourceLocator(
            page: nil, section: "Step \(step + 1) · frame \(observation.frameIndex + 1)",
            quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)
        return .init(
            source: .init(kind: saved == nil ? .derived : .capture, id: (saved ?? runID).uuidString, locator: locator),
            extractor: .init(
                kind: .model, task: "box_contents_step", taskVersion: attempt.taskVersion,
                model: attempt.model, promptVersion: nil, runId: runID), confidence: observation.confidence)
    }
}

public struct BoxReviewSelection: Hashable, Sendable {
    public var itemIDs = Set<UUID>()
    public var looseIDs = Set<UUID>()
    public var extra: String
    public var fragile: Bool
    public var sealed = false
    public var matchedCarton = false
    public init(box: BoxProjection) {
        extra = box.itemIds.isEmpty ? (box.contentsSummary ?? "") : ""
        fragile = box.fragile
    }
}

public enum BoxReviewError: LocalizedError, Equatable {
    case stale, links, noContents, summary, cameraLimit, separateCheck, response, review, photo, changedScope, both
    public var errorDescription: String? {
        switch self {
        case .stale: "This box or its items changed. Close and reopen the box to review the latest version."
        case .links:
            "Check the existing item links first. Resolve any conflicts on the box record before replacing the contents."
        case .noContents: "Check at least one item or add a short description."
        case .summary: "Shorten the label to 500 characters or split the contents into another box."
        case .separateCheck:
            "Use your existing records to review these contents by hand. A camera can’t determine what is safe to pack."
        case .cameraLimit:
            "The camera can check 20 views and up to 80 shared lines. Leave the plan off or finish by hand."
        case .changedScope: "Start a fresh scan to change what the camera can use."
        case .both: "Choose either the whole item or its separate description."
        case .response: "Couldn’t match that step to this box. Review the contents by hand."
        case .review: "Review the changes and warnings before saving."
        case .photo: "Choose a new contents photo for this box."
        }
    }
}

public struct BoxPackingSession: Sendable {
    public private(set) var id = UUID()
    public let planPreview: CartonSharing
    public private(set) var sharingPlan = false
    public let box: BoxProjection
    public let moveID: UUID
    public let room: RoomProjection
    public let planned: [ItemProjection]
    public let available: [ItemProjection]
    let availableClues: [UUID: [PackingReason]]
    public let collision: BoxNumberConflict?
    public let canSeal: Bool
    /// Derived only for this review. A camera description is a guess.
    /// A possible exception stops new requests and any queued guidance.
    public private(set) var reviewReasons: [PackingReason]
    private let phase: UUID?
    private let cartonLine: LoadLine
    public private(set) var stepIndex = 0
    public private(set) var findings: [BoxFinding] = []
    private var guides: [CartonPrompt] = []
    public private(set) var questions: [CartonPrompt] = []
    private var retiredTips = Set<String>()
    private var retiredQuestions = Set<String>()
    private var usedFrames = [UUID: Int]()
    private var usedRuns = Set<UUID>()
    public private(set) var statusStep: Int?
    public private(set) var status: BoxPackingStatus?
    public private(set) var warnings: [String] = []
    public private(set) var omitted = 0
    private var guidanceHistory: [String] = []
    private var answers: [WalkthroughAnswer] = []
    private var notes: [String] = []

    public init(board: MoveBoard, boxID: UUID) throws {
        guard let box = board.boxes.first(where: { $0.id == boxID }),
            let room = board.rooms.first(where: { $0.id == box.roomId })
        else { throw BoxReviewError.stale }
        self.box = box
        self.room = room
        moveID = board.move.id
        let cargo = Reconciliation(board)
        let handoffs = BoxHandoffIndex(board, cargo: cargo)
        guard let target = handoffs[boxID] else { throw BoxReviewError.stale }
        cartonLine = target.line
        collision = target.line.collision
        canSeal = target.problem(at: .packed) == nil
        phase = board.phases.last?.id
        let elsewhere = Set(board.boxes.filter { $0.id != boxID }.flatMap(\.itemIds))
        let held = Set(cargo.lines.filter { $0.subject == .item && $0.reviewSeparate }.map(\.id))
        let assigned = Set(box.itemIds)
        let eligible = board.moving.filter {
            assigned.contains($0.id) && !elsewhere.contains($0.id)
                && !held.contains($0.id) && !board.done.contains(MoveBoard.packedKey($0.id))
        }
        guard eligible.count == box.itemIds.count else { throw BoxReviewError.links }
        planned = eligible
        reviewReasons = box.packingReasons(items: eligible)
        planPreview = CartonSharing(eligible)
        available = board.needsPacking.filter { $0.roomId == box.roomId && !held.contains($0.id) }
        var flags: [UUID: [PackingReason]] = [:]
        for line in available {
            let clues = line.packingReasons
            if !clues.isEmpty { flags[line.id] = clues }
        }
        availableClues = flags
    }

    public var canRequest: Bool {
        reviewReasons.isEmpty && collision == nil && (!sharingPlan || planPreview.canInclude) && stepIndex < Self.limit
    }
    public static let limit = 20
    public var sentPlan: [BoxPlannedItem] { sharingPlan && planPreview.canInclude ? planPreview.entries : [] }
    public var currentTip: CartonPrompt? { guides.first }
    public var currentQuestion: CartonPrompt? { questions.first }
    public var tips: [String] { guides.map(\.text) }
    public var unplanned: [BoxFinding] { findings.filter { $0.itemID == nil } }
    public var descriptionChoices: [BoxFinding] {
        findings.filter { $0.itemID == nil || $0.countDiffers || $0.nameDiffers }
    }
    public var plannedIDs: Set<UUID> { Set(planned.map(\.id)) }
    public var supportedIDs: Set<UUID> {
        Set(findings.compactMap { $0.supportsLine ? $0.itemID : nil })
    }

    /// A continued scan carries earlier observations and answers. Changing
    /// the plan setting requires a fresh scan so those details cannot leak.
    public func camera(includingPlan: Bool) throws -> Self {
        guard collision == nil else { throw BoxLabelError.confirm }
        guard reviewReasons.isEmpty else { throw BoxReviewError.separateCheck }
        guard stepIndex == 0 || sharingPlan == includingPlan else { throw BoxReviewError.changedScope }
        guard !includingPlan || planPreview.canInclude, stepIndex < Self.limit else { throw BoxReviewError.cameraLimit }
        var next = self
        if next.stepIndex == 0 { next.id = UUID() }
        next.sharingPlan = includingPlan
        return next
    }

    public func includes(frameID: UUID) -> Bool {
        usedFrames[frameID] != nil
    }

    public func includes(frameID: UUID, at step: Int) -> Bool {
        usedFrames[frameID] == step
    }

    /// A positive inventory link is a human decision. Saving a partial
    /// description never links a whole group on the model's behalf.
    public func acceptedFindings(_ choice: BoxReviewSelection) -> [BoxFinding] {
        findings.filter { finding in
            if choice.looseIDs.contains(finding.id) { return true }
            if let item = finding.itemID {
                return choice.itemIDs.contains(item) && !finding.countDiffers && !finding.nameDiffers
            }
            return false
        }
    }
    public func contributingChecks(_ choice: BoxReviewSelection) -> [CartonCheck] {
        var seen = Set<UUID>()
        return acceptedFindings(choice).compactMap { finding in
            guard seen.insert(finding.runID).inserted else { return nil }
            return finding.check
        }
    }

    /// Check again immediately before sending a photo and on return. Revisions to unrelated
    /// rooms do not invalidate a session. A competing item assignment always invalidates it.
    public func validate(_ board: MoveBoard, selection: BoxReviewSelection? = nil) throws {
        guard let current = try? BoxPackingSession(board: board, boxID: box.id),
            moveID == current.moveID, box == current.box, room == current.room, phase == current.phase,
            cartonLine == current.cartonLine, planned == current.planned
        else { throw BoxReviewError.stale }
        if let selection {
            guard collision == nil || selection.matchedCarton else { throw BoxLabelError.confirm }
            guard !selection.sealed || canSeal || box.hasReached(.packed) else { throw BoxReviewError.stale }
            let chosen = (planned + available).filter { selection.itemIDs.contains($0.id) }
            guard chosen.count == selection.itemIDs.count, chosen.count <= 500,
                Set(chosen).isSubset(of: Set(current.planned + current.available)),
                selection.looseIDs.isSubset(of: Set(descriptionChoices.map(\.id)))
            else { throw BoxReviewError.stale }
            guard !selectedTwice(selection) else { throw BoxReviewError.both }
        }
    }

    public func selectedTwice(_ choice: BoxReviewSelection) -> Bool {
        descriptionChoices.contains { line in
            choice.looseIDs.contains(line.id) && (line.itemID.map(choice.itemIDs.contains) ?? false)
        }
    }

    /// The caller prepares every frame from original bytes, with all metadata removed.
    /// The numbered references are 1-based positions within this one session.
    public func request(frames: [WalkthroughFrame]) throws -> BoxContentsStepInput {
        guard collision == nil else { throw BoxLabelError.confirm }
        guard reviewReasons.isEmpty else { throw BoxReviewError.separateCheck }
        guard canRequest else { throw BoxReviewError.cameraLimit }
        guard (1...4).contains(frames.count),
            frames.enumerated().allSatisfy({
                $0.offset == $0.element.index && $0.element.mediaType == .imageJpeg
                    && $0.element.respondingToGuidanceId == nil
            })
        else { throw BoxReviewError.response }
        let value = BoxContentsStepInput(
            boxNumber: box.number, roomKind: room.kind, stepIndex: stepIndex,
            frames: frames, planned: sentPlan, seenRefs: findings.compactMap(\.observation.itemRef),
            looseDescriptions: unplanned.suffix(50).map(\.observation.label),
            guidanceHistory: Array(guidanceHistory.suffix(20)), answers: Array(answers.suffix(12)),
            notes: Array(notes.suffix(12)))
        try value.validate()
        return value
    }

    @discardableResult public mutating func finish(_ prompt: CartonPrompt, done: Bool) -> Bool {
        guard prompt == currentTip else { return false }
        guides.removeFirst()
        let text = prompt.text
        guidanceHistory.append((done ? "Done · " : "Skipped · ") + text)
        retiredTips.insert(Self.identity(text))
        return true
    }

    @discardableResult public mutating func reply(to prompt: CartonPrompt, answer: String?) -> Bool {
        guard prompt == currentQuestion else { return false }
        if let answer {
            guard prompt.options.contains(answer), Self.allowed(answer) else { return false }
            answers.append(.init(questionId: "q\(answers.count+1)", question: prompt.text, answer: answer))
        }
        retiredQuestions.insert(Self.identity(prompt.text))
        questions.removeFirst()
        return true
    }

    static func identity(_ text: String) -> String {
        text.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars.split {
            !CharacterSet.alphanumerics.contains($0) && !CharacterSet.nonBaseCharacters.contains($0)
        }.map(String.init).joined(separator: " ")
    }

    private static func allowed(_ text: String) -> Bool {
        WalkthroughPrivacy.instruction(text) && !identity(text).isEmpty
    }

    private static func allowedPrompt(_ text: String) -> Bool {
        allowed(text) && PackingReason.check(text).isEmpty
    }

    private static func plain(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Fold into a copy first. If the entire reply is unusable, preserve
    /// the preceding status, all pending questions and the step number.
    public mutating func apply(
        _ result: BoxContentsStepResponse, sessionID: UUID, step: Int, frameIDs: [UUID], runID: UUID
    ) throws {
        guard sessionID == id, stepIndex == step, canRequest, (1...4).contains(frameIDs.count),
            Set(frameIDs).count == frameIDs.count, frameIDs.allSatisfy({ usedFrames[$0] == nil }),
            !usedRuns.contains(runID),
            let check = CartonCheck(runID: runID, attempts: result.attempts)
        else { throw BoxReviewError.response }
        try result.validate()
        var next = self
        try next.receive(result, frameIDs: frameIDs, check: check)
        self = next
    }

    private mutating func receive(_ result: BoxContentsStepResponse, frameIDs: [UUID], check: CartonCheck) throws {
        let output = result.output
        var seen = Set(findings.compactMap(\.observation.itemRef))
        var loose = Set(unplanned.map { Self.identity($0.observation.label) })
        var accepted = false
        var rejected = result.verification.rejectedCount
        var clues = Set<PackingReason>()
        for finding in output.recordContents {
            guard finding.boxNumber == box.number, frameIDs.indices.contains(finding.frameIndex) else {
                rejected += 1
                continue
            }
            // Even if a label cannot be reused (for instance a duplicate
            // reference), don't prompt for another picture of that box.
            clues.formUnion(PackingReason.check(finding.label))
            guard Self.allowed(finding.label) else {
                rejected += 1
                continue
            }
            let itemID: UUID?
            let source: BoxPlannedItem?
            if let ref = finding.itemRef {
                guard (1...80).contains(ref), sentPlan.indices.contains(ref - 1), seen.insert(ref).inserted else {
                    rejected += 1
                    continue
                }
                itemID = planPreview.ids[ref - 1]
                source = sentPlan[ref - 1]
            } else {
                guard loose.count < 50, loose.insert(Self.identity(finding.label)).inserted else {
                    rejected += 1
                    continue
                }
                itemID = nil
                source = nil
            }
            let sample = BoxFinding(
                id: UUID(), itemID: itemID, observation: finding, frameID: frameIDs[finding.frameIndex],
                step: stepIndex, check: check, plannedQuantity: source?.quantity,
                nameDiffers: source.map { Self.identity($0.label) != Self.identity(finding.label) } ?? false)
            if sample.countDiffers { warn("A visible count differs from the plan. Check the whole group.") }
            if sample.nameDiffers {
                warn("A suggested name differs from the plan. Compare it with the box before linking the item.")
            }
            if finding.confidence < 0.5 { warn("Check uncertain descriptions against the contents.") }
            findings.append(sample)
            accepted = true
        }
        omitted += rejected
        for text in output.guides {
            guard Self.allowedPrompt(text) else {
                rejected += 1
                continue
            }
            accepted = true
            let key = Self.identity(text)
            if guides.count < 6 && !retiredTips.contains(key)
                && !guides.contains(where: { Self.identity($0.text) == key })
            {
                guides.append(CartonPrompt(Self.plain(text)))
            }
        }
        for entry in output.questions {
            guard Self.allowedPrompt(entry.question), entry.options.allSatisfy(Self.allowedPrompt),
                entry.options.count >= 2, Set(entry.options.map(Self.identity)).count == entry.options.count
            else {
                rejected += 1
                continue
            }
            accepted = true
            let key = Self.identity(entry.question)
            if questions.count < 4 && !retiredQuestions.contains(key)
                && !questions.contains(where: { Self.identity($0.text) == key })
            {
                questions.append(CartonPrompt(Self.plain(entry.question), options: entry.options.map(Self.plain)))
            }
        }
        for note in output.notes {
            guard Self.allowedPrompt(note) else {
                rejected += 1
                continue
            }
            accepted = true
            notes.append(Self.plain(note))
        }
        notes = Array(notes.suffix(12))
        for warning in result.verification.warnings where Self.allowedPrompt(warning) { warn(Self.plain(warning)) }
        if let current = output.boxStatus {
            let weight = current.estimatedWeight
            if current.boxNumber == box.number, frameIDs.indices.contains(current.frameIndex),
                weight.map({ $0.lowLb <= $0.highLb && ($0.method.map(Self.allowedPrompt) ?? true) }) ?? true
            {
                status = current
                statusStep = stepIndex
                accepted = true
                if let weight, weight.highLb > 35 {
                    warn("Check the carton rating and consider splitting a heavy load.")
                }
            } else {
                omitted += 1
                rejected += 1
            }
        }
        if !clues.isEmpty {
            reviewReasons = PackingReason.ordered(clues)
            guides.removeAll()
            questions.removeAll()
            warnings.removeAll()
            status = nil
            statusStep = nil
        } else if !accepted && rejected != 0 {
            throw BoxReviewError.response
        }
        usedRuns.insert(check.runID)
        for id in frameIDs { usedFrames[id] = stepIndex }
        stepIndex += 1
    }

    private mutating func warn(_ text: String) {
        if warnings.count < 12 && !warnings.contains(text) { warnings.append(text) }
    }
}
