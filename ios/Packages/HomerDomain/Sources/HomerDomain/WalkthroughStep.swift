import Foundation
import HomerContracts

/// Value types for a local camera session. WalkthroughBridge maps the generated wire
/// contract into these types and attaches per-action review reasons before reduction.
public enum WalkthroughStep {
    // --- limits (schemas/README.md "cap every array/string" rule, mirrored here so the reducer
    // enforces the same bounds the eventual schema will) -------------------------------------

    public static let maxRoomLabelLength = 80
    public static let maxFramesPerStep = 4
    /// The gateway caps the entire JSON body at 6 MiB. Reserve one MiB
    /// for bounded context and keys. Base64 is sent without slash escaping.
    public static let maxEncodedFrameBytes = 5 * 1024 * 1024
    public static let maxKnownItems = 300
    public static let maxRefLength = 64
    public static let maxKnownItemLabelLength = 120
    public static let maxGuidanceHistory = 40
    public static let maxAnswers = 20
    public static let maxQuestionLength = 200
    public static let maxAnswerTextLength = 120
    public static let maxNotes = 20
    public static let maxNoteLength = 280
    public static let maxActionsPerStep = 40
    public static let maxGuidanceTargetLength = 120
    public static let maxGuidanceReasonLength = 200
    public static let maxAskUserOptions = 5
    public static let maxAskUserOptionLength = 40
    public static let maxBasisReasonLength = 200
    public static let maxRemainingAreas = 8
    public static let maxRemainingAreaLength = 80
    public static let maxRoomStatusSummaryLength = 200

    // --- input -----------------------------------------------------------------------------

    public struct Input: Hashable, Sendable {
        public let roomKind: RoomKind
        public let roomLabel: String
        public let stepIndex: Int
        public let frames: [Frame]
        public let knownItems: [KnownItem]
        public let guidanceHistory: [GuidanceRecord]
        public let answers: [Answer]
        public let notes: [String]
        public let roomPlanSummary: RoomPlanSummary?

        public init(
            roomKind: RoomKind, roomLabel: String, stepIndex: Int, frames: [Frame], knownItems: [KnownItem],
            guidanceHistory: [GuidanceRecord], answers: [Answer], notes: [String], roomPlanSummary: RoomPlanSummary?,
        ) {
            self.roomKind = roomKind
            self.roomLabel = roomLabel
            self.stepIndex = stepIndex
            self.frames = frames
            self.knownItems = knownItems
            self.guidanceHistory = guidanceHistory
            self.answers = answers
            self.notes = notes
            self.roomPlanSummary = roomPlanSummary
        }
    }

    public struct Frame: Hashable, Sendable {
        /// 0-3, this frame's position among the `frames` sent in the same step.
        public let index: Int
        /// Always `"image_jpeg"` - the contract's only `mediaType`, kept as a literal string
        /// rather than an enum-of-one since the vocabulary brief ("New action types can be
        /// added later") implies more media types are plausible later, exactly like
        /// `InventoryFromCaptureImage.mediaType` already is in HomerContracts.
        public let mediaType: String
        /// Base64, same limits as `InventoryFromCaptureImage.data` - produced by
        /// `InventoryImagePrep` (reused as-is: JPEG, <=1568px, orientation baked in).
        public let data: String
        /// Set when the user followed a guidance prompt to produce this frame (for example
        /// zoomed in) - echoes that guidance's own `id`.
        public let respondingToGuidanceId: String?

        public init(index: Int, mediaType: String = "image_jpeg", data: String, respondingToGuidanceId: String?) {
            self.index = index
            self.mediaType = mediaType
            self.data = data
            self.respondingToGuidanceId = respondingToGuidanceId
        }
    }

    public enum KnownItemStatus: String, Hashable, Sendable {
        case proposed
        case confirmed
        case measured
        case rejected
    }

    public struct KnownItem: Hashable, Sendable {
        public let ref: String
        public let label: String
        public let category: ItemCategory
        public let quantity: Int
        public let status: KnownItemStatus

        public init(ref: String, label: String, category: ItemCategory, quantity: Int, status: KnownItemStatus) {
            self.ref = ref
            self.label = label
            self.category = category
            self.quantity = quantity
            self.status = status
        }
    }

    public enum GuidanceOutcome: String, Hashable, Sendable {
        case pending
        case done
        case skipped
    }

    public struct GuidanceRecord: Hashable, Sendable {
        public let id: String
        public let kind: GuidanceKind
        public let target: String
        public let outcome: GuidanceOutcome

        public init(id: String, kind: GuidanceKind, target: String, outcome: GuidanceOutcome) {
            self.id = id
            self.kind = kind
            self.target = target
            self.outcome = outcome
        }
    }

    public struct Answer: Hashable, Sendable {
        public let questionId: String
        public let question: String
        public let answer: String

        public init(questionId: String, question: String, answer: String) {
            self.questionId = questionId
            self.question = question
            self.answer = answer
        }
    }

    // --- output ------------------------------------------------------------------------------

    public struct Output: Hashable, Sendable {
        public let actions: [Action]
        public let receipt: Receipt?

        public let usage:Usage?

        public init(actions: [Action], receipt: Receipt? = nil, attempts: [GatewayAttempt] = []) {
            self.actions = actions
            self.receipt = receipt
            self.usage = Usage(receipt: receipt, attempts: attempts)
        }
    }

    public enum GuidanceKind: String, Hashable, Sendable, CaseIterable {
        case zoomIn = "zoom_in"
        case open
        case lookInside = "look_inside"
        case lookUnder = "look_under"
        case lookBehind = "look_behind"
        case stepBack = "step_back"
        case pan
        case betterLight = "better_light"
        case holdStill = "hold_still"
        case other
    }

    public enum GuidancePriority: String, Hashable, Sendable {
        case high
        case normal
        case low
    }

    public enum Basis: String, Hashable, Sendable {
        case seen
        case inferred
    }

    public enum Coverage: String, Hashable, Sendable {
        case justStarted = "just_started"
        case partial
        case mostlyCovered = "mostly_covered"
        case complete
    }

    /// One frame-and-box reference an action can carry - `frameIndex` resolves against the
    /// `frames` sent in the *same step* this action came back from; `boundingBox` is normalized
    /// 0-1, same shape as the photo flow's own `BoundingBox`.
    public struct FrameReference: Hashable, Sendable {
        public let frameIndex: Int
        public let boundingBox: BoundingBox?

        public init(frameIndex: Int, boundingBox: BoundingBox?) {
            self.frameIndex = frameIndex
            self.boundingBox = boundingBox
        }
    }

    public struct ProposeItem: Hashable, Sendable {
        public let ref: String
        public let label: String
        public let category: ItemCategory
        public let quantity: Int
        public let quantityIsEstimate: Bool
        public let volume: VolumeRange
        public let weight: WeightRange
        public let dimensionRange: DimensionRange?
        public let fragile: Bool
        public let disassemblyNotes: String?
        public let confidence: Double
        public let basis: Basis
        public let basisReason: String?
        public let frameReference: FrameReference?
        /// The ref of an earlier proposal this one replaces (for example a better count after a
        /// zoom), or `nil` for a brand new item.
        public let refines: String?
        public let reviewReason: String?

        public init(
            ref: String, label: String, category: ItemCategory, quantity: Int, quantityIsEstimate: Bool,
            volume: VolumeRange, weight: WeightRange, dimensionRange: DimensionRange?, fragile: Bool,
            disassemblyNotes: String?, confidence: Double, basis: Basis, basisReason: String?,
            frameReference: FrameReference?, refines: String?, reviewReason: String? = nil,
        ) {
            self.ref = ref
            self.label = label
            self.category = category
            self.quantity = quantity
            self.quantityIsEstimate = quantityIsEstimate
            self.volume = volume
            self.weight = weight
            self.dimensionRange = dimensionRange
            self.fragile = fragile
            self.disassemblyNotes = disassemblyNotes
            self.confidence = confidence
            self.basis = basis
            self.basisReason = basisReason
            self.frameReference = frameReference
            self.refines = refines
            self.reviewReason = reviewReason
        }
    }

    public struct Guide: Hashable, Sendable {
        public let id: String
        public let kind: GuidanceKind
        public let target: String
        public let reason: String
        public let frameReference: FrameReference?
        public let priority: GuidancePriority

        public init(id: String, kind: GuidanceKind, target: String, reason: String, frameReference: FrameReference?, priority: GuidancePriority) {
            self.id = id
            self.kind = kind
            self.target = target
            self.reason = reason
            self.frameReference = frameReference
            self.priority = priority
        }
    }

    public struct AskUser: Hashable, Sendable {
        public let id: String
        public let question: String
        public let options: [String]
        public let aboutRef: String?

        public init(id: String, question: String, options: [String], aboutRef: String?) {
            self.id = id
            self.question = question
            self.options = options
            self.aboutRef = aboutRef
        }
    }

    public struct Note: Hashable, Sendable {
        public let text: String

        public init(text: String) {
            self.text = text
        }
    }

    public struct RoomStatus: Hashable, Sendable {
        public let coverage: Coverage
        public let remainingAreas: [String]
        public let summary: String

        public init(coverage: Coverage, remainingAreas: [String], summary: String) {
            self.coverage = coverage
            self.remainingAreas = remainingAreas
            self.summary = summary
        }
    }

    /// A discriminated union on `type`, mirroring `WalkthroughAction` (ADR-0009: "new action
    /// types can be added later. Older apps ignore types they don't know (generated
    /// `.unrecognized` cases)") - `unrecognized` plays that same role here by hand, so a future
    /// action kind this build doesn't know about is dropped rather than crashing the reducer.
    public enum Action: Hashable, Sendable {
        case proposeItem(ProposeItem)
        case guide(Guide)
        case askUser(AskUser)
        case note(Note)
        case roomStatus(RoomStatus)
        case unrecognized(String)
    }
}
