// GENERATED FILE - do not edit.
// Source: schemas/events/EventEnvelope.schema.json

import Foundation

/// The record every event is stored as in the ledger: identity, which stream and version it belongs to, its position, payload, provenance and timing. See docs/architecture/domain-model.md for the full field-by-field rationale.
public struct EventEnvelope: Codable, Hashable, Sendable {
    /// The event's id, derived deterministically from the causing command's id and this event's index within it, so retrying a command cannot double-append.
    public let id: UUID
    /// The household this event belongs to. The tenant boundary: every row-level security policy keys on it.
    public let householdId: UUID
    /// Which kind of aggregate this event's stream is.
    public let streamType: StreamType
    /// The id of the specific stream instance (for example a moveId when `streamType` is "move").
    public let streamId: UUID
    /// Hybrid logical clock timestamp from the writing device: milliseconds since epoch (zero-padded to 15 digits), a colon, then a zero-padded 5-digit logical counter, so plain string comparison sorts the same as (time, counter). Events are ordered by (hlc, deviceId, id); see docs/architecture/domain-model.md.
    public let hlc: String
    /// The device that wrote this event.
    public let deviceId: UUID
    /// The event payload.
    public let event: HomerEvent
    /// The version of the payload schema `event` was written against. Older versions are upcast on read; see docs/architecture/domain-model.md Versioning.
    public let schemaVersion: Int
    /// Who or what caused this event.
    public let actor: Actor
    /// The audit trail for this event's facts. Never empty: every committed fact traces back to at least one source and extractor.
    public let provenance: [Provenance]
    /// The id of the Proposal this event was committed from, when it was AI-sourced. Null when the event was committed directly (for example a user action or a system job) rather than through the proposal/commit-policy path.
    public let proposalId: UUID?
    /// The id of the command or event that directly caused this one, for tracing a chronology back one step at a time.
    public let causationId: UUID
    /// The id of the user flow or job this event belongs to, shared by every event that resulted from the same originating action.
    public let correlationId: UUID
    /// When this event happened in the world. For offline move-day captures this is device time, which can be earlier than `recordedAt`.
    public let occurredAt: Date
    /// When the server committed this event, using the server's own clock. Null before the event is committed.
    public let recordedAt: Date?
    /// Optional continuity check created only when a native custody record is first saved. Older and imported records can be unlinked.
    public let custodyLink: CustodyLink?

    public init(id: UUID, householdId: UUID, streamType: StreamType, streamId: UUID, hlc: String, deviceId: UUID, event: HomerEvent, schemaVersion: Int, actor: Actor, provenance: [Provenance], proposalId: UUID?, causationId: UUID, correlationId: UUID, occurredAt: Date, recordedAt: Date?, custodyLink: CustodyLink?) {
        self.id = id
        self.householdId = householdId
        self.streamType = streamType
        self.streamId = streamId
        self.hlc = hlc
        self.deviceId = deviceId
        self.event = event
        self.schemaVersion = schemaVersion
        self.actor = actor
        self.provenance = provenance
        self.proposalId = proposalId
        self.causationId = causationId
        self.correlationId = correlationId
        self.occurredAt = occurredAt
        self.recordedAt = recordedAt
        self.custodyLink = custodyLink
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case householdId
        case streamType
        case streamId
        case hlc
        case deviceId
        case event
        case schemaVersion
        case actor
        case provenance
        case proposalId
        case causationId
        case correlationId
        case occurredAt
        case recordedAt
        case custodyLink
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        let householdIdString = try container.decode(String.self, forKey: .householdId)
        guard let householdIdValue = UUID(uuidString: householdIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .householdId, in: container, debugDescription: "Invalid UUID string for householdId")
        }
        self.householdId = householdIdValue
        self.streamType = try container.decode(StreamType.self, forKey: .streamType)
        let streamIdString = try container.decode(String.self, forKey: .streamId)
        guard let streamIdValue = UUID(uuidString: streamIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .streamId, in: container, debugDescription: "Invalid UUID string for streamId")
        }
        self.streamId = streamIdValue
        self.hlc = try container.decode(String.self, forKey: .hlc)
        let deviceIdString = try container.decode(String.self, forKey: .deviceId)
        guard let deviceIdValue = UUID(uuidString: deviceIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .deviceId, in: container, debugDescription: "Invalid UUID string for deviceId")
        }
        self.deviceId = deviceIdValue
        self.event = try container.decode(HomerEvent.self, forKey: .event)
        self.schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        self.actor = try container.decode(Actor.self, forKey: .actor)
        self.provenance = try container.decode([Provenance].self, forKey: .provenance)
        if let proposalIdString = try container.decodeIfPresent(String.self, forKey: .proposalId) {
            guard let proposalIdValue = UUID(uuidString: proposalIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .proposalId, in: container, debugDescription: "Invalid UUID string for proposalId")
            }
            self.proposalId = proposalIdValue
        } else {
            self.proposalId = nil
        }
        let causationIdString = try container.decode(String.self, forKey: .causationId)
        guard let causationIdValue = UUID(uuidString: causationIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .causationId, in: container, debugDescription: "Invalid UUID string for causationId")
        }
        self.causationId = causationIdValue
        let correlationIdString = try container.decode(String.self, forKey: .correlationId)
        guard let correlationIdValue = UUID(uuidString: correlationIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .correlationId, in: container, debugDescription: "Invalid UUID string for correlationId")
        }
        self.correlationId = correlationIdValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.recordedAt = try container.decodeIfPresent(Date.self, forKey: .recordedAt)
        self.custodyLink = try container.decodeIfPresent(CustodyLink.self, forKey: .custodyLink)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(householdId.uuidString.lowercased(), forKey: .householdId)
        try container.encode(streamType, forKey: .streamType)
        try container.encode(streamId.uuidString.lowercased(), forKey: .streamId)
        try container.encode(hlc, forKey: .hlc)
        try container.encode(deviceId.uuidString.lowercased(), forKey: .deviceId)
        try container.encode(event, forKey: .event)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(actor, forKey: .actor)
        try container.encode(provenance, forKey: .provenance)
        try container.encode(proposalId?.uuidString.lowercased(), forKey: .proposalId)
        try container.encode(causationId.uuidString.lowercased(), forKey: .causationId)
        try container.encode(correlationId.uuidString.lowercased(), forKey: .correlationId)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(recordedAt, forKey: .recordedAt)
        try container.encode(custodyLink, forKey: .custodyLink)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.streamType
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/streamType")
            }
        }
        do {
            let v0 = self.hlc
            if v0.range(of: "^[0-9]{15}:[0-9]{5}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/hlc", keyword: "pattern", message: "does not match pattern " + "^[0-9]{15}:[0-9]{5}$")
            }
        }
        do {
            let v0 = self.event
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/event")
            }
        }
        do {
            let v0 = self.schemaVersion
            if v0 < 1 {
                throw ValidationError(pointer: "/schemaVersion", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.actor
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/actor")
            }
        }
        do {
            let v0 = self.provenance
            if v0.count < 1 {
                throw ValidationError(pointer: "/provenance", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/provenance" + "/\(i1)")
                    }
                }
            }
        }
        if let v0 = self.custodyLink {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/custodyLink")
            }
        }
    }
}
