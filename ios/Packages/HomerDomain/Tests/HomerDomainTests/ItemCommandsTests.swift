import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private let deviceId = UUID()
private let fixedHLC = HLC(millis: 1_790_000_000_000, counter: 0)

private func context(commandId: UUID = UUID()) -> CommandContext {
    CommandContext(commandId: commandId, deviceId: deviceId, hlc: fixedHLC)
}

private let sofaVolume = VolumeRange(lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "inventory_from_capture")
private let sofaWeight = WeightRange(lowLb: 100, highLb: 180, confidence: 0.6, method: "inventory_from_capture")

private func modelProvenance(captureId: UUID, runId: UUID = UUID()) -> [Provenance] {
    [
        Provenance(
            source: SourceRef(
                kind: .capture, id: captureId.uuidString,
                locator: SourceLocator(page: nil, section: nil, quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil),
            ),
            extractor: Extractor(kind: .model, task: "inventory_from_capture", taskVersion: "1", model: "claude-sonnet-5", promptVersion: nil, runId: runId),
            confidence: 0.85,
        )
    ]
}

// --- confirmItem -------------------------------------------------------------------------------

@Test func confirmItemProducesAWellFormedEnvelopeOnTheItemsOwnStream() throws {
    let householdId = UUID()
    let homeId = UUID()
    let roomId = UUID()
    let captureId = UUID()
    let proposalId = UUID()

    let (itemId, envelope) = try ItemCommands.confirmItem(
        householdId: householdId, homeId: homeId, roomId: roomId, label: "Blue sofa", category: .furniture,
        quantity: 1, quantityIsEstimate: false, volume: sofaVolume, weight: sofaWeight, dimensionRange: nil,
        fragile: false, disassemblyNotes: nil, modelProvenance: modelProvenance(captureId: captureId),
        proposalId: proposalId, context: context(),
    )

    #expect(envelope.streamType == .item)
    #expect(envelope.streamId == itemId)
    #expect(envelope.householdId == householdId)
    #expect(envelope.proposalId == proposalId)
    // Items proposed from captures are always reviewed (domain-model.md); there is no auto-commit
    // path, so actor is always `user`, never `ai`.
    #expect(envelope.actor.kind == .user)
    // Combined provenance: the model's original suggestion, plus the user's confirmation.
    #expect(envelope.provenance.count == 2)
    #expect(envelope.provenance[0].source.kind == .capture)
    #expect(envelope.provenance[0].extractor.kind == .model)
    #expect(envelope.provenance[1].source.kind == .userInput)
    #expect(envelope.provenance[1].extractor.kind == .human)

    guard case .itemAdded(let payload) = envelope.event else {
        Issue.record("expected an itemAdded event")
        return
    }
    #expect(payload.itemId == itemId)
    #expect(payload.label == "Blue sofa")
    #expect(payload.category == .furniture)
    #expect(payload.homeId == homeId)
    #expect(payload.roomId == roomId)
    #expect(payload.volume == sofaVolume)
    #expect(payload.weight == sofaWeight)
    try envelope.validate()  // already validated by the command; re-checking is the test's job
}

@Test func confirmItemIsIdempotentUnderTheSameCommandId() throws {
    let commandId = UUID()
    let captureId = UUID()
    func confirm() throws -> (itemId: UUID, envelope: EventEnvelope) {
        try ItemCommands.confirmItem(
            householdId: UUID(), homeId: UUID(), roomId: UUID(), label: "Blue sofa", category: .furniture,
            quantity: 1, quantityIsEstimate: false, volume: sofaVolume, weight: sofaWeight, dimensionRange: nil,
            fragile: false, disassemblyNotes: nil, modelProvenance: modelProvenance(captureId: captureId),
            proposalId: UUID(), context: context(commandId: commandId),
        )
    }
    let first = try confirm()
    let second = try confirm()
    #expect(first.itemId == second.itemId)
    #expect(first.envelope.id == second.envelope.id)
}

// --- correctItem ---------------------------------------------------------------------------------

@Test func correctItemProducesAFieldLevelEventOnTheSameItemStream() throws {
    let householdId = UUID()
    let itemId = UUID()
    let envelope = try ItemCommands.correctItem(
        householdId: householdId, itemId: itemId, field: .quantity, value: "2", previousValue: "1", context: context(),
    )
    #expect(envelope.streamType == .item)
    #expect(envelope.streamId == itemId)
    #expect(envelope.actor.kind == .user)
    #expect(envelope.provenance.count == 1)
    #expect(envelope.provenance[0].extractor.kind == .human)
    guard case .itemCorrected(let payload) = envelope.event else {
        Issue.record("expected an itemCorrected event")
        return
    }
    #expect(payload.itemId == itemId)
    #expect(payload.field == .quantity)
    #expect(payload.value == "2")
    #expect(payload.previousValue == "1")
    try envelope.validate()
}

/// Fix round 1 item 1: the edit sheet lets the user clear an already-confirmed item's
/// disassemblyNotes - an empty `value`, which `validate()` must accept only for this field
/// (schemas/events/ItemCorrected.schema.json: "Empty only for disassemblyNotes").
@Test func correctItemAcceptsAnEmptyValueToClearDisassemblyNotes() throws {
    let envelope = try ItemCommands.correctItem(
        householdId: UUID(), itemId: UUID(), field: .disassemblyNotes, value: "", previousValue: "Legs detach", context: context(),
    )
    guard case .itemCorrected(let payload) = envelope.event else {
        Issue.record("expected an itemCorrected event")
        return
    }
    #expect(payload.field == .disassemblyNotes)
    #expect(payload.value == "")
    try envelope.validate()
}

// --- recordObservation ---------------------------------------------------------------------------

@Test func recordObservationProducesAnEventOnTheCapturesOwnStream() throws {
    let householdId = UUID()
    let captureId = UUID()
    let itemIds = [UUID(), UUID()]
    let takenAt = Date()

    let envelope = try ItemCommands.recordObservation(
        householdId: householdId, captureId: captureId, itemIds: itemIds, custodyPoint: .survey, takenAt: takenAt, context: context(),
    )

    #expect(envelope.streamType == .capture)
    #expect(envelope.streamId == captureId)
    #expect(envelope.actor.kind == .system)
    #expect(envelope.provenance.count == 1)
    #expect(envelope.provenance[0].source.kind == .capture)
    #expect(envelope.provenance[0].source.id == captureId.uuidString)
    #expect(envelope.provenance[0].extractor.kind == .rule)
    guard case .observationRecorded(let payload) = envelope.event else {
        Issue.record("expected an observationRecorded event")
        return
    }
    #expect(payload.itemIds == itemIds)
    #expect(payload.captureId == captureId)
    #expect(payload.custodyPoint == .survey)
    try envelope.validate()
}
