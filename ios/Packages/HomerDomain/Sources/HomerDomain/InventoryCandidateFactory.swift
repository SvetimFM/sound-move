import Foundation
import HomerContracts

/// Builds one review `InventoryProposal.Candidate` from the gateway's raw `InventoryCandidateItem`
/// plus this device's own flags - the one place `AppEnvironment.findItems` delegates to for this,
/// so the rules below are unit-testable without a live gateway call.
public enum InventoryCandidateFactory {
    /// Fix round 1 item 2 (security pass, "on-device class E pass on response text"): redacts
    /// `roomNotes` - `InventoryCandidates.roomNotes`, the one piece of response text `build`
    /// below doesn't itself own - the same way `build` redacts `label`/`disassemblyNotes`. This
    /// is defense in depth, mirroring `ClassERedaction`'s own doc comment: the gateway's response
    /// has already been through `packages/ai`'s own redaction pass, but nothing downstream of
    /// the network boundary should ever rely on that alone.
    public static func redactRoomNotes(_ roomNotes: String?) -> String? {
        roomNotes.map(ClassERedaction.redactClassE)
    }

    /// - `preparedImageIndices`: every index actually present in the request this response
    ///   answers (`InventoryFromCaptureInput.images.map(\.index)`) - fix round 1 item 3
    ///   ("structural validity"): a `seenInImageIndex` outside this set is dropped rather than
    ///   trusted, even though the gateway's own structural check should already have flagged it.
    ///   A candidate left with no `seenIn` at all this way is also marked `!structurallyValid`,
    ///   since it would otherwise be eligible for "Confirm all" with no capture to actually cite.
    /// - `duplicateOfCandidateIds`/`alreadyInInventory`: resolved by the caller (candidate ids
    ///   depend on every candidate in the same batch; "already in inventory" depends on this
    ///   room's history) and passed straight through.
    public static func build(
        id: UUID, item: InventoryCandidateItem, flags: InventoryItemFlags, duplicateOfCandidateIds: [UUID],
        alreadyInInventory: Bool, preparedImageIndices: Set<Int>,
    ) -> InventoryProposal.Candidate {
        let seenIn: [InventoryProposal.Candidate.SeenIn]
        if preparedImageIndices.contains(item.seenInImageIndex) {
            seenIn = [InventoryProposal.Candidate.SeenIn(imageIndex: item.seenInImageIndex, boundingBox: clamped(item.boundingBox))]
        } else {
            seenIn = []
        }
        return InventoryProposal.Candidate(
            id: id,
            // Fix round 1 item 2: redacted here, the one place every candidate is built, so no
            // caller downstream (the review screen, the committed item.added event) can ever see
            // or store the unredacted text.
            label: ClassERedaction.redactClassE(item.label), category: item.category, quantity: item.quantity,
            quantityIsEstimate: item.quantityIsEstimate, volume: item.volume, weight: item.weight,
            dimensionRange: item.dimensionRange, seenIn: seenIn, fragile: item.fragile,
            disassemblyNotes: item.disassemblyNotes.map(ClassERedaction.redactClassE), confidence: item.confidence,
            plausible: flags.plausible, implausibilityReason: flags.implausibilityReason,
            structurallyValid: flags.structurallyValid && !seenIn.isEmpty, duplicateOfCandidateIds: duplicateOfCandidateIds,
            alreadyInInventory: alreadyInInventory, status: .pending, committedItemId: nil, origin: .model,
        )
    }

    /// Build a local candidate from the dimensions of a detected object's
    /// bounding box. Homer adds its planning allowance for volume and
    /// longest side, then estimates weight from size and category.
    /// The scanner does not measure packed size or weigh furniture.
    /// A person reviews the label and chooses whether to keep the entry.
    /// `sourceCaptureId`: security review fix round 1, L2 - the specific RoomPlan capture this
    /// object's measurement came from, carried on the candidate itself rather than read later
    /// from whichever proposal happens to hold it (`InventoryProposal.
    /// pendingMeasuredCandidates(validAgainst:)`, `InventoryProvenanceBuilder.provenance`).
    public static func buildMeasured(
        id: UUID, object: RoomPlanObject, sourceCaptureId: UUID, duplicateOfCandidateIds: [UUID] = [], alreadyInInventory: Bool = false,
    ) -> InventoryProposal.Candidate {
        let category = RoomPlanCategoryMapping.itemCategory(for: object.category)
        let confidence = measuredConfidence(object.confidence)
        let range = ScanRanges(object)
        let volume = VolumeRange(
            lowCuFt: range.lowVolume, highCuFt: range.highVolume,
            confidence: confidence, method: "measured",
        )
        let density = RoomPlanWeightPriors.density(for: category) ?? RoomPlanWeightPriors.density(for: .other)!
        let weight = WeightRange(
            lowLb: range.pounds(density.lowLbPerCuFt), highLb: range.pounds(density.highLbPerCuFt),
            confidence: nil, method: InventoryEstimate.scanWeight,
        )
        let dimensionRange = DimensionRange(
            lowIn: range.lowInches, highIn: range.highInches, confidence: confidence, method: "measured",
        )
        return InventoryProposal.Candidate(
            id: id, label: measuredLabel(for: object.category), category: category, quantity: 1,
            quantityIsEstimate: false, volume: volume, weight: weight, dimensionRange: dimensionRange,
            seenIn: [], fragile: false, disassemblyNotes: nil, confidence: confidence, plausible: true,
            implausibilityReason: nil, structurallyValid: true, duplicateOfCandidateIds: duplicateOfCandidateIds,
            alreadyInInventory: alreadyInInventory, status: .pending, committedItemId: nil, origin: .measured,
            sourceCaptureId: sourceCaptureId,
        )
    }

    /// The local mapper gives us exact tenths of a foot. Keep the
    /// arithmetic in integer units until the last division. Otherwise
    /// 60 × 1.08 can become 64.80000000000001 and a load can acquire
    /// an extra hundredth of a pound in outward-rounded totals.
    /// The 8 percent allowance is Homer's, not an Apple accuracy rating.
    private struct ScanRanges {
        private let cube: Double
        private let side: Double
        private let scaled: Bool
        private static let allowance = 8.0

        init(_ object: RoomPlanObject) {
            let sides = [object.widthFt, object.lengthFt, object.heightFt]
            let ticks = sides.map { ($0 * 10).rounded() }
            scaled = zip(sides, ticks).allSatisfy { value, tick in
                (0...100).contains(value) && tick / 10 == value
            }
            // With ticks no axis exceeds 1,000. All products, including
            // the percent and density factors, are exactly representable.
            // Keep finer or unrecognized source dimensions as supplied.
            let input = scaled ? ticks : sides
            cube = input[0] * input[1] * input[2]
            side = max(input[0], input[1], input[2]) * 12
        }

        var lowVolume: Double { bound(cube, -Self.allowance, denominator: 100_000) }
        var highVolume: Double { bound(cube, Self.allowance, denominator: 100_000) }
        var lowInches: Double { bound(side, -Self.allowance, denominator: 1_000) }
        var highInches: Double { bound(side, Self.allowance, denominator: 1_000) }

        private func bound(_ value: Double, _ percent: Double, denominator: Double) -> Double {
            scaled ? value * (100 + percent) / denominator : value * (1 + percent / 100)
        }

        func pounds(_ density: Double) -> Double {
            scaled ? cube * density / 1_000 : (lowVolume + highVolume) / 2 * density
        }
    }

    static func measuredConfidence(_ confidence: RoomPlanObjectConfidence) -> Double {
        switch confidence {
        case .low: return 0.6
        case .medium: return 0.8
        case .high: return 0.95
        case .unrecognized: return 0.6
        }
    }

    /// A readable default label from RoomPlan's own category name ("washer_dryer" ->
    /// "Washer dryer") - edited like any other candidate's label before it is confirmed. Public
    /// so a caller (`AppEnvironment.scanRoomPlan`) can compute the same label `buildMeasured`
    /// will use *before* calling it, to check `InventoryDuplicateDetection.isAlreadyInInventory`
    /// first - the same "caller resolves alreadyInInventory, factory just takes the flag" split
    /// `build` above already uses.
    public static func measuredLabel(for category: RoomPlanObjectCategory) -> String {
        let words = category.rawValue.split(separator: "_").map(String.init)
        guard let first = words.first, let firstLetter = first.first else { return category.rawValue }
        let capitalizedFirst = firstLetter.uppercased() + first.dropFirst()
        return ([capitalizedFirst] + words.dropFirst()).joined(separator: " ")
    }

    /// Fix round 1 item 3: "clamp boxes so x+w <= 1 and y+h <= 1" - `BoundingBox.validate()`
    /// already rejects this (schemas/common/BoundingBox.schema.json's own cross-field rule), but
    /// a review candidate is built straight from the gateway's response, before anything here
    /// ever calls `validate()`; clamping instead of merely rejecting keeps an otherwise-good
    /// candidate (right item, right image, a box that's merely a hair too wide) in the batch
    /// with a slightly trimmed box, rather than discarding its whole `seenIn` entry over a
    /// rounding-sized overshoot. `x`/`y` themselves are already schema-bounded to `[0, 1]` by the
    /// gateway's own Ajv validation, so only `width`/`height` need adjusting here.
    static func clamped(_ box: BoundingBox?) -> BoundingBox? {
        guard let box else { return nil }
        let width = max(0, min(box.width, 1 - box.x))
        let height = max(0, min(box.height, 1 - box.y))
        return BoundingBox(x: box.x, y: box.y, width: width, height: height)
    }
}

/// Fix round 1 item 3 ("never use `proposal.id` as a capture source"): builds the provenance
/// `AppEnvironment.inventoryItemEnvelope` needs to confirm one candidate, citing only `seenIn`
/// entries that actually resolve to a real capture via `InventoryProposal.capture(forImageIndex:)`.
///
/// The previous version fell back to `proposal.id` - an `InventoryProposal`'s own id, never a
/// capture's - whenever that resolution failed, which committed a `Provenance` claiming
/// `kind: .capture` while citing an id that was never a capture at all. Skipping that `seenIn`
/// entry instead means a candidate can end up with fewer provenance entries than `seenIn`s (or,
/// in the limit, none at all), which is the honest reflection of "this device cannot actually
/// trace this fact back to a specific photo" - never a fabricated citation.
///
/// RoomPlan 1: renamed from `modelProvenance` - a `.measured` candidate's provenance is not model
/// provenance at all (`extractor.kind: .rule`, the same bucket `ItemCommands.recordObservation`
/// uses for other on-device-derived facts), so the old name stopped describing every case this
/// builds for.
public enum InventoryProvenanceBuilder {
    public static func provenance(for candidate: InventoryProposal.Candidate, proposal: InventoryProposal) -> [Provenance] {
        switch candidate.origin {
        case .model:
            let receipt = candidate.receipt
            let fallback = proposal.task == "walkthrough_step" && proposal.model == proposal.task ? nil : proposal.model
            let source = Extractor(kind: .model, task: proposal.task, taskVersion: receipt?.taskVersion,
                model: receipt?.model ?? fallback, promptVersion: nil, runId: receipt?.runID ?? proposal.runId)
            if proposal.task == "walkthrough_step", candidate.basis == .seen,
                candidate.evidenceMissing && candidate.seenIn.isEmpty {
                return [Provenance(source: .init(kind: .derived, id: "walkthrough_without_photo/1",
                    locator: .init(page: nil, section: "Visual suggestion confirmed without a linked photo",
                        quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)),
                    extractor: source, confidence: candidate.confidence)]
            }
            if proposal.task == "walkthrough_step", candidate.basis == .inferred,
                let reason = candidate.basisReason, !reason.isEmpty, ClassERedaction.canShareDraft(reason),
                MoveTextPrivacy.publicField(reason) {
                // Keep the rationale with the person's decision, without
                // claiming to have photographed the contents of a closed space.
                return [Provenance(
                    source: .init(kind: .derived, id: "walkthrough_inference/1",
                        locator: .init(page: nil, section: reason, quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)),
                    extractor: source, confidence: candidate.confidence)]
            }
            return candidate.seenIn.compactMap { seenIn -> Provenance? in
                guard let captureId = proposal.capture(forImageIndex: seenIn.imageIndex)?.captureId else { return nil }
                return Provenance(
                    source: SourceRef(
                        kind: .capture, id: captureId.uuidString,
                        locator: SourceLocator(page: nil, section: nil, quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: seenIn.boundingBox),
                    ),
                    extractor: source,
                    confidence: candidate.confidence,
                )
            }
        case .measured:
            // Provenance.confidence is null for a `.rule` extractor by convention (docs/
            // architecture/domain-model.md: "null for human input and deterministic rules") -
            // the volume and dimension fields carry the category rank for
            // review. The estimated weight has no such confidence value.
            //
            // Security review fix round 1, L2: cites `candidate.sourceCaptureId` - the specific
            // capture *this* candidate's own measurement came from - never `proposal.
            // roomPlanCaptureId`, which names whichever RoomPlan capture happens to be current
            // for the room *at the moment this proposal was built*. A carried-forward candidate
            // from an older scan could otherwise end up citing a different, newer scan as its
            // provenance (misattribution) once a second device's scan synced in.
            guard let captureId = candidate.sourceCaptureId else { return [] }
            return [
                Provenance(
                    source: SourceRef(kind: .capture, id: captureId.uuidString, locator: nil),
                    extractor: Extractor(kind: .rule, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                    confidence: nil,
                )
            ]
        }
    }
}
