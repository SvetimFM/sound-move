import Foundation
import HomerContracts

/// One room's guided walkthrough (docs/briefs/core-1-guided-walkthrough.md W2; ADR-0009): the
/// harness-side memory a sequence of stateless `walkthrough_step` calls is built on top of. Every
/// field here is `public` to read (views render it) but only `WalkthroughSessionEngine` - the
/// same module - can write it (`internal(set)`), so no actual decision about this session's
/// state can be made from `ios/Homer/` (CORRECTNESS_BAR item 3: "no logic in the app target").
///
/// Pure data: no gateway call, no image bytes (keyframes live in HomerData's own ring buffer,
/// referenced here only by opaque `keyframeId`), no Date() reads of its own (`WalkthroughStepCadence`
/// takes `now` as a parameter so it stays as testable as everything else in this type).
public struct WalkthroughSession: Sendable {
    /// One item the walkthrough has proposed, keyed by the model's own stable `ref` - the live,
    /// deduped-and-refined view `WalkthroughSessionEngine.applyStepResult` keeps up to date.
    public struct ProposedItem: Hashable, Sendable {
        public let ref: String
        public var label: String
        public var category: ItemCategory
        public var quantity: Int
        public var quantityIsEstimate: Bool
        public var volume: VolumeRange
        public var weight: WeightRange
        public var dimensionRange: DimensionRange?
        public var fragile: Bool
        public var disassemblyNotes: String?
        public var confidence: Double
        public var basis: WalkthroughStep.Basis
        public var basisReason: String?
        public var reviewReason: String? = nil
        public var receipt: WalkthroughStep.Receipt? = nil
        public var previouslyCounted = false
        public var frameReference: WalkthroughStep.FrameReference?
        /// The keyframe (HomerData's own ring buffer) this item's `frameReference.frameIndex`
        /// resolved to, at the moment it was proposed - `nil` for an inferred item with nothing
        /// to point to, or if that frame has already aged out of the buffer.
        public var keyframeId: UUID?
        /// The step index this item was last proposed or refined in - informational only
        /// (display ordering never depends on it; `refines` already keeps the list's order
        /// stable instead of moving a refined item to the end).
        public var stepIndex: Int
    }

    /// One `guide` action's own lifecycle: the harness - not the model - tracks `outcome`
    /// ("Done"/"Skip" are taps in `WalkthroughGuidanceCardView", never something the model sets).
    public struct GuidanceEntry: Hashable, Sendable {
        public let id: String
        public let kind: WalkthroughStep.GuidanceKind
        public let target: String
        public let reason: String
        public let priority: WalkthroughStep.GuidancePriority
        public var outcome: WalkthroughStep.GuidanceOutcome
        public var frameReference: WalkthroughStep.FrameReference?
        public var keyframeId: UUID?
        /// The step index this guidance first arrived in - used only for "newest first" ordering
        /// among guidance of the same priority (`WalkthroughSessionEngine.activeGuidance`).
        public let stepIndex: Int
    }

    public struct PendingQuestion: Hashable, Sendable {
        public let id: String
        public let question: String
        public let options: [String]
        public let aboutRef: String?
        public let stepIndex: Int
    }

    /// One keyframe waiting to go out in the next step - `index` (the contract's own
    /// `WalkthroughFrame.index`, 0-3) is assigned only when a step is actually sent
    /// (`WalkthroughSessionEngine.beginStep`), from this array's position, so nothing here ever
    /// needs reindexing as frames come and go.
    public struct PendingFrame: Hashable, Sendable {
        public let keyframeId: UUID
        public let data: String
        public let respondingToGuidanceId: String?
    }

    public let roomKind: RoomKind
    public let roomLabel: String
    public let roomPlanSummary: RoomPlanSummary?
    /// Context this room already had before the walkthrough started (a prior photo-based "Find
    /// items" run's confirmed/rejected candidates, or RoomPlan's measured ones) -
    /// `WalkthroughKnownItemMapper.seededKnownItems`. Always included in full in every step's
    /// `knownItems` (ahead of the walkthrough's own live proposals) - this is pre-existing
    /// household fact, not something a context-size cap should ever drop.
    public let seededKnownItems: [WalkthroughStep.KnownItem]

    public internal(set) var stepIndex: Int
    public internal(set) var items: [ProposedItem]
    /// Every guidance prompt this session has ever seen, oldest first, outcome included -
    /// `activeGuidance` filters/sorts a view of this; the no-nag rule
    /// (`WalkthroughSessionEngine` applying a fresh `guide` action) reads this in full,
    /// regardless of how much of it a future step's own context ends up carrying.
    public internal(set) var guidance: [GuidanceEntry]
    public internal(set) var pendingQuestions: [PendingQuestion]
    public internal(set) var answers: [WalkthroughStep.Answer]
    public internal(set) var notes: [String]
    public internal(set) var roomStatus: WalkthroughStep.RoomStatus?
    public internal(set) var pendingFrames: [PendingFrame]
    public internal(set) var isStepInFlight: Bool
    public internal(set) var lastStepSentAt: Date?
    public internal(set) var usage: [UUID:WalkthroughStep.Usage]=[:]
    var awaiting: UUID?
    var closedQuestions = Set<String>()
    var closedQuestionsByItem = Set<Prompt>()
    struct Prompt: Sendable, Hashable { let item: String?; let text: String }

    init(
        roomKind: RoomKind, roomLabel: String, roomPlanSummary: RoomPlanSummary?, seededKnownItems: [WalkthroughStep.KnownItem],
        stepIndex: Int, items: [ProposedItem], guidance: [GuidanceEntry], pendingQuestions: [PendingQuestion],
        answers: [WalkthroughStep.Answer], notes: [String], roomStatus: WalkthroughStep.RoomStatus?,
        pendingFrames: [PendingFrame], isStepInFlight: Bool, lastStepSentAt: Date?,
    ) {
        self.roomKind = roomKind
        self.roomLabel = roomLabel
        self.roomPlanSummary = roomPlanSummary
        self.seededKnownItems = seededKnownItems
        self.stepIndex = stepIndex
        self.items = items
        self.guidance = guidance
        self.pendingQuestions = pendingQuestions
        self.answers = answers
        self.notes = notes
        self.roomStatus = roomStatus
        self.pendingFrames = pendingFrames
        self.isStepInFlight = isStepInFlight
        self.lastStepSentAt = lastStepSentAt
    }

    /// The guidance card the walkthrough screen shows, or `nil` when nothing is pending - "newest
    /// high priority first" (the brief): the highest-priority still-`.pending` entry, and among
    /// ties the one that arrived most recently.
    public var activeGuidance: GuidanceEntry? {
        guidance.filter { $0.outcome == .pending }.max { lhs, rhs in
            let lhsRank = lhs.priority.rank
            let rhsRank = rhs.priority.rank
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            return lhs.stepIndex < rhs.stepIndex
        }
    }

    /// The question card the walkthrough screen shows, or `nil` - first asked, first shown
    /// (`pendingQuestions` is append-ordered; answering one removes it, so this is always the
    /// oldest still-unanswered question).
    public var activeQuestion: PendingQuestion? {
        pendingQuestions.first
    }

    /// Items still live after every `refines`/dedupe this session has applied - exactly
    /// `items`, named for callers that don't otherwise touch this type's internals.
    public var visibleItems: [ProposedItem] {
        items
    }

    /// Keep only seen-item pictures for review. Pending guidance has a
    /// separate reason to be held while capture is still active.
    public var heldKeyframes: Set<UUID> {
        Set(referencedKeyframeIds)
            .union(pendingFrames.map(\.keyframeId))
            .union(guidance.lazy.filter { $0.outcome == .pending }.compactMap(\.keyframeId))
    }

    public var referencedKeyframeIds: [UUID] {
        Array(Set(items.lazy.filter { $0.basis == .seen }.compactMap(\.keyframeId)))
    }
}

extension WalkthroughStep.GuidancePriority {
    var rank: Int {
        switch self {
        case .low: return 0
        case .normal: return 1
        case .high: return 2
        }
    }
}
