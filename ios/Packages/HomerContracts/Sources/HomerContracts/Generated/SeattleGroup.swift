// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleGroup.schema.json

import Foundation

/// A loose inventory line with more than one piece. Its recorded volume and weight are totals for the whole group.
public struct SeattleGroup: Codable, Hashable, Sendable {
    /// Loose line, never a carton.
    public let itemId: UUID
    /// Exact number of pieces sharing this label.
    public let quantity: Int

    public init(itemId: UUID, quantity: Int) {
        self.itemId = itemId
        self.quantity = quantity
    }

    private enum CodingKeys: String, CodingKey {
        case itemId
        case quantity
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.quantity = try container.decode(Int.self, forKey: .quantity)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(quantity, forKey: .quantity)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.quantity
            if v0 < 2 {
                throw ValidationError(pointer: "/quantity", keyword: "minimum", message: "must be >= 2, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/quantity", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
    }
}
