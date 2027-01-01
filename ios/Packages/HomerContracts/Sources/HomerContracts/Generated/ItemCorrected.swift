// GENERATED FILE - do not edit.
// Source: schemas/events/ItemCorrected.schema.json

import Foundation

/// The user edited one field of an item already committed by `item.added` (docs/briefs/phase-1c-inventory-review.md: "edit (label, category, quantity)"). Field-level, like `quote.fact_corrected`: one event per changed field, on the item's own stream.
public struct ItemCorrected: Codable, Hashable, Sendable {
    /// Discriminator; always "item.corrected".
    public let type: String
    /// The id of the item being corrected.
    public let itemId: UUID
    /// Which field was corrected. Fix round 1 item 1 adds disassemblyNotes: the review screen's edit sheet lets the user edit or clear an already-confirmed item's notes, same as any other field.
    public let field: ItemCorrectedField
    /// The corrected value, as display text (for example "3" for a quantity, or "furniture" for a category). Empty only for disassemblyNotes, meaning the user cleared it to no notes - every other field's value is always non-empty.
    public let value: String
    /// The value this replaces, as display text. Null if, for some reason, the prior value was not known at correction time.
    public let previousValue: String?

    public init(type: String, itemId: UUID, field: ItemCorrectedField, value: String, previousValue: String?) {
        self.type = type
        self.itemId = itemId
        self.field = field
        self.value = value
        self.previousValue = previousValue
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case itemId
        case field
        case value
        case previousValue
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.field = try container.decode(ItemCorrectedField.self, forKey: .field)
        self.value = try container.decode(String.self, forKey: .value)
        self.previousValue = try container.decodeIfPresent(String.self, forKey: .previousValue)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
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
            if v0.count > 200 {
                throw ValidationError(pointer: "/value", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.previousValue {
            if v0.count > 200 {
                throw ValidationError(pointer: "/previousValue", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
    }
}
