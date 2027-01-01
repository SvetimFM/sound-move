// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleRental.schema.json

import Foundation

/// An independent room inspection inside a portable file.
public struct SeattleRental: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// One reported rental room observation.
    public let walk: RentalWalk

    public init(id: UUID, occurredAt: Date, walk: RentalWalk) {
        self.id = id
        self.occurredAt = occurredAt
        self.walk = walk
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case walk
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.walk = try container.decode(RentalWalk.self, forKey: .walk)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(walk, forKey: .walk)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.walk
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/walk")
            }
        }
    }
}
