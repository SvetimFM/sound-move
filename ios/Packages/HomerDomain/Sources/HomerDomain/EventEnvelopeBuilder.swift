import Foundation
import HomerContracts

/// The envelope-building plumbing every command shares, extracted from `Commands.swift` so that
/// AI-sourced commands (`DocumentCommands.swift`) can build envelopes with a real `actor` and
/// `provenance` instead of the user/human pair every command used exclusively before Phase 1b-iOS.
/// `Commands.swift`'s own commands are unaffected: its private `makeEnvelope` now just forwards
/// here with the same user/human values it always used.
public enum EventEnvelopeBuilder {
    public static func makeEnvelope(
        index: Int,
        householdId: UUID,
        streamType: StreamType,
        streamId: UUID,
        event: HomerEvent,
        actor: Actor,
        provenance: [Provenance],
        proposalId: UUID?,
        context: CommandContext,
    ) throws -> EventEnvelope {
        let envelope = EventEnvelope(
            id: DeterministicID.derive(from: context.commandId, index: index),
            householdId: householdId,
            streamType: streamType,
            streamId: streamId,
            hlc: context.nextHLC().stringValue,
            deviceId: context.deviceId,
            event: event,
            schemaVersion: 1,
            actor: actor,
            provenance: provenance,
            proposalId: proposalId,
            causationId: context.commandId,
            correlationId: context.commandId,
            occurredAt: context.occurredAt,
            recordedAt: nil,
        )
        try envelope.validate()
        return envelope
    }

    /// The user/human pair every command used before Phase 1b-iOS - a direct user action, with
    /// nothing richer to attach yet (ADR-0007 "No accounts").
    public static func userActionProvenance(context: CommandContext) -> (Actor, [Provenance]) {
        (
            Actor(kind: .user, id: nil, displayName: nil),
            [
                Provenance(
                    source: SourceRef(kind: .userInput, id: context.commandId.uuidString, locator: nil),
                    extractor: Extractor(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                    confidence: nil,
                )
            ]
        )
    }
}
