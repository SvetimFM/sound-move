import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

// --- pendingMeasuredCandidates (fix round 1 finding 2, "a race can orphan a scan") -------------

private func candidate(
    id: UUID = UUID(), origin: InventoryProposal.Candidate.Origin, status: InventoryProposal.CandidateStatus,
    sourceCaptureId: UUID? = nil,
) -> InventoryProposal.Candidate {
    InventoryProposal.Candidate(
        id: id, label: "Sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
        volume: VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.9, method: "measured"),
        weight: WeightRange(lowLb: 100, highLb: 180, confidence: 0.9, method: "measured"),
        dimensionRange: nil, seenIn: [], fragile: false, disassemblyNotes: nil, confidence: 0.9,
        plausible: true, implausibilityReason: nil, structurallyValid: true, duplicateOfCandidateIds: [],
        alreadyInInventory: false, status: status, committedItemId: nil, origin: origin, sourceCaptureId: sourceCaptureId,
    )
}

private func proposal(candidates: [InventoryProposal.Candidate]) -> InventoryProposal {
    InventoryProposal(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), task: "roomplan_scan",
        model: "roomplan", runId: UUID(), roomNotes: nil, images: [], candidates: candidates, createdAt: Date(),
    )
}

private func capture(id: UUID, mediaType: CaptureAddedMediaType = .roomplanSummary) -> CaptureProjection {
    CaptureProjection(
        id: id, householdId: UUID(), homeId: UUID(), roomId: UUID(), moveId: nil, mediaType: mediaType,
        widthPx: nil, heightPx: nil, byteCount: 1000, sha256: String(repeating: "ab", count: 32),
        takenAt: Date(), custodyPoint: .survey, source: .roomplanScan,
    )
}

@Test func pendingMeasuredCandidatesIncludesOnlyPendingMeasuredOnes() {
    let pendingMeasured = candidate(origin: .measured, status: .pending)
    let confirmedMeasured = candidate(origin: .measured, status: .confirmed)
    let pendingModel = candidate(origin: .model, status: .pending)

    let result = proposal(candidates: [pendingMeasured, confirmedMeasured, pendingModel]).pendingMeasuredCandidates

    #expect(result.map(\.id) == [pendingMeasured.id])
}

@Test func pendingMeasuredCandidatesExcludesRejectedAndMergedAwayMeasuredOnes() {
    let rejected = candidate(origin: .measured, status: .rejected)
    let mergedAway = candidate(origin: .measured, status: .mergedAway)

    #expect(proposal(candidates: [rejected, mergedAway]).pendingMeasuredCandidates.isEmpty)
}

@Test func pendingMeasuredCandidatesIsEmptyForAProposalWithNoCandidates() {
    #expect(proposal(candidates: []).pendingMeasuredCandidates.isEmpty)
}

// --- pendingMeasuredCandidates(validAgainst:) (security review fix round 1, L2) ----------------
// "a deleted scan's measured items must not resurface or cite the wrong capture"

@Test func pendingMeasuredCandidatesValidAgainstKeepsACandidateWhoseSourceCaptureStillExists() {
    let captureId = UUID()
    let measured = candidate(origin: .measured, status: .pending, sourceCaptureId: captureId)

    let result = proposal(candidates: [measured]).pendingMeasuredCandidates(validAgainst: [capture(id: captureId)])

    #expect(result.map(\.id) == [measured.id])
}

/// This is the bug the fix closes: before `sourceCaptureId` existed, a measured candidate's
/// provenance came from the *proposal's* `roomPlanCaptureId`, so deleting the RoomPlan capture
/// that produced it had no effect on the candidate itself - it kept being carried forward into
/// every fresh "Find items" run. Now it is dropped once its own source capture is gone.
@Test func pendingMeasuredCandidatesValidAgainstDropsACandidateWhoseSourceCaptureWasDeleted() {
    let deletedCaptureId = UUID()
    let measured = candidate(origin: .measured, status: .pending, sourceCaptureId: deletedCaptureId)
    let stillPresentCapture = capture(id: UUID())

    // The deleted capture is simply absent from the room's current capture list.
    let result = proposal(candidates: [measured]).pendingMeasuredCandidates(validAgainst: [stillPresentCapture])

    #expect(result.isEmpty)
}

@Test func pendingMeasuredCandidatesValidAgainstDropsACandidateWithNoSourceCaptureIdAtAll() {
    let measuredWithNoSource = candidate(origin: .measured, status: .pending, sourceCaptureId: nil)

    let result = proposal(candidates: [measuredWithNoSource]).pendingMeasuredCandidates(validAgainst: [capture(id: UUID())])

    #expect(result.isEmpty)
}

@Test func pendingMeasuredCandidatesValidAgainstStillExcludesNonPendingOrModelOriginCandidates() {
    let captureId = UUID()
    let confirmedMeasured = candidate(origin: .measured, status: .confirmed, sourceCaptureId: captureId)
    let pendingModel = candidate(origin: .model, status: .pending, sourceCaptureId: captureId)

    let result = proposal(candidates: [confirmedMeasured, pendingModel]).pendingMeasuredCandidates(validAgainst: [capture(id: captureId)])

    #expect(result.isEmpty)
}
