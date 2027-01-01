// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadRecorded.schema.json

import Foundation

/// An initial shortlist entry or a reviewed update to the company's public information. No offer, verification or contact is implied.
public struct MoverLeadRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Null for a new prospect, otherwise the original lead's entry id.
    public let leadId: UUID?
    /// The current versions shown for this choice. Concurrent changes remain separate until reviewed together.
    public let previousIds: [UUID]
    /// Public details confirmed by the resident.
    public let profile: MoverProfile

    public init(type: String, moveId: UUID, leadId: UUID?, previousIds: [UUID], profile: MoverProfile) {
        self.type = type
        self.moveId = moveId
        self.leadId = leadId
        self.previousIds = previousIds
        self.profile = profile
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case leadId
        case previousIds
        case profile
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        if let leadIdString = try container.decodeIfPresent(String.self, forKey: .leadId) {
            guard let leadIdValue = UUID(uuidString: leadIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .leadId, in: container, debugDescription: "Invalid UUID string for leadId")
            }
            self.leadId = leadIdValue
        } else {
            self.leadId = nil
        }
        self.previousIds = try container.decode([UUID].self, forKey: .previousIds)
        self.profile = try container.decode(MoverProfile.self, forKey: .profile)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(leadId?.uuidString.lowercased(), forKey: .leadId)
        try container.encode(previousIds.map { value0 in value0.uuidString.lowercased() }, forKey: .previousIds)
        try container.encode(profile, forKey: .profile)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.previousIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/previousIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/previousIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
        do {
            let v0 = self.profile
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/profile")
            }
        }
    }
}
