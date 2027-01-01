// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisInventoryComparison.schema.json

import Foundation

/// The household's inventory matched against a quote's listed inventory (docs/briefs/phase-1d-diff-and-risk.md deliverable 2: 'match_inventory'). Mirrors HomerDomain's own InventoryMatchResult/BoxCountComparison. Present on a QuoteAnalysis only once the household has items to compare against; null means 'no inventory yet' (the UI then says 'Scan your home to compare').
public struct QuoteAnalysisInventoryComparison: Codable, Hashable, Sendable {
    /// Household concepts the quote covers (quotedQuantity >= householdQuantity).
    public let matched: [QuoteAnalysisInventoryCount]
    /// Household concepts the quote doesn't fully cover: entirely absent or short by count.
    public let missing: [QuoteAnalysisInventoryCount]
    /// Concepts the quote lists that no household item matches.
    public let extra: [QuoteAnalysisExtraItem]
    /// How many boxes the quote lists.
    public let quotedBoxCount: Int
    /// How many boxes the household's own box-category items estimate, for comparison (for example '18 boxes quoted, ~34 estimated').
    public let estimatedBoxCount: Int

    public init(matched: [QuoteAnalysisInventoryCount], missing: [QuoteAnalysisInventoryCount], extra: [QuoteAnalysisExtraItem], quotedBoxCount: Int, estimatedBoxCount: Int) {
        self.matched = matched
        self.missing = missing
        self.extra = extra
        self.quotedBoxCount = quotedBoxCount
        self.estimatedBoxCount = estimatedBoxCount
    }

    private enum CodingKeys: String, CodingKey {
        case matched
        case missing
        case extra
        case quotedBoxCount
        case estimatedBoxCount
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.matched = try container.decode([QuoteAnalysisInventoryCount].self, forKey: .matched)
        self.missing = try container.decode([QuoteAnalysisInventoryCount].self, forKey: .missing)
        self.extra = try container.decode([QuoteAnalysisExtraItem].self, forKey: .extra)
        self.quotedBoxCount = try container.decode(Int.self, forKey: .quotedBoxCount)
        self.estimatedBoxCount = try container.decode(Int.self, forKey: .estimatedBoxCount)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(matched, forKey: .matched)
        try container.encode(missing, forKey: .missing)
        try container.encode(extra, forKey: .extra)
        try container.encode(quotedBoxCount, forKey: .quotedBoxCount)
        try container.encode(estimatedBoxCount, forKey: .estimatedBoxCount)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.matched
            if v0.count > 500 {
                throw ValidationError(pointer: "/matched", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/matched" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.missing
            if v0.count > 500 {
                throw ValidationError(pointer: "/missing", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/missing" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.extra
            if v0.count > 500 {
                throw ValidationError(pointer: "/extra", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/extra" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.quotedBoxCount
            if v0 < 0 {
                throw ValidationError(pointer: "/quotedBoxCount", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/quotedBoxCount", keyword: "maximum", message: "must be <= 100000, got \(v0)")
            }
        }
        do {
            let v0 = self.estimatedBoxCount
            if v0 < 0 {
                throw ValidationError(pointer: "/estimatedBoxCount", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/estimatedBoxCount", keyword: "maximum", message: "must be <= 100000, got \(v0)")
            }
        }
    }
}
