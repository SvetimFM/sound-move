import Foundation
import HomerContracts

/// A room's `inventory_from_capture` run, awaiting batch review (docs/architecture/
/// domain-model.md "Proposals and the commit policy": "Items proposed from captures are always
/// reviewed, in batches"; docs/briefs/phase-1c-inventory-review.md). Shaped differently from
/// `Proposal` (one candidate per scalar fact, built for `extract_quote`'s fields): this phase's
/// candidates are whole items, grouped by category in the UI and each independently confirmed,
/// edited, merged or rejected, with their own plausibility and duplicate flags - a flat
/// `[Proposal.Candidate]` has no room for a candidate's mutable label/category/quantity or those
/// per-item flags. Local only, never synced, like `Proposal` (its own doc comment's reasoning -
/// a cross-device review handoff - applies here too, and is deferred the same way).
public struct InventoryProposal: Identifiable, Hashable, Sendable, Codable {
    /// One image this run sent to the gateway, and the capture it came from - lets a candidate's
    /// `seenIn` resolve back to an actual capture, for the review UI's thumbnail and for
    /// `ItemCommands.recordObservation` once the candidate is confirmed.
    public struct SourceImage: Hashable, Sendable, Codable {
        public let index: Int
        public let captureId: UUID
        public let takenAt: Date

        public init(index: Int, captureId: UUID, takenAt: Date) {
            self.index = index
            self.captureId = captureId
            self.takenAt = takenAt
        }
    }

    public let id: UUID
    public let householdId: UUID
    public let homeId: UUID
    public let roomId: UUID
    public let task: String
    public let model: String
    public let runId: UUID
    /// `InventoryCandidates.roomNotes` - a free-text note about the room overall, shown once above
    /// the review list.
    public let roomNotes: String?
    /// Core 1 fix round 1 (finding 1): `var`, not `let` - `resolvingPendingCapture` appends to
    /// this once a walkthrough candidate's pending keyframe is actually persisted as a real
    /// capture at confirm time. Every other flow still only ever sets this once, at build time.
    public var images: [SourceImage]
    public var candidates: [Candidate]
    public let createdAt: Date
    /// Fix round 1 item 8 ("which photos are scanned"): how many captures this room had in total
    /// when this run started - `images.count` (<= `CaptureSelection.maxCapturesPerRun`) is how
    /// many of those were actually sent; the review screen shows "Scanned \(images.count) of
    /// \(totalCapturesInRoom) photos" and a "Scan the rest" action when more remain. Defaults to
    /// `images.count` for a caller (a test, mainly) that doesn't care about this distinction.
    public let totalCapturesInRoom: Int
    /// RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md): the room's RoomPlan capture this
    /// run's `.measured` candidates (if any) cite as their provenance source - `nil` when this
    /// room has no RoomPlan scan. A measured candidate's own `seenIn` has no meaning (it was
    /// never "seen" in one of `images`), so this is tracked separately rather than folded into
    /// `images`, which stays exactly what it always was: the photos this run sent to the gateway.
    public let roomPlanCaptureId: UUID?
    /// Device-local scope for new batches, including a decision without a photo.
    public let moveId: UUID?

    public init(
        id: UUID, householdId: UUID, homeId: UUID, roomId: UUID, task: String, model: String, runId: UUID,
        roomNotes: String?, images: [SourceImage], candidates: [Candidate], createdAt: Date, totalCapturesInRoom: Int? = nil,
        roomPlanCaptureId: UUID? = nil, moveId: UUID? = nil,
    ) {
        self.id = id
        self.householdId = householdId
        self.homeId = homeId
        self.roomId = roomId
        self.task = task
        self.model = model
        self.runId = runId
        self.roomNotes = roomNotes
        self.images = images
        self.candidates = candidates
        self.createdAt = createdAt
        self.totalCapturesInRoom = totalCapturesInRoom ?? images.count
        self.roomPlanCaptureId = roomPlanCaptureId
        self.moveId = moveId
    }

    /// The capture a `SeenIn.imageIndex` refers to, or `nil` if this proposal's own `images` list
    /// doesn't cover it. Fix round 1 item 3: this is *not* purely defensive - the gateway's own
    /// structural check can flag an out-of-range `seenInImageIndex` without the app discarding
    /// the candidate outright, so a caller resolving `seenIn` by image index must still handle
    /// `nil` here; `findItems` additionally drops any `seenIn` entry whose index isn't in the
    /// prepared set before a candidate is ever built, but this stays a real, reachable case for
    /// any index this proposal's own `images` genuinely doesn't cover.
    public func capture(forImageIndex imageIndex: Int) -> SourceImage? {
        images.first { $0.index == imageIndex }
    }

    public func index(ofCandidateId candidateId: UUID) -> Int? {
        candidates.firstIndex { $0.id == candidateId }
    }

    /// Resolve a pending reference in a proposed commit. Multiple items
    /// using the same stored frame have distinct boxes on one image. This
    /// value is published only when the photo and item events commit.
    public func resolvingPendingCapture(candidateId: UUID, captureId: UUID, takenAt: Date) -> InventoryProposal {
        var proposal = self
        guard let index = proposal.index(ofCandidateId: candidateId), proposal.candidates[index].pendingKeyframeId != nil else { return proposal }
        let imageIndex: Int
        if let stored = proposal.images.first(where: { $0.captureId == captureId }) {
            imageIndex = stored.index
        } else {
            imageIndex = proposal.images.count
            proposal.images.append(SourceImage(index: imageIndex, captureId: captureId, takenAt: takenAt))
        }
        proposal.candidates[index].seenIn = [Candidate.SeenIn(imageIndex: imageIndex, boundingBox: proposal.candidates[index].pendingBoundingBox)]
        proposal.candidates[index].pendingKeyframeId = nil
        proposal.candidates[index].pendingBoundingBox = nil
        return proposal
    }

    /// The pending keyframe was looked for in the buffer and genuinely wasn't there any more
    /// (should be rare - "Finish room" already flags a missing *referenced* keyframe as
    /// `evidenceMissing` before review ever opens, so this only catches a frame that aged out of
    /// the buffer's own hard cap during the review session itself). Clears `pendingKeyframeId`
    /// without adding a `seenIn` entry, rather than leaving a dangling reference to a capture
    /// that was never actually persisted - the confirm itself still proceeds (the user already
    /// said yes), just with no photo evidence to cite.
    public func droppingMissingPendingCapture(candidateId: UUID) -> InventoryProposal {
        var proposal = self
        guard let index = proposal.index(ofCandidateId: candidateId) else { return proposal }
        proposal.candidates[index].pendingKeyframeId = nil
        proposal.candidates[index].pendingBoundingBox = nil
        proposal.candidates[index].evidenceMissing = true
        return proposal
    }

    /// This proposal's still-pending RoomPlan-measured candidates - the ones `AppEnvironment.
    /// findItems` and `scanRoomPlan` carry forward into a fresh proposal untouched (a `.measured`
    /// candidate's own provenance cites its RoomPlan capture directly, never a proposal's
    /// task/model/runId, so carrying it forward across runs - unlike a `.model` candidate, which
    /// each fresh "Find items" run fully replaces - never misattributes anything).
    ///
    /// Fix round 1 finding 2 (correctness review, "a race can orphan a scan"): pulled out of
    /// `AppEnvironment` into HomerDomain so this decision - which candidates count as
    /// still-pending-measured - has its own test (`InventoryProposalTests`), not only exercised
    /// indirectly through `AppEnvironment`, which has no test target. Both call sites re-read
    /// this from the store (`store.inventoryProposal(roomId:)`) and re-evaluate it immediately
    /// before saving a new proposal, rather than trusting a value read before a long-running
    /// gateway round trip - a concurrent scan, or a sync merge from another household device,
    /// can replace this room's measured candidates while that round trip is in flight.
    public var pendingMeasuredCandidates: [Candidate] {
        candidates.filter { $0.origin == .measured && $0.status == .pending }
    }

    /// `pendingMeasuredCandidates`, further dropping any candidate whose own `sourceCaptureId`
    /// isn't among `captures` - security review fix round 1, L2 ("a deleted scan's measured
    /// items must not resurface or cite the wrong capture"). Once a RoomPlan capture is deleted,
    /// its `capture.deleted` event removes it from this room's own capture list; a still-pending
    /// measured candidate that scan produced has nothing left to truthfully cite, so it is
    /// dropped here rather than carried forward into a fresh proposal. A candidate with no
    /// `sourceCaptureId` at all (never expected for `.measured` - every real one sets it) is
    /// dropped too, failing closed rather than carrying forward something with no source to
    /// validate against.
    public func pendingMeasuredCandidates(validAgainst captures: [CaptureProjection]) -> [Candidate] {
        let captureIds = Set(captures.map(\.id))
        return pendingMeasuredCandidates.filter { candidate in
            guard let sourceCaptureId = candidate.sourceCaptureId else { return false }
            return captureIds.contains(sourceCaptureId)
        }
    }
}

extension InventoryProposal {
    public enum CandidateStatus: String, Hashable, Sendable, Codable {
        /// Awaiting a review decision.
        case pending
        /// Committed as an `item.added` event; `committedItemId` is set.
        case confirmed
        /// Proposal status only - the brief's "rejections are proposal status only, not events".
        case rejected
        /// Folded into another candidate by "merge flagged duplicates"; never itself committed.
        case mergedAway
    }

    /// One candidate inventory item, adapted from `InventoryCandidateItem` plus this device's own
    /// review state. `label`/`category`/`quantity`/`quantityIsEstimate` are `var`: "edit" changes
    /// them in place before the candidate is confirmed (docs/briefs/phase-1c-inventory-review.md
    /// deliverable 2, "edit (label, category, quantity)") - what actually commits is whatever
    /// these hold at the moment of `confirm`, with no separate `item.corrected` needed for an
    /// edit made before confirming (there is nothing committed yet to correct). Editing an
    /// *already-confirmed* candidate instead calls `ItemCommands.correctItem` and leaves these
    /// fields as the display mirror of what was last committed.
    public struct Candidate: Identifiable, Hashable, Sendable, Codable {
        /// One place this candidate was seen: an image index (resolved to a capture via
        /// `InventoryProposal.capture(forImageIndex:)`) plus its bounding box there, if any.
        /// Normally one entry; more than one only after a merge folds a flagged duplicate (seen
        /// in a different image) into this candidate.
        public struct SeenIn: Hashable, Sendable, Codable {
            public let imageIndex: Int
            public let boundingBox: BoundingBox?

            public init(imageIndex: Int, boundingBox: BoundingBox?) {
                self.imageIndex = imageIndex
                self.boundingBox = boundingBox
            }
        }

        /// RoomPlan 1: where this candidate came from - `inventory_from_capture`'s model, reading
        /// photos, or a RoomPlan scan's own direct measurement. `InventoryProvenanceBuilder`
        /// branches on this to build the right `Provenance` (`.model` extractor citing the
        /// gateway run, vs. `.rule` extractor citing the RoomPlan capture directly), and
        /// `InventoryDuplicateDetection.duplicateOfMeasured` uses it to find this room's already-
        /// pending measured candidates to dedupe fresh photo candidates against.
        public enum Origin: String, Hashable, Sendable, Codable {
            /// From `inventory_from_capture`'s model output, reading this room's photos.
            case model
            /// From a RoomPlan scan's own object detection - a direct measurement, not a model
            /// guess (`InventoryCandidateFactory.buildMeasured`).
            case measured
        }

        public let id: UUID
        public var label: String
        public var category: ItemCategory
        /// Stored only after the count changes. Older proposals decode without the key.
        public private(set) var originalRangeCount: Int?
        public var quantity: Int {
            willSet {
                if newValue != quantity && originalRangeCount == nil { originalRangeCount = quantity }
            }
        }
        public var sizingChanged: Bool { originalRangeCount.map { $0 != quantity } ?? false }
        public var reviewedVolume: VolumeRange {
            if sizingChanged { return .init(lowCuFt: 0, highCuFt: 0, confidence: nil, method: "review_quantity") }
            guard origin == .model else { return volume }
            return .init(lowCuFt: volume.lowCuFt, highCuFt: volume.highCuFt,
                         confidence: volume.confidence, method: InventoryEstimate.photoMethod(volume.method))
        }
        public var reviewedWeight: WeightRange {
            if sizingChanged { return .init(lowLb: 0, highLb: 0, confidence: nil, method: "review_quantity") }
            return InventoryEstimate.weight(weight, origin: origin)
        }
        public var reviewedDimensions: DimensionRange? {
            guard let dimensionRange, origin == .model else { return dimensionRange }
            return .init(lowIn: dimensionRange.lowIn, highIn: dimensionRange.highIn,
                         confidence: dimensionRange.confidence, method: InventoryEstimate.photoMethod(dimensionRange.method))
        }
        public var quantityIsEstimate: Bool
        public let volume: VolumeRange
        public let weight: WeightRange
        public let dimensionRange: DimensionRange?
        public var seenIn: [SeenIn]
        public let fragile: Bool
        /// Fix round 1 item 1: `var`, not `let` - the edit sheet lets the user edit or clear this
        /// before confirming, the same as `label`/`category`/`quantity` already do for a still-
        /// `.pending` candidate.
        public var disassemblyNotes: String?
        public let confidence: Double
        /// From `InventoryVerificationFlags` - false when a plausibility check for this candidate
        /// (by its original index in the gateway response) failed.
        public let plausible: Bool
        public let implausibilityReason: String?
        /// Fix round 1 item 3: false when a *structural* check (range ordering, bounding box,
        /// image index or quantity) for this candidate failed - never eligible for "Confirm all"
        /// (`InventoryReviewPolicy.isEligibleForConfirmAll`), regardless of confidence or
        /// plausibility.
        public let structurallyValid: Bool
        /// Other candidates' ids this one was flagged as a likely duplicate of (resolved from the
        /// verification report's by-index pairs to stable candidate ids when this proposal is
        /// built, so the mapping survives candidates being reordered for display).
        public internal(set) var duplicateOfCandidateIds: [UUID]
        /// Fix round 1 item 7: true when this candidate plausibly names an item this room
        /// already has a confirmed `item.added` for, from an earlier "Find items" run -
        /// `InventoryDuplicateDetection.isAlreadyInInventory`, computed once when this proposal is
        /// built. Excluded from "Confirm all" and shown its own "Already in your inventory" flag,
        /// so re-running "Find items" on photos that were already reviewed doesn't re-commit them.
        public var alreadyInInventory: Bool
        public var status: CandidateStatus
        /// Set once `status == .confirmed`.
        public var committedItemId: UUID?
        /// Defaults to `.model`: every candidate before RoomPlan 1 came from
        /// `inventory_from_capture`, and every existing call site (`InventoryCandidateFactory.
        /// build`, every test that builds a `Candidate` by hand) still means exactly that.
        public var origin: Origin
        /// Security review fix round 1, L2 ("measured candidates outlive their RoomPlan capture
        /// and can cite the wrong capture"): the specific RoomPlan capture a `.measured`
        /// candidate's own measurement came from (`AppEnvironment.scanRoomPlan`), set once at
        /// build time and never reinterpreted. `nil` for a `.model` candidate - those cite
        /// captures through `seenIn` instead.
        ///
        /// Before this field existed, `InventoryProvenanceBuilder.provenance` read
        /// `proposal.roomPlanCaptureId` instead - *this* proposal's current RoomPlan capture at
        /// the moment a fresh "Find items" run builds it, not necessarily the capture this
        /// specific candidate (possibly carried forward from an older proposal) was actually
        /// measured from. That let a newer scan's capture id get attached as "provenance" to an
        /// older scan's still-pending candidates (misattribution), and let a *deleted* scan's
        /// candidates keep citing a capture that no longer exists. `InventoryProposal.
        /// pendingMeasuredCandidates(validAgainst:)` uses this field to drop a candidate once its
        /// own source capture is gone, instead of carrying it forward regardless.
        public let sourceCaptureId: UUID?
        /// Actual producing step when known. Absent in older reviews.
        public internal(set) var receipt: WalkthroughStep.Receipt? = nil
        /// Core 1 (docs/briefs/core-1-guided-walkthrough.md; ADR-0009): whether this candidate
        /// is something the model actually saw, or something it inferred without seeing it (for
        /// example a closed closet's likely contents) - `.seen` for every candidate before Core
        /// 1 (the photo flow has no "inferred" concept at all) and for every `.measured`
        /// candidate (RoomPlan measured it directly; "inferred" has no meaning there). The
        /// review screen shows `.inferred` as "Homer's estimate", with `basisReason` alongside
        /// it (CORRECTNESS_BAR item 9: uncertainty said out loud).
        public let basis: Basis
        /// Why this candidate was inferred rather than seen - set only when `basis == .inferred`
        /// (mirrors the contract's own "basisReason... required when inferred").
        public let basisReason: String?
        /// Core 1 fix round 1, finding 1 (ADR-0009 "only keyframes that support a confirmed item
        /// are kept"): the walkthrough keyframe this still-`.pending`, `basis == .seen` candidate's
        /// evidence lives in, in memory only (`WalkthroughKeyframeBuffer`) - never yet persisted
        /// as a real capture. `seenIn`/`images` stay empty for this candidate until
        /// `resolvingPendingCapture` turns this into a real `seenIn` entry, which only ever
        /// happens from the confirm path. `nil` for every candidate from every other flow (photo,
        /// RoomPlan), and for a walkthrough candidate once it has been confirmed, rejected, or
        /// whose keyframe went missing (`evidenceMissing` instead).
        public var pendingKeyframeId: UUID?
        /// The box `pendingKeyframeId`'s frame was seen in, normalized 0-1 - carried alongside
        /// `pendingKeyframeId` since there is no persisted `seenIn` entry yet to hold it.
        public var pendingBoundingBox: BoundingBox?
        /// Core 1 fix round 1, finding 2: true when this `basis == .seen` candidate's own keyframe
        /// is gone - evicted from the walkthrough's bounded in-memory ring buffer, or never
        /// resolved at all - so there is nothing to show or ever persist as evidence. The review
        /// screen shows "Check this: no photo" rather than ever silently rendering this as a
        /// plain "seen" item with no thumbnail.
        public var evidenceMissing: Bool

        public init(
            id: UUID, label: String, category: ItemCategory, quantity: Int, quantityIsEstimate: Bool,
            volume: VolumeRange, weight: WeightRange, dimensionRange: DimensionRange?, seenIn: [SeenIn],
            fragile: Bool, disassemblyNotes: String?, confidence: Double, plausible: Bool,
            implausibilityReason: String?, structurallyValid: Bool = true, duplicateOfCandidateIds: [UUID],
            alreadyInInventory: Bool = false, status: CandidateStatus, committedItemId: UUID?,
            origin: Origin = .model, sourceCaptureId: UUID? = nil, basis: Basis = .seen, basisReason: String? = nil,
            pendingKeyframeId: UUID? = nil, pendingBoundingBox: BoundingBox? = nil, evidenceMissing: Bool = false,
        ) {
            self.id = id
            self.label = label
            self.category = category
            self.quantity = quantity
            self.quantityIsEstimate = quantityIsEstimate
            self.volume = volume
            self.weight = weight
            self.dimensionRange = dimensionRange
            self.seenIn = seenIn
            self.fragile = fragile
            self.disassemblyNotes = disassemblyNotes
            self.confidence = confidence
            self.plausible = plausible
            self.implausibilityReason = implausibilityReason
            self.structurallyValid = structurallyValid
            self.duplicateOfCandidateIds = duplicateOfCandidateIds
            self.alreadyInInventory = alreadyInInventory
            self.status = status
            self.committedItemId = committedItemId
            self.origin = origin
            self.sourceCaptureId = sourceCaptureId
            self.basis = basis
            self.basisReason = basisReason
            self.pendingKeyframeId = pendingKeyframeId
            self.pendingBoundingBox = pendingBoundingBox
            self.evidenceMissing = evidenceMissing
        }
    }
}

extension InventoryProposal.Candidate {
    /// Core 1: `.seen` (the default for every candidate before Core 1) or `.inferred` - see
    /// `basis`'s own doc comment.
    public enum Basis: String, Hashable, Sendable, Codable {
        case seen
        case inferred
    }
}
