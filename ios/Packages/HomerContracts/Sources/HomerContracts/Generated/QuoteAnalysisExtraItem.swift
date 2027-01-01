// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisExtraItem.schema.json

import Foundation

/// A concept the quote lists that no household item matches (docs/briefs/phase-1d-diff-and-risk.md deliverable 2: 'extra on the quote'). Mirrors HomerDomain's own ExtraQuoteItem.
public struct QuoteAnalysisExtraItem: Codable, Hashable, Sendable {
    /// The quote's own text for this item.
    public let description: String
    /// How many the quote lists.
    public let quantity: Int

    public init(description: String, quantity: Int) {
        self.description = description
        self.quantity = quantity
    }

    private enum CodingKeys: String, CodingKey {
        case description
        case quantity
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.description = try container.decode(String.self, forKey: .description)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        try container.encode(quantity, forKey: .quantity)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.description
            if v0.count < 1 {
                throw ValidationError(pointer: "/description", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/description", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.quantity
            if v0 < 1 {
                throw ValidationError(pointer: "/quantity", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/quantity", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
    }
}
