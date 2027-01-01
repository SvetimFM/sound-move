import Foundation
import HomerContracts

/// The four commands this phase ships, each a pure function from (current input, a
/// `CommandContext`) to the envelope(s) it produces. None of these touch storage: they validate
/// their input, build events with provenance and a deterministic id, and return. The caller
/// (`HouseholdStore.append` in ios/Packages/HomerData) is the only thing that persists them.
///
/// Every command's envelope(s) have `actor = user` and `user_input` provenance (this phase has no
/// AI-sourced commands and no member accounts - ADR-0007 "No accounts" - so there is no richer
/// actor identity to attach yet), and every envelope passes `validate()` before being returned,
/// so a schema-level mistake here is a thrown `ValidationError`, not a silently-invalid event.
public enum Commands {
    /// Creates a new household. Called once, silently, on first launch (there is nothing for the
    /// user to get wrong here, so this never throws a `CommandError`).
    public static func createHousehold(context: CommandContext) throws -> [EventEnvelope] {
        let householdId = DeterministicID.derive(from: context.commandId, index: 0)
        let event = HouseholdCreated(type: "household.created", name: nil)
        let envelope = try makeEnvelope(
            index: 1,
            householdId: householdId,
            streamType: .household,
            streamId: householdId,
            event: .householdCreated(event),
            context: context,
        )
        return [envelope]
    }

    /// Adds a home to the household (an origin, a destination, or any other place it keeps
    /// track of). Homes belong to the `household` stream (docs/architecture/domain-model.md
    /// Streams), not a stream of their own.
    public static func addHome(
        householdId: UUID,
        address: Address,
        kind: HomeKind?,
        context: CommandContext,
    ) throws -> [EventEnvelope] {
        try MoveAddress.validate(address)
        let homeId = DeterministicID.derive(from: context.commandId, index: 0)
        let event = HomeAdded(type: "home.added", homeId: homeId, address: address, kind: kind)
        let envelope = try makeEnvelope(
            index: 1,
            householdId: householdId,
            streamType: .household,
            streamId: householdId,
            event: .homeAdded(event),
            context: context,
        )
        return [envelope]
    }

    /// Starts a new move. `originHomeId` and `destinationHomeId` must be different homes, and
    /// a given `dateWindow`'s `earliestOn` must not be after `latestOn`.
    public static func createMove(
        householdId: UUID,
        originHomeId: UUID,
        destinationHomeId: UUID,
        dateWindow: DateWindow?,
        captureIntent: CaptureIntent?,
        inventorySource: UUID? = nil,
        context: CommandContext,
    ) throws -> [EventEnvelope] {
        guard originHomeId != destinationHomeId else {
            throw CommandError.originEqualsDestination(homeId: originHomeId)
        }
        if let dateWindow { try validateOrdered(dateWindow) }

        let moveId = DeterministicID.derive(from: context.commandId, index: 0)
        let event = MoveCreated(
            type: "move.created",
            moveId: moveId,
            originHomeId: originHomeId,
            destinationHomeId: destinationHomeId,
            dateWindow: dateWindow,
            captureIntent: captureIntent,
        )
        let (actor, user) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let references = inventorySource.map { [NextMoveDraft.reference($0)] } ?? []
        let envelope = try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: householdId, streamType: .move, streamId: moveId,
            event: .moveCreated(event), actor: actor, provenance: user + references, proposalId: nil,
            context: context
        )
        return [envelope]
    }

    /// Adds a room to a home. Rooms belong to the household stream, like homes
    /// (docs/architecture/domain-model.md Streams).
    public static func addRoom(
        householdId: UUID,
        homeId: UUID,
        name: String,
        kind: RoomKind,
        context: CommandContext,
    ) throws -> [EventEnvelope] {
        let roomId = DeterministicID.derive(from: context.commandId, index: 0)
        let event = RoomAdded(type: "room.added", homeId: homeId, roomId: roomId, name: name, kind: kind)
        let envelope = try makeEnvelope(
            index: 1,
            householdId: householdId,
            streamType: .household,
            streamId: householdId,
            event: .roomAdded(event),
            context: context,
        )
        return [envelope]
    }

    /// Adds a capture to a room. Unlike the other commands here, the caller (HomerData's
    /// `CaptureBlobStore`) has already done everything that isn't pure - downsampling the image,
    /// hashing the stored plaintext and encrypting it - before calling this with just the
    /// resulting metadata; this command's only job is to build the `capture.added` event.
    /// Captures get their own stream (`streamType: .capture`, keyed by captureId), so deleting
    /// one later never has to touch any other event
    /// (docs/briefs/phase-1c-capture-and-encrypted-blobs.md).
    ///
    /// - Parameter sha256: 64 lowercase hex characters, the hash of the *stored plaintext* image
    ///   bytes (before encryption) - computed by the caller, not here, since this command never
    ///   sees the image itself.
    /// - Parameters widthPx, heightPx: `nil` for a `roomplan_summary` capture, which has no
    ///   pixels (RoomPlan 1, docs/briefs/roomplan-1-capture-per-room.md).
    public static func addCapture(
        householdId: UUID,
        homeId: UUID,
        roomId: UUID,
        moveId: UUID?,
        mediaType: CaptureAddedMediaType,
        widthPx: Int?,
        heightPx: Int?,
        byteCount: Int,
        sha256: String,
        takenAt: Date,
        custodyPoint: CustodyPoint,
        source: CaptureAddedSource,
        context: CommandContext,
    ) throws -> [EventEnvelope] {
        let captureId = DeterministicID.derive(from: context.commandId, index: 0)
        let event = CaptureAdded(
            type: "capture.added",
            captureId: captureId,
            homeId: homeId,
            roomId: roomId,
            moveId: moveId,
            mediaType: mediaType,
            widthPx: widthPx,
            heightPx: heightPx,
            byteCount: byteCount,
            sha256: sha256,
            takenAt: takenAt,
            custodyPoint: custodyPoint,
            source: source,
        )
        let envelope = try makeEnvelope(
            index: 1,
            householdId: householdId,
            streamType: .capture,
            streamId: captureId,
            event: .captureAdded(event),
            context: context,
        )
        return [envelope]
    }

    /// Deletes a capture: physical deletion (ADR-0007). This only builds the two events that
    /// *announce* the deletion, on the capture's own stream - `capture.deleted` (so every device,
    /// including this one, knows to physically remove the capture's prior content) followed by
    /// `subject.deleted` (the generic, content-free tombstone every deletable subject type
    /// shares). The caller (HomerData's `HouseholdSyncer`) is responsible for actually removing
    /// the capture's `capture.added` event, its projection row and its blob - locally right away,
    /// and remotely once synced - on whichever device processes either tombstone event, whether
    /// that device deleted it or just learned about it.
    ///
    /// The tombstone must sort strictly after `capture.deleted` within this stream (`EventOrder`)
    /// - sharing the exact same `hlc` would leave their relative order to an effectively-random
    /// tiebreak between the two events' ids. `makeEnvelope` draws each event's `hlc` from
    /// `context`'s own generator (Fix round 1 item 17), so the second call here always yields a
    /// strictly greater value than the first, the same way two genuinely separate events from
    /// this device would differ - no hand-rolled counter arithmetic needed.
    public static func deleteCapture(
        householdId: UUID,
        captureId: UUID,
        context: CommandContext,
    ) throws -> [EventEnvelope] {
        let deletedEvent = CaptureDeleted(type: "capture.deleted", captureId: captureId)
        let deletedEnvelope = try makeEnvelope(
            index: 0,
            householdId: householdId,
            streamType: .capture,
            streamId: captureId,
            event: .captureDeleted(deletedEvent),
            context: context,
        )

        let tombstoneEvent = SubjectDeleted(type: "subject.deleted", subjectType: .capture, subjectId: captureId)
        let tombstoneEnvelope = try makeEnvelope(
            index: 1,
            householdId: householdId,
            streamType: .capture,
            streamId: captureId,
            event: .subjectDeleted(tombstoneEvent),
            context: context,
        )
        return [deletedEnvelope, tombstoneEnvelope]
    }

    /// Changes an existing move's date window (for example once a vendor confirms firm dates).
    /// `dateWindow.earliestOn` must not be after `latestOn`. Per docs/architecture/domain-model.md
    /// "Ordering and concurrent edits", when two devices change the same move's window while
    /// offline, the one that sorts later under (hlc, deviceId, id) wins; this command doesn't
    /// decide that - `MoveProjector` does, deterministically, when the events are applied.
    public static func changeDateWindow(
        householdId: UUID,
        moveId: UUID,
        dateWindow: DateWindow,
        reason: String?,
        context: CommandContext,
    ) throws -> [EventEnvelope] {
        try validateOrdered(dateWindow)

        let event = MoveDateWindowChanged(
            type: "move.date_window_changed",
            moveId: moveId,
            dateWindow: dateWindow,
            reason: reason,
        )
        let envelope = try makeEnvelope(
            index: 0,
            householdId: householdId,
            streamType: .move,
            streamId: moveId,
            event: .moveDateWindowChanged(event),
            context: context,
        )
        return [envelope]
    }

    /// Records a home's approximate size (docs/briefs/phase-2b-make-everything-fit.md "Home
    /// size"): bedrooms, floor area and storage notes, from the skippable "How big is...?" card.
    /// Applies to any home already added via `addHome` - homes belong to the household stream, so
    /// this is a follow-on event there, like `addRoom`, not a stream of its own. Calling this
    /// again for the same home (the user revisits the card) is a correction, not an error: the
    /// later event's values win, the same "later wins" rule every household-stream fact follows
    /// (docs/architecture/domain-model.md "Ordering and concurrent edits").
    public static func setHomeSize(
        householdId: UUID,
        homeId: UUID,
        bedrooms: Int,
        floorArea: AreaRange,
        hasGarage: Bool,
        hasBasement: Bool,
        hasStorageUnit: Bool,
        context: CommandContext,
    ) throws -> [EventEnvelope] {
        let event = HomeSizeSet(
            type: "home.size_set", homeId: homeId, bedrooms: bedrooms, floorArea: floorArea,
            hasGarage: hasGarage, hasBasement: hasBasement, hasStorageUnit: hasStorageUnit,
        )
        let envelope = try makeEnvelope(
            index: 0,
            householdId: householdId,
            streamType: .household,
            streamId: householdId,
            event: .homeSizeSet(event),
            context: context,
        )
        return [envelope]
    }

    // --- shared plumbing ---------------------------------------------------------------------

    private static func validateOrdered(_ window: DateWindow) throws {
        let earliest = (window.earliestOn.year, window.earliestOn.month, window.earliestOn.day)
        let latest = (window.latestOn.year, window.latestOn.month, window.latestOn.day)
        guard earliest <= latest else {
            throw CommandError.dateWindowInverted(earliestOn: window.earliestOn, latestOn: window.latestOn)
        }
    }

    private static func makeEnvelope(
        index: Int,
        householdId: UUID,
        streamType: StreamType,
        streamId: UUID,
        event: HomerEvent,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: index,
            householdId: householdId,
            streamType: streamType,
            streamId: streamId,
            event: event,
            actor: actor,
            provenance: provenance,
            proposalId: nil,
            context: context,
        )
    }
}
