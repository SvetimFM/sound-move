import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private let deviceId = UUID()
private let fixedHLC = HLC(millis: 1_790_000_000_000, counter: 0)

private func context(commandId: UUID = UUID()) -> CommandContext {
    CommandContext(commandId: commandId, deviceId: deviceId, hlc: fixedHLC)
}

private let springfield = Address(
    line1: "742 Evergreen Terrace", line2: nil, city: "Springfield", region: "OR",
    postalCode: "97403", country: "US", latitude: nil, longitude: nil,
)

// --- createHousehold ------------------------------------------------------------------------

@Test func createHouseholdProducesAWellFormedEnvelope() throws {
    let ctx = context()
    let envelopes = try Commands.createHousehold(context: ctx)
    #expect(envelopes.count == 1)
    let envelope = envelopes[0]

    #expect(envelope.streamType == .household)
    #expect(envelope.streamId == envelope.householdId)
    #expect(envelope.hlc == fixedHLC.stringValue)
    #expect(envelope.deviceId == deviceId)
    #expect(envelope.actor.kind == .user)
    #expect(envelope.provenance.first?.extractor.kind == .human)
    guard case .householdCreated(let payload) = envelope.event else {
        Issue.record("expected a householdCreated event")
        return
    }
    #expect(payload.name == nil)
    try envelope.validate()  // already validated by the command; re-checking is the test's job
}

@Test func createHouseholdIsIdempotentUnderTheSameCommandId() throws {
    // A retry reuses the same `commandId`, so it derives the same entity and event ids - the
    // dedup key `HouseholdStore.append` actually keys on. It is not expected to draw the same
    // `hlc`: that comes fresh from the generator every time, by design (Fix round 1 item 17), the
    // same as any other command invocation. `append()` dedups by id alone and never looks at a
    // second envelope's `hlc` once it already knows that id, so this is still a safe no-op retry.
    let commandId = UUID()
    let first = try Commands.createHousehold(context: context(commandId: commandId))
    let second = try Commands.createHousehold(context: context(commandId: commandId))
    #expect(first.map(\.id) == second.map(\.id))
    #expect(first.map(\.householdId) == second.map(\.householdId))
}

// --- addHome ---------------------------------------------------------------------------------

@Test func addHomeProducesTheGivenAddressAndKind() throws {
    let householdId = UUID()
    let envelopes = try Commands.addHome(
        householdId: householdId, address: springfield, kind: .house, context: context(),
    )
    #expect(envelopes.count == 1)
    let envelope = envelopes[0]
    #expect(envelope.streamType == .household)
    #expect(envelope.streamId == householdId)
    #expect(envelope.householdId == householdId)
    guard case .homeAdded(let payload) = envelope.event else {
        Issue.record("expected a homeAdded event")
        return
    }
    #expect(payload.address == springfield)
    #expect(payload.kind == .house)
}

// --- createMove --------------------------------------------------------------------------------

private let dateWindow = DateWindow(
    earliestOn: CalendarDate(year: 2026, month: 11, day: 1),
    latestOn: CalendarDate(year: 2026, month: 11, day: 15),
    flexibility: .flexible,
)

@Test func createMoveProducesTheGivenFields() throws {
    let householdId = UUID()
    let origin = UUID()
    let destination = UUID()
    let envelopes = try Commands.createMove(
        householdId: householdId, originHomeId: origin, destinationHomeId: destination,
        dateWindow: dateWindow, captureIntent: .scanHome, context: context(),
    )
    let envelope = envelopes[0]
    #expect(envelope.streamType == .move)
    guard case .moveCreated(let payload) = envelope.event else {
        Issue.record("expected a moveCreated event")
        return
    }
    #expect(payload.originHomeId == origin)
    #expect(payload.destinationHomeId == destination)
    #expect(payload.dateWindow == dateWindow)
    #expect(payload.captureIntent == .scanHome)
    #expect(envelope.streamId == payload.moveId)
}

@Test func createMoveRejectsTheSameOriginAndDestination() {
    let homeId = UUID()
    #expect(throws: CommandError.originEqualsDestination(homeId: homeId)) {
        try Commands.createMove(
            householdId: UUID(), originHomeId: homeId, destinationHomeId: homeId,
            dateWindow: nil, captureIntent: nil, context: context(),
        )
    }
}

@Test func createMoveRejectsAnInvertedDateWindow() {
    let inverted = DateWindow(
        earliestOn: CalendarDate(year: 2026, month: 11, day: 15),
        latestOn: CalendarDate(year: 2026, month: 11, day: 1),
        flexibility: .flexible,
    )
    #expect(throws: CommandError.dateWindowInverted(earliestOn: inverted.earliestOn, latestOn: inverted.latestOn)) {
        try Commands.createMove(
            householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
            dateWindow: inverted, captureIntent: nil, context: context(),
        )
    }
}

@Test func createMoveAcceptsAOneDayWindowWhereEarliestEqualsLatest() throws {
    let exact = DateWindow(
        earliestOn: CalendarDate(year: 2026, month: 11, day: 10),
        latestOn: CalendarDate(year: 2026, month: 11, day: 10),
        flexibility: .exact,
    )
    _ = try Commands.createMove(
        householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
        dateWindow: exact, captureIntent: .quickEstimate, context: context(),
    )
}

@Test func createMoveAllowsNoDateWindowOrCaptureIntentYet() throws {
    let envelopes = try Commands.createMove(
        householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
        dateWindow: nil, captureIntent: nil, context: context(),
    )
    guard case .moveCreated(let payload) = envelopes[0].event else {
        Issue.record("expected a moveCreated event")
        return
    }
    #expect(payload.dateWindow == nil)
    #expect(payload.captureIntent == nil)
}

// --- addRoom -----------------------------------------------------------------------------------

@Test func addRoomProducesTheGivenNameAndKind() throws {
    let householdId = UUID()
    let homeId = UUID()
    let envelopes = try Commands.addRoom(
        householdId: householdId, homeId: homeId, name: "Primary bedroom", kind: .bedroom, context: context(),
    )
    #expect(envelopes.count == 1)
    let envelope = envelopes[0]
    #expect(envelope.streamType == .household)
    #expect(envelope.streamId == householdId)
    guard case .roomAdded(let payload) = envelope.event else {
        Issue.record("expected a roomAdded event")
        return
    }
    #expect(payload.homeId == homeId)
    #expect(payload.name == "Primary bedroom")
    #expect(payload.kind == .bedroom)
    #expect(envelope.streamId != payload.roomId)  // the room belongs to the household stream, not its own
}

// --- addCapture ----------------------------------------------------------------------------------

private let validSHA256 = String(repeating: "ab", count: 32)

@Test func addCaptureProducesTheGivenMetadataOnItsOwnStream() throws {
    let householdId = UUID()
    let homeId = UUID()
    let roomId = UUID()
    let moveId = UUID()
    let takenAt = Date(timeIntervalSince1970: 1_790_000_000)
    let envelopes = try Commands.addCapture(
        householdId: householdId, homeId: homeId, roomId: roomId, moveId: moveId,
        mediaType: .heic, widthPx: 2048, heightPx: 1536, byteCount: 482_913, sha256: validSHA256,
        takenAt: takenAt, custodyPoint: .survey, source: .camera, context: context(),
    )
    #expect(envelopes.count == 1)
    let envelope = envelopes[0]
    #expect(envelope.streamType == .capture)
    guard case .captureAdded(let payload) = envelope.event else {
        Issue.record("expected a captureAdded event")
        return
    }
    #expect(envelope.streamId == payload.captureId)
    #expect(payload.homeId == homeId)
    #expect(payload.roomId == roomId)
    #expect(payload.moveId == moveId)
    #expect(payload.mediaType == .heic)
    #expect(payload.widthPx == 2048)
    #expect(payload.heightPx == 1536)
    #expect(payload.byteCount == 482_913)
    #expect(payload.sha256 == validSHA256)
    #expect(payload.custodyPoint == .survey)
    #expect(payload.source == .camera)
    try envelope.validate()
}

@Test func addCaptureAllowsANilMoveId() throws {
    let envelopes = try Commands.addCapture(
        householdId: UUID(), homeId: UUID(), roomId: UUID(), moveId: nil,
        mediaType: .jpeg, widthPx: 1024, heightPx: 1024, byteCount: 1000, sha256: validSHA256,
        takenAt: Date(), custodyPoint: .other, source: .photoLibrary, context: context(),
    )
    guard case .captureAdded(let payload) = envelopes[0].event else {
        Issue.record("expected a captureAdded event")
        return
    }
    #expect(payload.moveId == nil)
}

// --- deleteCapture -------------------------------------------------------------------------------

@Test func deleteCaptureProducesCaptureDeletedThenSubjectDeletedOnTheCapturesStream() throws {
    let householdId = UUID()
    let captureId = UUID()
    let envelopes = try Commands.deleteCapture(householdId: householdId, captureId: captureId, context: context())
    #expect(envelopes.count == 2)

    let deleted = envelopes[0]
    #expect(deleted.streamType == .capture)
    #expect(deleted.streamId == captureId)
    guard case .captureDeleted(let deletedPayload) = deleted.event else {
        Issue.record("expected a captureDeleted event")
        return
    }
    #expect(deletedPayload.captureId == captureId)

    let tombstone = envelopes[1]
    #expect(tombstone.streamType == .capture)
    #expect(tombstone.streamId == captureId)
    guard case .subjectDeleted(let tombstonePayload) = tombstone.event else {
        Issue.record("expected a subjectDeleted event")
        return
    }
    #expect(tombstonePayload.subjectType == .capture)
    #expect(tombstonePayload.subjectId == captureId)
}

/// Both events come from one command, and so would share the exact same `hlc` without the
/// tombstone's counter being advanced by one - leaving their relative order under `EventOrder`
/// to an effectively-random tiebreak between the two events' ids (true for roughly half of all
/// `commandId`s, which is exactly what made this flaky before it was fixed). Run with several
/// distinct device/command ids so a regression has many independent chances to show up, not
/// just the one id this happened to be written with.
@Test func deleteCaptureOrdersDeterministicallyRegardlessOfCommandId() throws {
    for _ in 0..<25 {
        let envelopes = try Commands.deleteCapture(
            householdId: UUID(), captureId: UUID(), context: context(commandId: UUID()),
        )
        let sorted = EventOrder.sorted(envelopes)
        guard case .captureDeleted = sorted[0].event else {
            Issue.record("expected captureDeleted to sort first, got \(sorted[0].event)")
            continue
        }
        guard case .subjectDeleted = sorted[1].event else {
            Issue.record("expected subjectDeleted to sort second, got \(sorted[1].event)")
            continue
        }
    }
}

/// Fix round 1 item 17: `deleteCapture`'s two events must each draw a fresh timestamp from the
/// context's own `HLCGenerator`, not a hand-rolled `counter + 1` off a value captured once - so a
/// *real* generator (not the fixed-value test convenience) is exercised here directly, and the
/// generator's own state must have advanced by two calls once this returns, proving both events
/// really did draw from it rather than one being synthesized independently.
@Test func deleteCaptureDrawsBothEventsHLCsFromTheSharedGenerator() throws {
    let generator = HLCGenerator(clock: HLCPhysicalClock { 1_800_000_000_000 })
    let ctx = CommandContext(deviceId: deviceId, hlcGenerator: generator)

    let envelopes = try Commands.deleteCapture(householdId: UUID(), captureId: UUID(), context: ctx)
    #expect(envelopes[0].hlc < envelopes[1].hlc)  // strictly increasing, straight from the generator

    // The generator itself has now issued exactly two timestamps; a third call must sort after
    // both of this command's events - proving the command advanced the real shared generator
    // rather than operating on a frozen or private copy of it.
    let next = generator.now().stringValue
    #expect(envelopes[1].hlc < next)
}

// --- changeDateWindow --------------------------------------------------------------------------

@Test func changeDateWindowProducesTheGivenWindowAndReason() throws {
    let moveId = UUID()
    let envelopes = try Commands.changeDateWindow(
        householdId: UUID(), moveId: moveId, dateWindow: dateWindow, reason: "vendor confirmed",
        context: context(),
    )
    let envelope = envelopes[0]
    #expect(envelope.streamType == .move)
    #expect(envelope.streamId == moveId)
    guard case .moveDateWindowChanged(let payload) = envelope.event else {
        Issue.record("expected a moveDateWindowChanged event")
        return
    }
    #expect(payload.dateWindow == dateWindow)
    #expect(payload.reason == "vendor confirmed")
}

@Test func changeDateWindowRejectsAnInvertedWindow() {
    let inverted = DateWindow(
        earliestOn: CalendarDate(year: 2026, month: 11, day: 15),
        latestOn: CalendarDate(year: 2026, month: 11, day: 1),
        flexibility: .exact,
    )
    #expect(throws: CommandError.dateWindowInverted(earliestOn: inverted.earliestOn, latestOn: inverted.latestOn)) {
        try Commands.changeDateWindow(
            householdId: UUID(), moveId: UUID(), dateWindow: inverted, reason: nil, context: context(),
        )
    }
}
