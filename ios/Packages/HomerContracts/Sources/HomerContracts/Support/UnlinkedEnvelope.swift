import Foundation

extension EventEnvelope {
    /// Commands describe facts, before a local write can know its predecessor.
    /// Older callers and non-custody streams have no continuity link.
    public init(
        id: UUID, householdId: UUID, streamType: StreamType, streamId: UUID,
        hlc: String, deviceId: UUID, event: HomerEvent, schemaVersion: Int,
        actor: Actor, provenance: [Provenance], proposalId: UUID?, causationId: UUID,
        correlationId: UUID, occurredAt: Date, recordedAt: Date?
    ) {
        self.init(
            id: id, householdId: householdId, streamType: streamType, streamId: streamId,
            hlc: hlc, deviceId: deviceId, event: event, schemaVersion: schemaVersion, actor: actor,
            provenance: provenance, proposalId: proposalId, causationId: causationId, correlationId: correlationId,
            occurredAt: occurredAt, recordedAt: recordedAt, custodyLink: nil)
    }
}
