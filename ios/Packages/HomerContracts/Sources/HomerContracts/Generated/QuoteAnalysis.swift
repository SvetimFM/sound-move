// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysis.schema.json

import Foundation

/// A quote's full analysis against the household's own inventory, the risk rules and the realistic cost range (docs/briefs/phase-1d-diff-and-risk.md), committed as a quote.analyzed event's payload. Deterministic and idempotent to recompute: the same quote, items and vendor registration always produce the same QuoteAnalysis, so the app only ever commits a new quote.analyzed when this value actually differs from the last one.
public struct QuoteAnalysis: Codable, Hashable, Sendable {
    /// The household's items matched against the quote's listed inventory. Null when the household has no items yet ('no inventory yet' - the UI says 'Scan your home to compare').
    public let inventoryComparison: QuoteAnalysisInventoryComparison?
    /// Every risk rule that fired, ranked in the risk-rule table's own order.
    public let flags: [QuoteAnalysisFlag]
    /// Every risk rule that couldn't yet decide because a fact it needs hasn't verified.
    public let checkNotes: [QuoteAnalysisCheckNote]
    /// The realistic cost range next to the quoted total. Null when the quote states no total at all - there is nothing to range yet.
    public let costRange: QuoteAnalysisCostRange?

    public init(inventoryComparison: QuoteAnalysisInventoryComparison?, flags: [QuoteAnalysisFlag], checkNotes: [QuoteAnalysisCheckNote], costRange: QuoteAnalysisCostRange?) {
        self.inventoryComparison = inventoryComparison
        self.flags = flags
        self.checkNotes = checkNotes
        self.costRange = costRange
    }

    private enum CodingKeys: String, CodingKey {
        case inventoryComparison
        case flags
        case checkNotes
        case costRange
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.inventoryComparison = try container.decodeIfPresent(QuoteAnalysisInventoryComparison.self, forKey: .inventoryComparison)
        self.flags = try container.decode([QuoteAnalysisFlag].self, forKey: .flags)
        self.checkNotes = try container.decode([QuoteAnalysisCheckNote].self, forKey: .checkNotes)
        self.costRange = try container.decodeIfPresent(QuoteAnalysisCostRange.self, forKey: .costRange)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(inventoryComparison, forKey: .inventoryComparison)
        try container.encode(flags, forKey: .flags)
        try container.encode(checkNotes, forKey: .checkNotes)
        try container.encode(costRange, forKey: .costRange)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.inventoryComparison {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/inventoryComparison")
            }
        }
        do {
            let v0 = self.flags
            if v0.count > 20 {
                throw ValidationError(pointer: "/flags", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/flags" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.checkNotes
            if v0.count > 20 {
                throw ValidationError(pointer: "/checkNotes", keyword: "maxItems", message: "expected at most 20 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/checkNotes" + "/\(i1)")
                    }
                }
            }
        }
        if let v0 = self.costRange {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/costRange")
            }
        }
    }
}
