// GENERATED FILE - do not edit.
// Source: schemas/events/MoveBookingChosen.schema.json

import Foundation

/// Human resolution of conflicting changes to a date. Earlier entries stay in the timeline history.
public struct MoveBookingChosen: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Active booking the household selected.
    public let keepId: UUID
    /// Exactly the competing versions shown at review, including the selected booking.
    public let choices: [UUID]

    public init(type: String, moveId: UUID, keepId: UUID, choices: [UUID]) {
        self.type = type
        self.moveId = moveId
        self.keepId = keepId
        self.choices = choices
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case keepId
        case choices
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let keepIdString = try container.decode(String.self, forKey: .keepId)
        guard let keepIdValue = UUID(uuidString: keepIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .keepId, in: container, debugDescription: "Invalid UUID string for keepId")
        }
        self.keepId = keepIdValue
        self.choices = try container.decode([UUID].self, forKey: .choices)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(keepId.uuidString.lowercased(), forKey: .keepId)
        try container.encode(choices.map { value0 in value0.uuidString.lowercased() }, forKey: .choices)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.choices
            if v0.count < 2 {
                throw ValidationError(pointer: "/choices", keyword: "minItems", message: "expected at least 2 item(s), got \(v0.count)")
            }
            if v0.count > 3000 {
                throw ValidationError(pointer: "/choices", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/choices", keyword: "uniqueItems", message: "items must be unique")
            }
        }
    }
}
