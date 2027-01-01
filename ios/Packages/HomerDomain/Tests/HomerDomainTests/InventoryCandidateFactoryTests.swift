import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(
    label: String = "Blue sofa", disassemblyNotes: String? = nil, seenInImageIndex: Int = 0,
    boundingBox: BoundingBox? = BoundingBox(x: 0.1, y: 0.2, width: 0.3, height: 0.4),
) -> InventoryCandidateItem {
    InventoryCandidateItem(
        label: label, category: .furniture, quantity: 1, quantityIsEstimate: false,
        volume: VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "category_prior"),
        weight: WeightRange(lowLb: 100, highLb: 180, confidence: 0.6, method: "category_prior"),
        dimensionRange: nil, seenInImageIndex: seenInImageIndex, boundingBox: boundingBox, fragile: false,
        disassemblyNotes: disassemblyNotes, confidence: 0.85,
    )
}

// --- fix round 1 item 2: on-device class E pass on response text -------------------------------

private struct RedactionCase: Decodable {
    let name: String
    let input: String
    let expected: String
}

private struct RedactionVectors: Decodable {
    let cases: [RedactionCase]
}

@Test func buildRedactsAnAccessCodeFromTheItemsLabel() {
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(label: "Blue sofa, gate code: 4521"), flags: .clean, duplicateOfCandidateIds: [],
        alreadyInInventory: false, preparedImageIndices: [0],
    )
    #expect(!candidate.label.contains("4521"))
    #expect(candidate.label.contains("[REDACTED]"))
}

@Test func buildRedactsAnAccessCodeFromDisassemblyNotes() {
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(disassemblyNotes: "Legs detach; garage code 4521 if you need the side door"),
        flags: .clean, duplicateOfCandidateIds: [], alreadyInInventory: false, preparedImageIndices: [0],
    )
    #expect(candidate.disassemblyNotes?.contains("4521") == false)
    #expect(candidate.disassemblyNotes?.contains("[REDACTED]") == true)
}

@Test func redactRoomNotesRedactsAnAccessCodeAndPassesThroughNil() {
    #expect(InventoryCandidateFactory.redactRoomNotes(nil) == nil)
    let redacted = InventoryCandidateFactory.redactRoomNotes("Alarm code: 4521 is on the fridge")
    #expect(redacted?.contains("4521") == false)
    #expect(redacted?.contains("[REDACTED]") == true)
}

/// Fix round 1 item 2: "use the shared vectors" - drives a real `schemas/vectors/
/// class-e-redaction.json` case through `InventoryCandidateFactory.build`'s label/disassemblyNotes
/// redaction, the same vectors `ClassERedactionTests` already proves `ClassERedaction.
/// redactClassE` itself satisfies in full; this proves the new call site actually invokes it,
/// rather than re-proving the algorithm.
@Test func buildAgreesWithASharedRedactionVectorOnBothLabelAndDisassemblyNotes() throws {
    let vectors = try VectorFixtures.decode(RedactionVectors.self, fromVector: "class-e-redaction.json")
    let changedCase = try #require(vectors.cases.first { $0.input != $0.expected }, "expected at least one vector that actually redacts something")

    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(label: changedCase.input, disassemblyNotes: changedCase.input), flags: .clean,
        duplicateOfCandidateIds: [], alreadyInInventory: false, preparedImageIndices: [0],
    )
    #expect(candidate.label == changedCase.expected)
    #expect(candidate.disassemblyNotes == changedCase.expected)
}

// --- fix round 1 item 3: structural validity -----------------------------------------------------

@Test func buildDropsASeenInEntryWhoseImageIndexIsNotInThePreparedSet() {
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(seenInImageIndex: 7), flags: .clean, duplicateOfCandidateIds: [],
        alreadyInInventory: false, preparedImageIndices: [0, 1],
    )
    #expect(candidate.seenIn.isEmpty)
    #expect(candidate.structurallyValid == false)
}

@Test func buildKeepsASeenInEntryWhoseImageIndexIsInThePreparedSet() {
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(seenInImageIndex: 1), flags: .clean, duplicateOfCandidateIds: [],
        alreadyInInventory: false, preparedImageIndices: [0, 1],
    )
    #expect(candidate.seenIn.map(\.imageIndex) == [1])
    #expect(candidate.structurallyValid == true)
}

@Test func buildCarriesThroughAFailedStructuralFlagEvenWithAValidSeenInEntry() {
    let flags = InventoryItemFlags(structurallyValid: false, plausible: true, implausibilityReason: nil, duplicateOfIndices: [])
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(), flags: flags, duplicateOfCandidateIds: [], alreadyInInventory: false, preparedImageIndices: [0],
    )
    #expect(candidate.structurallyValid == false)
}

@Test func buildClampsABoundingBoxThatOverhangsTheImageEdge() throws {
    let overhanging = BoundingBox(x: 0.6, y: 0.7, width: 0.6, height: 0.5)
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(boundingBox: overhanging), flags: .clean, duplicateOfCandidateIds: [],
        alreadyInInventory: false, preparedImageIndices: [0],
    )
    let box = try #require(candidate.seenIn.first?.boundingBox)
    #expect(box.x == 0.6)
    #expect(box.y == 0.7)
    #expect(box.x + box.width <= 1)
    #expect(box.y + box.height <= 1)
    // Clamped, not zeroed out - still a meaningful box, just trimmed to fit.
    #expect(box.width > 0)
    #expect(box.height > 0)
}

@Test func buildLeavesAnAlreadyValidBoundingBoxUnchanged() {
    let valid = BoundingBox(x: 0.1, y: 0.2, width: 0.3, height: 0.4)
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(boundingBox: valid), flags: .clean, duplicateOfCandidateIds: [],
        alreadyInInventory: false, preparedImageIndices: [0],
    )
    #expect(candidate.seenIn.first?.boundingBox == valid)
}

@Test func buildToleratesANilBoundingBox() {
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(boundingBox: nil), flags: .clean, duplicateOfCandidateIds: [],
        alreadyInInventory: false, preparedImageIndices: [0],
    )
    #expect(candidate.seenIn.first?.boundingBox == nil)
    #expect(candidate.structurallyValid == true)
}

// --- fix round 1 item 3: never use proposal.id as a capture source ------------------------------

@Test func modelProvenanceCitesTheResolvedCaptureIdNeverTheProposalId() throws {
    let captureId = UUID()
    let proposalId = UUID()
    let proposal = InventoryProposal(
        id: proposalId, householdId: UUID(), homeId: UUID(), roomId: UUID(), task: "inventory_from_capture",
        model: "claude-sonnet-5", runId: UUID(), roomNotes: nil,
        images: [InventoryProposal.SourceImage(index: 0, captureId: captureId, takenAt: Date())],
        candidates: [], createdAt: Date(),
    )
    let candidate = InventoryCandidateFactory.build(
        id: UUID(), item: item(seenInImageIndex: 0), flags: .clean, duplicateOfCandidateIds: [],
        alreadyInInventory: false, preparedImageIndices: [0],
    )

    let provenance = InventoryProvenanceBuilder.provenance(for: candidate, proposal: proposal)
    #expect(provenance.count == 1)
    #expect(provenance[0].source.id == captureId.uuidString)
    #expect(provenance[0].source.id != proposalId.uuidString)
}

/// This is the regression: before, a `seenIn` entry whose image index didn't resolve to a real
/// capture fell back to `proposal.id` - fabricating a `kind: .capture` citation for something
/// that was never a capture at all. Now it is skipped, so the candidate ends up with *fewer*
/// provenance entries than `seenIn`s rather than a false one.
@Test func modelProvenanceSkipsASeenInEntryThatDoesNotResolveToACaptureRatherThanFabricatingOne() throws {
    let proposalId = UUID()
    let proposal = InventoryProposal(
        id: proposalId, householdId: UUID(), homeId: UUID(), roomId: UUID(), task: "inventory_from_capture",
        model: "claude-sonnet-5", runId: UUID(), roomNotes: nil, images: [], candidates: [], createdAt: Date(),
    )
    // Built directly (bypassing `InventoryCandidateFactory.build`'s own drop-on-build
    // protection) to exercise `modelProvenance`'s own defense independently of it.
    let candidate = InventoryProposal.Candidate(
        id: UUID(), label: "Blue sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
        volume: VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "inventory_from_capture"),
        weight: WeightRange(lowLb: 100, highLb: 180, confidence: 0.6, method: "inventory_from_capture"),
        dimensionRange: nil, seenIn: [.init(imageIndex: 0, boundingBox: nil)], fragile: false, disassemblyNotes: nil,
        confidence: 0.85, plausible: true, implausibilityReason: nil, duplicateOfCandidateIds: [], status: .pending,
        committedItemId: nil,
    )

    let provenance = InventoryProvenanceBuilder.provenance(for: candidate, proposal: proposal)
    #expect(provenance.isEmpty)
    #expect(provenance.allSatisfy { $0.source.id != proposalId.uuidString })
}
