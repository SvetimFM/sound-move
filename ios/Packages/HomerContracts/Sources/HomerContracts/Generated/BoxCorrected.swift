// GENERATED FILE - do not edit.
// Source: schemas/events/BoxCorrected.schema.json

import Foundation

/// The user edited one field of a box already committed by `box.added` (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2). Field-level, like `item.corrected`: one event per changed field, on the box's own stream.
public struct BoxCorrected: Codable, Hashable, Sendable {
    /// Discriminator; always "box.corrected".
    public let type: String
    /// The id of the box being corrected.
    public let boxId: UUID
    /// Which field was corrected. `room_id`'s value is the new room's id, as text.
    public let field: BoxCorrectedField
    /// The corrected value, as display text (for example "14" for a number, or "true" for fragile). Empty only for contents_summary, meaning the user cleared it to no summary.
    public let value: String
    /// The value this replaces, as display text. Null if, for some reason, the prior value was not known at correction time.
    public let previousValue: String?

    public init(type: String, boxId: UUID, field: BoxCorrectedField, value: String, previousValue: String?) {
        self.type = type
        self.boxId = boxId
        self.field = field
        self.value = value
        self.previousValue = previousValue
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case boxId
        case field
        case value
        case previousValue
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let boxIdString = try container.decode(String.self, forKey: .boxId)
        guard let boxIdValue = UUID(uuidString: boxIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .boxId, in: container, debugDescription: "Invalid UUID string for boxId")
        }
        self.boxId = boxIdValue
        self.field = try container.decode(BoxCorrectedField.self, forKey: .field)
        self.value = try container.decode(String.self, forKey: .value)
        self.previousValue = try container.decodeIfPresent(String.self, forKey: .previousValue)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(boxId.uuidString.lowercased(), forKey: .boxId)
        try container.encode(field, forKey: .field)
        try container.encode(value, forKey: .value)
        try container.encode(previousValue, forKey: .previousValue)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.field
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/field")
            }
        }
        do {
            let v0 = self.value
            if v0.count > 500 {
                throw ValidationError(pointer: "/value", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.previousValue {
            if v0.count > 500 {
                throw ValidationError(pointer: "/previousValue", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
    }
}
