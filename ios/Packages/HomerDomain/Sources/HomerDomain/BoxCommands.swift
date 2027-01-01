import Foundation
import HomerContracts

/// Direct actions such as adding a carton, editing a label and recording
/// a handoff use human provenance. When someone confirms a suggestion,
/// BoxPackingSession.confirm also preserves the supporting sources.
/// Each carton has its own stream (docs/architecture/domain-model.md).
public enum BoxCommands {
    static func checkSummary(_ value: String?) throws {
        guard let value else { return }
        guard value.unicodeScalars.count <= 500 else { throw BoxReviewError.summary }
        let normalized = value.precomposedStringWithCompatibilityMapping
        guard ClassERedaction.redactClassE(normalized) == normalized else { throw MoveInputError.access }
    }

    /// Creates a new labeled box. `number` is the short human number printed on its label
    /// ("Box 14") - the caller picks it (`AppEnvironment` hands out the next unused number for
    /// the move), since this command has no view of any other box to derive one from.
    /// Old records can predate the entry-code checks. Never duplicate
    /// a recognizable credential in a new correction's history field.
    public static func summaryForHistory(_ prior: String?) -> String? {
        guard let prior, prior.unicodeScalars.count <= 500,
              ClassERedaction.redactClassE(prior) == prior else { return nil }
        return prior
    }

    public static func addBox(
        householdId: UUID,
        homeId: UUID,
        roomId: UUID,
        number: Int,
        contentsSummary: String?,
        fragile: Bool,
        captureIds: [UUID],
        itemIds: [UUID],
        context: CommandContext,
    ) throws -> (boxId: UUID, envelope: EventEnvelope) {
        try checkSummary(contentsSummary)
        let boxId = DeterministicID.derive(from: context.commandId, index: 0)
        let event = BoxAdded(
            type: "box.added", boxId: boxId, number: number, homeId: homeId, roomId: roomId,
            contentsSummary: contentsSummary, fragile: fragile, captureIds: captureIds, itemIds: itemIds,
        )
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let envelope = try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: householdId, streamType: .box, streamId: boxId,
            event: .boxAdded(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
        return (boxId, envelope)
    }

    /// The user edited one field of a box already committed by `addBox` - the number (re-labeled
    /// after a reprint), which room it's for, its contents summary, or whether it's fragile.
    ///
    /// Fix round 1 finding 4: `field: .number` must parse to an integer in `BoxAdded.schema.
    /// json`'s own 1...9999 bound, and `field: .roomId` must name a room among `knownRoomIds` -
    /// the caller's (`HouseholdStore.correctBox`) own read of the box's home's current rooms,
    /// since this command touches no storage itself. Both reject with `CommandError`, the same
    /// business-rule-no-schema-can-express path `createMove`/`changeDateWindow` already use.
    /// `knownRoomIds` defaults to empty, which only ever matters for a `.roomId` correction - any
    /// caller that doesn't supply the real set simply gets every such correction rejected, never
    /// silently accepted.
    public static func correctBox(
        householdId: UUID,
        boxId: UUID,
        field: BoxCorrectedField,
        value: String,
        previousValue: String?,
        knownRoomIds: Set<UUID> = [],
        context: CommandContext,
    ) throws -> EventEnvelope {
        switch field {
        case .number:
            guard let number = Int(value), (1...9999).contains(number) else {
                throw CommandError.boxNumberOutOfRange(value: value)
            }
        case .roomId:
            guard let roomId = UUID(uuidString: value), knownRoomIds.contains(roomId) else {
                throw CommandError.boxRoomNotFound(value: value)
            }
        case .contentsSummary:
            try checkSummary(value)
            try checkSummary(previousValue)
        case .fragile, .unrecognized:
            break
        }
        let event = BoxCorrected(type: "box.corrected", boxId: boxId, field: field, value: value, previousValue: previousValue)
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .box, streamId: boxId,
            event: .boxCorrected(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Records that a box reached one point in its custody chain - scanned (one at a time, or as
    /// part of a batch scan that calls this once per box) or recorded by hand. Never takes a
    /// location: there is no parameter for one, so the device has nothing to leak here even by
    /// mistake (CLAUDE.md invariant 8, docs/architecture/privacy-and-security.md class E).
    public static func recordBoxCustody(
        householdId: UUID,
        boxId: UUID,
        custodyPoint: BoxCustodyPoint,
        who: BoxCustodyRecordedWho,
        occurredAt: Date,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let event = BoxCustodyRecorded(type: "box.custody_recorded", boxId: boxId, custodyPoint: custodyPoint, occurredAt: occurredAt, who: who)
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .box, streamId: boxId,
            event: .boxCustodyRecorded(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
    }

    /// Deletes a box: a single content-free `subject.deleted` tombstone on its own stream, exactly
    /// like `DocumentCommands.deleteDocument` - there is no paired `*.deleted` event first, because
    /// a box has no blob of its own to announce purging (any contents photo is a separate capture
    /// subject, deleted independently). `HouseholdStore.append`'s reaction to seeing this tombstone
    /// purges every other event already on the box's stream (`box.added`, any `box.corrected`/
    /// `box.custody_recorded`), the same full physical deletion every other subject gets
    /// (ADR-0007; docs/architecture/domain-model.md "Privacy deletion").
    public static func deleteBox(
        householdId: UUID,
        boxId: UUID,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let event = SubjectDeleted(type: "subject.deleted", subjectType: .box, subjectId: boxId)
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: householdId, streamType: .box, streamId: boxId,
            event: .subjectDeleted(event), actor: actor, provenance: provenance, proposalId: nil, context: context,
        )
    }
}
