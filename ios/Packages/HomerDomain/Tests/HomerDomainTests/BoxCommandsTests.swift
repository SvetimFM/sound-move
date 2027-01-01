import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private let deviceId = UUID()
private let fixedHLC = HLC(millis: 1_790_000_000_000, counter: 0)

private func context(commandId: UUID = UUID()) -> CommandContext {
    CommandContext(commandId: commandId, deviceId: deviceId, hlc: fixedHLC)
}

// --- addBox ------------------------------------------------------------------------------------

@Test func addBoxProducesAWellFormedEnvelopeOnTheBoxsOwnStream() throws {
    let householdId = UUID()
    let homeId = UUID()
    let roomId = UUID()

    let (boxId, envelope) = try BoxCommands.addBox(
        householdId: householdId, homeId: homeId, roomId: roomId, number: 14,
        contentsSummary: "Books, picture frames", fragile: true, captureIds: [], itemIds: [], context: context(),
    )

    #expect(envelope.streamType == .box)
    #expect(envelope.streamId == boxId)
    #expect(envelope.householdId == householdId)
    #expect(envelope.actor.kind == .user)
    #expect(envelope.provenance.count == 1)
    #expect(envelope.provenance[0].extractor.kind == .human)

    guard case .boxAdded(let payload) = envelope.event else {
        Issue.record("expected a boxAdded event")
        return
    }
    #expect(payload.boxId == boxId)
    #expect(payload.number == 14)
    #expect(payload.homeId == homeId)
    #expect(payload.roomId == roomId)
    #expect(payload.contentsSummary == "Books, picture frames")
    #expect(payload.fragile == true)
    try envelope.validate()
}

@Test func addBoxIsIdempotentUnderTheSameCommandId() throws {
    let commandId = UUID()
    func add() throws -> (boxId: UUID, envelope: EventEnvelope) {
        try BoxCommands.addBox(
            householdId: UUID(), homeId: UUID(), roomId: UUID(), number: 1, contentsSummary: nil,
            fragile: false, captureIds: [], itemIds: [], context: context(commandId: commandId),
        )
    }
    let first = try add()
    let second = try add()
    #expect(first.boxId == second.boxId)
    #expect(first.envelope.id == second.envelope.id)
}

// --- correctBox ---------------------------------------------------------------------------------

@Test func correctBoxProducesAFieldLevelEventOnTheSameBoxStream() throws {
    let householdId = UUID()
    let boxId = UUID()
    let envelope = try BoxCommands.correctBox(
        householdId: householdId, boxId: boxId, field: .number, value: "15", previousValue: "14", context: context(),
    )
    #expect(envelope.streamType == .box)
    #expect(envelope.streamId == boxId)
    #expect(envelope.actor.kind == .user)
    guard case .boxCorrected(let payload) = envelope.event else {
        Issue.record("expected a boxCorrected event")
        return
    }
    #expect(payload.boxId == boxId)
    #expect(payload.field == .number)
    #expect(payload.value == "15")
    #expect(payload.previousValue == "14")
    try envelope.validate()
}

/// Mirrors `ItemCommandsTests.correctItemAcceptsAnEmptyValueToClearDisassemblyNotes`: clearing
/// contentsSummary to no summary is the one field allowed an empty `value`.
@Test func correctBoxAcceptsAnEmptyValueToClearContentsSummary() throws {
    let envelope = try BoxCommands.correctBox(
        householdId: UUID(), boxId: UUID(), field: .contentsSummary, value: "", previousValue: "Books", context: context(),
    )
    guard case .boxCorrected(let payload) = envelope.event else {
        Issue.record("expected a boxCorrected event")
        return
    }
    #expect(payload.value == "")
    try envelope.validate()
}

/// Fix round 1 finding 4: `field: .number`'s `value` has no schema-level bound of its own
/// (`BoxCorrected.value` is a free-text string shared by every correctable field) - this is the
/// one place `BoxAdded.schema.json`'s own 1...9999 bound is actually enforced for a correction.
@Test func correctBoxRejectsANumberOutsideBoxAddedsOwnBound() {
    for badValue in ["0", "10000", "-1", "not a number", ""] {
        #expect(throws: CommandError.boxNumberOutOfRange(value: badValue)) {
            _ = try BoxCommands.correctBox(
                householdId: UUID(), boxId: UUID(), field: .number, value: badValue, previousValue: "1", context: context(),
            )
        }
    }
}

@Test func correctBoxAcceptsANumberAtEitherEdgeOfTheBound() throws {
    for goodValue in ["1", "9999", "14"] {
        let envelope = try BoxCommands.correctBox(
            householdId: UUID(), boxId: UUID(), field: .number, value: goodValue, previousValue: "1", context: context(),
        )
        try envelope.validate()
    }
}

/// Fix round 1 finding 4: `field: .roomId`'s `value` must name a room this command's caller
/// actually knows about (`knownRoomIds`, gathered from storage by `HouseholdStore.correctBox`) -
/// neither a malformed id nor a well-formed id for an unknown room passes.
@Test func correctBoxRejectsARoomIdNotAmongKnownRoomIds() {
    let knownRoomId = UUID()
    for badValue in ["not-a-uuid", UUID().uuidString] {
        #expect(throws: CommandError.boxRoomNotFound(value: badValue)) {
            _ = try BoxCommands.correctBox(
                householdId: UUID(), boxId: UUID(), field: .roomId, value: badValue, previousValue: nil,
                knownRoomIds: [knownRoomId], context: context(),
            )
        }
    }
}

/// Omitting `knownRoomIds` (its default is empty) rejects every `.roomId` correction, rather than
/// silently accepting one with no real room context to check against.
@Test func correctBoxRejectsEveryRoomIdWhenKnownRoomIdsIsOmitted() {
    let roomId = UUID()
    #expect(throws: CommandError.boxRoomNotFound(value: roomId.uuidString)) {
        _ = try BoxCommands.correctBox(
            householdId: UUID(), boxId: UUID(), field: .roomId, value: roomId.uuidString, previousValue: nil, context: context(),
        )
    }
}

@Test func correctBoxAcceptsARoomIdAmongKnownRoomIds() throws {
    let knownRoomId = UUID()
    let envelope = try BoxCommands.correctBox(
        householdId: UUID(), boxId: UUID(), field: .roomId, value: knownRoomId.uuidString, previousValue: nil,
        knownRoomIds: [knownRoomId], context: context(),
    )
    guard case .boxCorrected(let payload) = envelope.event else {
        Issue.record("expected a boxCorrected event")
        return
    }
    #expect(payload.value == knownRoomId.uuidString)
    try envelope.validate()
}

// --- recordBoxCustody ----------------------------------------------------------------------------

@Test func recordBoxCustodyProducesAnEventOnTheBoxsOwnStream() throws {
    let householdId = UUID()
    let boxId = UUID()
    let occurredAt = Date()

    let envelope = try BoxCommands.recordBoxCustody(
        householdId: householdId, boxId: boxId, custodyPoint: .loaded, who: .crew, occurredAt: occurredAt, context: context(),
    )

    #expect(envelope.streamType == .box)
    #expect(envelope.streamId == boxId)
    #expect(envelope.actor.kind == .user)
    guard case .boxCustodyRecorded(let payload) = envelope.event else {
        Issue.record("expected a boxCustodyRecorded event")
        return
    }
    #expect(payload.boxId == boxId)
    #expect(payload.custodyPoint == .loaded)
    #expect(payload.who == .crew)
    try envelope.validate()
}

// --- deleteBox -----------------------------------------------------------------------------------

@Test func deleteBoxProducesASingleSubjectDeletedTombstone() throws {
    let householdId = UUID()
    let boxId = UUID()
    let envelope = try BoxCommands.deleteBox(householdId: householdId, boxId: boxId, context: context())

    #expect(envelope.streamType == .box)
    #expect(envelope.streamId == boxId)
    guard case .subjectDeleted(let payload) = envelope.event else {
        Issue.record("expected a subjectDeleted event")
        return
    }
    #expect(payload.subjectType == .box)
    #expect(payload.subjectId == boxId)
    try envelope.validate()
}
