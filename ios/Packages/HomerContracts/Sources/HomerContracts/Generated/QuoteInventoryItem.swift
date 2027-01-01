// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteInventoryItem.schema.json

import Foundation

/// One item (or counted group of identical items) listed on a moving quote's inventory (docs/glossary.md: Item; US moving terms: Inventory (mover's)).
public struct QuoteInventoryItem: Codable, Hashable, Sendable {
    /// The item or item group as written or lightly cleaned up from the document (for example "Sofa" or "Boxes - books").
    public let description: String
    /// How many of this item the document lists. Null when the document does not give a count (for example a single named item with no stated quantity).
    public let quantity: Int?
    /// Where this item was found in the source document. Null when no specific supporting quote is available.
    public let span: Span?

    public init(description: String, quantity: Int?, span: Span?) {
        self.description = description
        self.quantity = quantity
        self.span = span
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case quantity
        case span
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.quantity = try container.decodeIfPresent(Int.self, forKey: .quantity)
        self.span = try container.decodeIfPresent(Span.self, forKey: .span)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(span, forKey: .span)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.quantity {
            if v0 < 0 {
                throw ValidationError(pointer: "/quantity", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        if let v0 = self.span {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/span")
            }
        }
    }
}
