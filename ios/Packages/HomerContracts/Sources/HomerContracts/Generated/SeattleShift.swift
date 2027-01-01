// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleShift.schema.json

import Foundation

/// Latest state of a single crew log in a portable move.
public struct SeattleShift: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Crew record and its own terms.
    public let shift: CrewShift

    public init(id: UUID, occurredAt: Date, shift: CrewShift) {
        self.id = id
        self.occurredAt = occurredAt
        self.shift = shift
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case shift
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.shift = try container.decode(CrewShift.self, forKey: .shift)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(shift, forKey: .shift)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.shift
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/shift")
            }
        }
    }
}
