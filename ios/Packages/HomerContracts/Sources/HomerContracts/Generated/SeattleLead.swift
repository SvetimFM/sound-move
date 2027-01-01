// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleLead.schema.json

import Foundation

/// Business details only. This is a prospective provider and does not carry operating authority or identity verification.
public struct SeattleLead: Codable, Hashable, Sendable {
    /// Unique identity within this portable file.
    public let id: UUID
    /// Household-reported time to millisecond precision.
    public let occurredAt: Date
    /// Business profile as reported by the household.
    public let profile: MoverProfile
    /// Associated offers in this file.
    public let offerIds: [UUID]

    public init(id: UUID, occurredAt: Date, profile: MoverProfile, offerIds: [UUID]) {
        self.id = id
        self.occurredAt = occurredAt
        self.profile = profile
        self.offerIds = offerIds
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case profile
        case offerIds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.profile = try container.decode(MoverProfile.self, forKey: .profile)
        self.offerIds = try container.decode([UUID].self, forKey: .offerIds)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(profile, forKey: .profile)
        try container.encode(offerIds.map { value0 in value0.uuidString.lowercased() }, forKey: .offerIds)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.profile
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/profile")
            }
        }
        do {
            let v0 = self.offerIds
            if v0.count > 100 {
                throw ValidationError(pointer: "/offerIds", keyword: "maxItems", message: "expected at most 100 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/offerIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
    }
}
