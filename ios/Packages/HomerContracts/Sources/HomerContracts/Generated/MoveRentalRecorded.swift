// GENERATED FILE - do not edit.
// Source: schemas/events/MoveRentalRecorded.schema.json

import Foundation

/// One immutable personal walkthrough in a move. A second visit is a new record.
public struct MoveRentalRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move that owns this observation.
    public let moveId: UUID
    /// The resident’s reviewed record for one room.
    public let walk: RentalWalk

    public init(type: String, moveId: UUID, walk: RentalWalk) {
        self.type = type
        self.moveId = moveId
        self.walk = walk
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case walk
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.walk = try container.decode(RentalWalk.self, forKey: .walk)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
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
