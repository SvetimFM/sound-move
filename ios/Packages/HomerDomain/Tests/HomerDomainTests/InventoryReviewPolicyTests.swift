import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func candidate(
    confidence: Double, plausible: Bool = true, status: InventoryProposal.CandidateStatus = .pending,
    quantity: Int = 1, quantityIsEstimate: Bool = false, seenIn: [InventoryProposal.Candidate.SeenIn] = [.init(imageIndex: 0, boundingBox: nil)],
    structurallyValid: Bool = true, duplicateOfCandidateIds: [UUID] = [], alreadyInInventory: Bool = false,
    id: UUID = UUID(), origin: InventoryProposal.Candidate.Origin = .model,
) -> InventoryProposal.Candidate {
    InventoryProposal.Candidate(
        id: id, label: "Blue sofa", category: .furniture, quantity: quantity, quantityIsEstimate: quantityIsEstimate,
        volume: VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "inventory_from_capture"),
        weight: WeightRange(lowLb: 100, highLb: 180, confidence: 0.6, method: "inventory_from_capture"),
        dimensionRange: nil, seenIn: seenIn, fragile: false, disassemblyNotes: nil, confidence: confidence,
        plausible: plausible, implausibilityReason: nil, structurallyValid: structurallyValid,
        duplicateOfCandidateIds: duplicateOfCandidateIds, alreadyInInventory: alreadyInInventory, status: status, committedItemId: nil,
        origin: origin,
    )
}

// --- isEligibleForConfirmAll: table-driven -------------------------------------------------------

private struct EligibilityCase {
    let name: String
    let candidate: InventoryProposal.Candidate
    let eligible: Bool
}

private let eligibilityCases: [EligibilityCase] = [
    EligibilityCase(name: "pending, high confidence, plausible", candidate: candidate(confidence: 0.9), eligible: true),
    EligibilityCase(
        name: "pending, exactly at the threshold",
        candidate: candidate(confidence: InventoryReviewPolicy.confirmAllConfidenceThreshold), eligible: true,
    ),
    EligibilityCase(name: "below the confidence threshold", candidate: candidate(confidence: 0.5), eligible: false),
    EligibilityCase(name: "implausible, even at high confidence", candidate: candidate(confidence: 0.95, plausible: false), eligible: false),
    EligibilityCase(name: "already confirmed", candidate: candidate(confidence: 0.95, status: .confirmed), eligible: false),
    EligibilityCase(name: "rejected", candidate: candidate(confidence: 0.95, status: .rejected), eligible: false),
    EligibilityCase(name: "merged away", candidate: candidate(confidence: 0.95, status: .mergedAway), eligible: false),
    // Fix round 1 item 3: a structural-check failure excludes a candidate from "Confirm all",
    // even at high confidence and otherwise plausible.
    EligibilityCase(name: "structurally invalid, even at high confidence", candidate: candidate(confidence: 0.95, structurallyValid: false), eligible: false),
    // Fix round 1 item 6: a duplicate flag now excludes a candidate from "Confirm all" too.
    EligibilityCase(name: "flagged as a likely duplicate", candidate: candidate(confidence: 0.95, duplicateOfCandidateIds: [UUID()]), eligible: false),
    // Fix round 1 item 7: already in the household's inventory from an earlier run.
    EligibilityCase(name: "already in inventory", candidate: candidate(confidence: 0.95, alreadyInInventory: true), eligible: false),
]

// --- firstPendingDuplicateTarget: the Merge button's own targeting rule (fix round 1 item 6) --

@Test func confirmAllEligibility() {
    for testCase in eligibilityCases {
        #expect(
            InventoryReviewPolicy.isEligibleForConfirmAll(testCase.candidate) == testCase.eligible,
            "case: \(testCase.name)",
        )
    }
}

// --- merge -----------------------------------------------------------------------------------

@Test func mergeSumsQuantityAndUnionsSeenInAndForcesAnEstimate() {
    let target = candidate(confidence: 0.8, quantity: 1, quantityIsEstimate: false, seenIn: [.init(imageIndex: 0, boundingBox: nil)])
    let source = candidate(confidence: 0.6, quantity: 2, quantityIsEstimate: false, seenIn: [.init(imageIndex: 1, boundingBox: nil)])

    let merged = InventoryReviewPolicy.merge(source, into: target)

    #expect(merged.quantity == 3)
    #expect(merged.quantityIsEstimate == true)
    #expect(merged.seenIn.map(\.imageIndex).sorted() == [0, 1])
    // The target's own label/category/confidence remain the representative values.
    #expect(merged.label == target.label)
    #expect(merged.confidence == target.confidence)
}

/// Fix round 1 finding 4 (the lead): merging a photo candidate into its RoomPlan-measured
/// duplicate describes *one* physical item RoomPlan already counted once - before this fix,
/// `merge` always summed quantity regardless of origin, so this case wrongly ended up at 2.
@Test func mergeKeepsTheMeasuredTargetsQuantityAndVolumeInsteadOfSumming() {
    let target = candidate(
        confidence: 0.95, quantity: 1, quantityIsEstimate: false, seenIn: [], origin: .measured,
    )
    let source = candidate(confidence: 0.6, quantity: 1, quantityIsEstimate: false, seenIn: [.init(imageIndex: 0, boundingBox: nil)])

    let merged = InventoryReviewPolicy.merge(source, into: target)

    #expect(merged.quantity == 1)
    #expect(merged.quantityIsEstimate == false)
    #expect(merged.volume == target.volume)
    #expect(merged.weight == target.weight)
    // Provenance still folds in: the photo's own seenIn is still unioned.
    #expect(merged.seenIn.map(\.imageIndex) == [0])
}

/// The brief's own case stays intact: two *model* candidates (two photos of the same item)
/// still sum, exactly as `mergeSumsQuantityAndUnionsSeenInAndForcesAnEstimate` above checks -
/// this is the same assertion restated with an explicit `.model` target, so the fix (branching
/// on `target.origin`) can't regress it silently.
@Test func mergeStillSumsQuantityWhenBothSidesAreModelOrigin() {
    let target = candidate(confidence: 0.8, quantity: 1, quantityIsEstimate: false, seenIn: [], origin: .model)
    let source = candidate(confidence: 0.6, quantity: 1, quantityIsEstimate: false, seenIn: [], origin: .model)

    let merged = InventoryReviewPolicy.merge(source, into: target)

    #expect(merged.quantity == 2)
    #expect(merged.quantityIsEstimate == true)
}

// --- firstPendingDuplicateTarget: the Merge button's own targeting rule (fix round 1 item 6) ----

@Test func firstPendingDuplicateTargetReturnsAStillPendingDuplicate() {
    let otherId = UUID()
    let other = candidate(confidence: 0.8, id: otherId)
    let candidateWithFlag = candidate(confidence: 0.8, duplicateOfCandidateIds: [otherId])

    #expect(InventoryReviewPolicy.firstPendingDuplicateTarget(for: candidateWithFlag, in: [other, candidateWithFlag]) == otherId)
}

/// This is the bug fix: before, the Merge button stayed visible and targeted `otherId` even
/// after `other` was confirmed, so tapping it silently did nothing (`mergeInventoryCandidates`
/// already no-ops on a non-pending target). Now there is no pending target left to find, so the
/// caller knows to hide the button instead.
@Test func firstPendingDuplicateTargetReturnsNilOnceTheFlaggedDuplicateIsNoLongerPending() {
    let otherId = UUID()
    let confirmedOther = candidate(confidence: 0.8, status: .confirmed, id: otherId)
    let candidateWithFlag = candidate(confidence: 0.8, duplicateOfCandidateIds: [otherId])

    #expect(InventoryReviewPolicy.firstPendingDuplicateTarget(for: candidateWithFlag, in: [confirmedOther, candidateWithFlag]) == nil)
}

@Test func firstPendingDuplicateTargetSkipsANonPendingFlagInFavorOfAPendingOne() {
    let rejectedId = UUID()
    let pendingId = UUID()
    let rejected = candidate(confidence: 0.8, status: .rejected, id: rejectedId)
    let pending = candidate(confidence: 0.8, id: pendingId)
    let candidateWithFlags = candidate(confidence: 0.8, duplicateOfCandidateIds: [rejectedId, pendingId])

    #expect(InventoryReviewPolicy.firstPendingDuplicateTarget(for: candidateWithFlags, in: [rejected, pending, candidateWithFlags]) == pendingId)
}

/// Fix round 1 finding 3 (correctness review): `AppEnvironment.findItems` appends a candidate's
/// measured-duplicate id *after* any model-flagged ones, so before this fix a candidate flagged
/// as a duplicate of both a (still-pending) model candidate and a (still-pending) measured one
/// always merged into the model candidate - the first entry in `duplicateOfCandidateIds` - even
/// though "a measured candidate wins the volume when both describe one item" (the brief).
@Test func firstPendingDuplicateTargetPrefersAMeasuredTargetOverAModelOneRegardlessOfOrder() {
    let modelId = UUID()
    let measuredId = UUID()
    let modelTarget = candidate(confidence: 0.8, id: modelId, origin: .model)
    let measuredTarget = candidate(confidence: 0.95, id: measuredId, origin: .measured)
    // Order in `duplicateOfCandidateIds` matches `findItems`'s own construction: model ids first,
    // the measured id appended last.
    let flagged = candidate(confidence: 0.8, duplicateOfCandidateIds: [modelId, measuredId])

    #expect(InventoryReviewPolicy.firstPendingDuplicateTarget(for: flagged, in: [modelTarget, measuredTarget, flagged]) == measuredId)
}

/// The reverse order still prefers measured - this is a preference by `origin`, not by array
/// position.
@Test func firstPendingDuplicateTargetPrefersMeasuredEvenListedFirst() {
    let modelId = UUID()
    let measuredId = UUID()
    let modelTarget = candidate(confidence: 0.8, id: modelId, origin: .model)
    let measuredTarget = candidate(confidence: 0.95, id: measuredId, origin: .measured)
    let flagged = candidate(confidence: 0.8, duplicateOfCandidateIds: [measuredId, modelId])

    #expect(InventoryReviewPolicy.firstPendingDuplicateTarget(for: flagged, in: [modelTarget, measuredTarget, flagged]) == measuredId)
}
