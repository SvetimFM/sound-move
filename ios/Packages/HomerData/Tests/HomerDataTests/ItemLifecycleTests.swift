import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private let sofaVolume = VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "inventory_from_capture")
private let sofaWeight = WeightRange(lowLb: 100, highLb: 180, confidence: 0.6, method: "inventory_from_capture")

private func modelProvenance(captureId: UUID) -> [Provenance] {
    [
        Provenance(
            source: SourceRef(kind: .capture, id: captureId.uuidString, locator: nil),
            extractor: Extractor(kind: .model, task: "inventory_from_capture", taskVersion: "1", model: "claude-sonnet-5", promptVersion: nil, runId: UUID()),
            confidence: 0.85,
        )
    ]
}

// --- append and project items -------------------------------------------------------------------

@Test func appendAndProjectAConfirmedItem() throws {
    let store = try HouseholdStore()
    let homeId = UUID()
    let roomId = UUID()
    let captureId = UUID()

    let (itemId, envelope) = try ItemCommands.confirmItem(
        householdId: UUID(), homeId: homeId, roomId: roomId, label: "Blue sofa", category: .furniture,
        quantity: 1, quantityIsEstimate: false, volume: sofaVolume, weight: sofaWeight, dimensionRange: nil,
        fragile: false, disassemblyNotes: nil, modelProvenance: modelProvenance(captureId: captureId),
        proposalId: UUID(), context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append([envelope])

    let items = try store.items(roomId: roomId)
    #expect(items.count == 1)
    #expect(items[0].id == itemId)
    #expect(items[0].label == "Blue sofa")
    #expect(try store.items(homeId: homeId).count == 1)
    #expect(try store.item(id: itemId)?.quantity == 1)
}

@Test func itemCorrectionUpdatesTheProjectedRowInPlace() throws {
    let store = try HouseholdStore()
    let roomId = UUID()
    let homeId = UUID()
    let hlcGen = HLCGenerator()
    let deviceId = UUID()
    func ctx() -> CommandContext { CommandContext(deviceId: deviceId, hlc: hlcGen.now()) }

    let (itemId, added) = try ItemCommands.confirmItem(
        householdId: UUID(), homeId: homeId, roomId: roomId, label: "Blue sofa", category: .furniture,
        quantity: 1, quantityIsEstimate: false, volume: sofaVolume, weight: sofaWeight, dimensionRange: nil,
        fragile: false, disassemblyNotes: nil, modelProvenance: modelProvenance(captureId: UUID()),
        proposalId: UUID(), context: ctx(),
    )
    try store.append([added])

    let correction = try ItemCommands.correctItem(
        householdId: added.householdId, itemId: itemId, field: .quantity, value: "2", previousValue: "1", context: ctx(),
    )
    try store.append([correction])

    let item = try store.item(id: itemId)
    #expect(item?.quantity == 2)
    // Only one room still has only this one item - the correction didn't duplicate the row.
    #expect(try store.items(roomId: roomId).count == 1)
}

// --- inventory proposals: local, latest-wins (mirrors Proposal's own tiebreak) ------------------

private func makeCandidate(label: String = "Blue sofa", confidence: Double = 0.85) -> InventoryProposal.Candidate {
    InventoryProposal.Candidate(
        id: UUID(), label: label, category: .furniture, quantity: 1, quantityIsEstimate: false,
        volume: sofaVolume, weight: sofaWeight, dimensionRange: nil,
        seenIn: [.init(imageIndex: 0, boundingBox: BoundingBox(x: 0.1, y: 0.2, width: 0.3, height: 0.4))],
        fragile: false, disassemblyNotes: nil, confidence: confidence, plausible: true, implausibilityReason: nil,
        duplicateOfCandidateIds: [], status: .pending, committedItemId: nil,
    )
}

private func makeProposal(roomId: UUID, householdId: UUID = UUID(), createdAt: Date, candidates: [InventoryProposal.Candidate]) -> InventoryProposal {
    InventoryProposal(
        id: UUID(), householdId: householdId, homeId: UUID(), roomId: roomId, task: "inventory_from_capture",
        model: "claude-sonnet-5", runId: UUID(), roomNotes: nil, images: [], candidates: candidates, createdAt: createdAt,
    )
}

@Test func savedInventoryProposalRoundTripsEveryCandidateField() throws {
    let store = try HouseholdStore()
    let roomId = UUID()
    let candidate = makeCandidate()
    let proposal = makeProposal(roomId: roomId, createdAt: Date(), candidates: [candidate])

    try store.saveInventoryProposal(proposal)
    let loaded = try store.inventoryProposal(roomId: roomId)

    #expect(loaded?.id == proposal.id)
    #expect(loaded?.candidates.count == 1)
    #expect(loaded?.candidates[0].label == "Blue sofa")
    #expect(loaded?.candidates[0].seenIn.first?.boundingBox == candidate.seenIn.first?.boundingBox)
}

@Test func inventoryProposalResolvesToTheNewestForARoomScannedTwice() throws {
    let store = try HouseholdStore()
    let roomId = UUID()
    let older = makeProposal(roomId: roomId, createdAt: Date(timeIntervalSince1970: 1000), candidates: [makeCandidate(label: "First scan")])
    let newer = makeProposal(roomId: roomId, createdAt: Date(timeIntervalSince1970: 2000), candidates: [makeCandidate(label: "Second scan")])

    try store.saveInventoryProposal(older)
    try store.saveInventoryProposal(newer)

    let loaded = try store.inventoryProposal(roomId: roomId)
    #expect(loaded?.id == newer.id)
    #expect(loaded?.candidates.first?.label == "Second scan")
}

// Fix round 1 item 7: "Already in your inventory" cross-checks a fresh batch against every past
// run's confirmed candidates, which means every past proposal must still be readable, not just
// the newest one `inventoryProposal(roomId:)` resolves to.
@Test func allInventoryProposalsReturnsEveryProposalEverSavedForARoom() throws {
    let store = try HouseholdStore()
    let roomId = UUID()
    let older = makeProposal(roomId: roomId, createdAt: Date(timeIntervalSince1970: 1000), candidates: [makeCandidate(label: "First scan")])
    let newer = makeProposal(roomId: roomId, createdAt: Date(timeIntervalSince1970: 2000), candidates: [makeCandidate(label: "Second scan")])
    let otherRoom = makeProposal(roomId: UUID(), createdAt: Date(timeIntervalSince1970: 1500), candidates: [makeCandidate(label: "Different room")])

    try store.saveInventoryProposal(older)
    try store.saveInventoryProposal(newer)
    try store.saveInventoryProposal(otherRoom)

    let all = try store.allInventoryProposals(roomId: roomId)
    #expect(Set(all.map(\.id)) == Set([older.id, newer.id]))
    #expect(all.allSatisfy { $0.roomId == roomId })
}

@Test func savingAnUpdatedInventoryProposalPersistsCandidateStatusChanges() throws {
    let store = try HouseholdStore()
    let roomId = UUID()
    var proposal = makeProposal(roomId: roomId, createdAt: Date(), candidates: [makeCandidate()])
    try store.saveInventoryProposal(proposal)

    proposal.candidates[0].status = .confirmed
    proposal.candidates[0].committedItemId = UUID()
    try store.saveInventoryProposal(proposal)

    let loaded = try store.inventoryProposal(roomId: roomId)
    #expect(loaded?.candidates[0].status == .confirmed)
    #expect(loaded?.candidates[0].committedItemId == proposal.candidates[0].committedItemId)
}

// --- observations: derived on read from the event log --------------------------------------------

@Test func observationsRecordedDerivesFromTheEventLogByType() throws {
    let store = try HouseholdStore()
    let householdId = UUID()
    let captureId = UUID()
    let itemIds = [UUID(), UUID()]
    let takenAt = Date()

    let envelope = try ItemCommands.recordObservation(
        householdId: householdId, captureId: captureId, itemIds: itemIds, custodyPoint: .survey, takenAt: takenAt,
        context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 1, counter: 0)),
    )
    try store.append([envelope])

    // A capture.added event on an unrelated stream must never be picked up by the type filter.
    let unrelated = try Commands.addCapture(
        householdId: householdId, homeId: UUID(), roomId: UUID(), moveId: nil, mediaType: .jpeg, widthPx: 10,
        heightPx: 10, byteCount: 10, sha256: String(repeating: "ab", count: 32), takenAt: Date(), custodyPoint: .survey,
        source: .camera, context: CommandContext(deviceId: UUID(), hlc: HLC(millis: 2, counter: 0)),
    )
    try store.append(unrelated)

    let observations = try store.observationsRecorded(householdId: householdId)
    #expect(observations.count == 1)
    #expect(observations[0].captureId == captureId)
    #expect(observations[0].itemIds == itemIds)
    #expect(observations[0].custodyPoint == .survey)
}
