import Foundation
import HomerContracts

extension EventEnvelope {
    /// Returns a copy with `recordedAt` set. A sync transport calls this both when it fetches
    /// another device's record (its `creationDate` becomes `recordedAt`) and when it confirms
    /// one of this device's own uploads was saved (the *saved* record's `creationDate` becomes
    /// `recordedAt` - docs/architecture/domain-model.md). `EventEnvelope` is a generated,
    /// all-`let` type, so "updating" one field means building a new value with the rest copied.
    public func withRecordedAt(_ recordedAt: Date?) -> EventEnvelope {
        replacingTiming(recordedAt, custodyLink: custodyLink)
    }

    /// A tombstone must never retain an unrelated continuity reference.
    public var withoutCustodyLink: EventEnvelope {
        replacingTiming(recordedAt, custodyLink: nil)
    }

    /// Used by the custody check at the local write boundary and when
    /// reproducing the bytes of an existing event. No content is changed.
    func replacingTiming(_ recordedAt: Date?, custodyLink: CustodyLink?) -> EventEnvelope {
        EventEnvelope(
            id: id,
            householdId: householdId,
            streamType: streamType,
            streamId: streamId,
            hlc: hlc,
            deviceId: deviceId,
            event: event,
            schemaVersion: schemaVersion,
            actor: actor,
            provenance: provenance,
            proposalId: proposalId,
            causationId: causationId,
            correlationId: correlationId,
            occurredAt: occurredAt,
            recordedAt: recordedAt,
            custodyLink: custodyLink,
        )
    }
}
