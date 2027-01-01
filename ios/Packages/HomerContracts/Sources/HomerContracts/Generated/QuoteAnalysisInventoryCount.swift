// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisInventoryCount.schema.json

import Foundation

/// One household inventory concept (a synonym group's canonical member, e.g. 'sofa') compared against the quote's listed inventory - used for both the matched and the missing side of a QuoteAnalysisInventoryComparison (docs/briefs/phase-1d-diff-and-risk.md deliverable 2). Mirrors HomerDomain's own MatchedInventoryItem/MissingInventoryItem, which share this same shape.
public struct QuoteAnalysisInventoryCount: Codable, Hashable, Sendable {
    /// The household's own label for this concept (for example "Sofa").
    public let label: String
    /// The item's broad category.
    public let category: ItemCategory
    /// How many of this concept the household has.
    public let householdQuantity: Int
    /// How many of this concept the quote lists. Less than householdQuantity for a missing entry (zero when the quote doesn't list it at all); greater than or equal to householdQuantity for a matched entry.
    public let quotedQuantity: Int

    public init(label: String, category: ItemCategory, householdQuantity: Int, quotedQuantity: Int) {
        self.label = label
        self.category = category
        self.householdQuantity = householdQuantity
        self.quotedQuantity = quotedQuantity
    }

    private enum CodingKeys: String, CodingKey {
        case label
        case category
        case householdQuantity
        case quotedQuantity
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.label = try container.decode(String.self, forKey: .label)
        self.category = try container.decode(ItemCategory.self, forKey: .category)
        self.householdQuantity = try container.decode(Int.self, forKey: .householdQuantity)
        self.quotedQuantity = try container.decode(Int.self, forKey: .quotedQuantity)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(label, forKey: .label)
        try container.encode(category, forKey: .category)
        try container.encode(householdQuantity, forKey: .householdQuantity)
        try container.encode(quotedQuantity, forKey: .quotedQuantity)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.label
            if v0.count < 1 {
                throw ValidationError(pointer: "/label", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/label", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.category
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/category")
            }
        }
        do {
            let v0 = self.householdQuantity
            if v0 < 0 {
                throw ValidationError(pointer: "/householdQuantity", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/householdQuantity", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
        do {
            let v0 = self.quotedQuantity
            if v0 < 0 {
                throw ValidationError(pointer: "/quotedQuantity", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/quotedQuantity", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
    }
}
