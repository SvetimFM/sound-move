import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func candidate(status: InventoryProposal.CandidateStatus, origin: InventoryProposal.Candidate.Origin = .model) -> InventoryProposal.Candidate {
    InventoryProposal.Candidate(
        id: UUID(), label: "Sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
        volume: VolumeRange(lowCuFt: 1, highCuFt: 2, confidence: 0.5, method: "test"),
        weight: WeightRange(lowLb: 1, highLb: 2, confidence: 0.5, method: "test"), dimensionRange: nil,
        seenIn: [], fragile: false, disassemblyNotes: nil, confidence: 0.8, plausible: true,
        implausibilityReason: nil, duplicateOfCandidateIds: [], status: status, committedItemId: nil, origin: origin,
    )
}

private func proposal(candidates: [InventoryProposal.Candidate]) -> InventoryProposal {
    InventoryProposal(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), task: "inventory_from_capture",
        model: "test", runId: UUID(), roomNotes: nil, images: [], candidates: candidates, createdAt: Date(),
    )
}

@Test func nilProposalSeedsNothing() {
    #expect(WalkthroughKnownItemMapper.seededKnownItems(from: nil).isEmpty)
}

@Test func statusMapping() {
    #expect(WalkthroughKnownItemMapper.status(for: candidate(status: .confirmed)) == .confirmed)
    #expect(WalkthroughKnownItemMapper.status(for: candidate(status: .rejected)) == .rejected)
    #expect(WalkthroughKnownItemMapper.status(for: candidate(status: .pending, origin: .model)) == .proposed)
    #expect(WalkthroughKnownItemMapper.status(for: candidate(status: .pending, origin: .measured)) == .measured)
    #expect(WalkthroughKnownItemMapper.status(for: candidate(status: .mergedAway)) == nil)
}

@Test func mergedAwayCandidatesAreExcludedFromTheSeededList() {
    let confirmed = candidate(status: .confirmed)
    let mergedAway = candidate(status: .mergedAway)
    let seeded = WalkthroughKnownItemMapper.seededKnownItems(from: proposal(candidates: [confirmed, mergedAway]))

    #expect(seeded.count == 1)
    #expect(seeded[0].ref == WalkthroughKnownItemMapper.seedRef(for: confirmed))
    #expect(seeded[0].status == .confirmed)
}
