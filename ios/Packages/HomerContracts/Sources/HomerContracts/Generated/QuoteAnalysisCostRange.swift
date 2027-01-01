// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisCostRange.schema.json

import Foundation

/// A realistic cost estimate as a range, never a point value (docs/briefs/phase-1d-diff-and-risk.md deliverable 4: 'Never show it as a single number'). Mirrors HomerDomain's own QuoteCostRange. `method` is shown next to the range so the user always knows how it was produced.
public struct QuoteAnalysisCostRange: Codable, Hashable, Sendable {
    /// The low end of the realistic range.
    public let low: Money
    /// The high end of the realistic range.
    public let high: Money
    /// How confident this v0, rule-based method is in the range it produced, from 0 to 1.
    public let confidence: Double
    /// A short label for how the range was produced (for example "binding_plus_10pct" or "nonbinding_volume_ratio") - the method text always shown next to the range.
    public let method: String

    public init(low: Money, high: Money, confidence: Double, method: String) {
        self.low = low
        self.high = high
        self.confidence = confidence
        self.method = method
    }

    private enum CodingKeys: String, CodingKey {
        case low
        case high
        case confidence
        case method
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.low = try container.decode(Money.self, forKey: .low)
        self.high = try container.decode(Money.self, forKey: .high)
        self.confidence = try container.decode(Double.self, forKey: .confidence)
        self.method = try container.decode(String.self, forKey: .method)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(low, forKey: .low)
        try container.encode(high, forKey: .high)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(method, forKey: .method)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.low
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/low")
            }
        }
        do {
            let v0 = self.high
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/high")
            }
        }
        do {
            let v0 = self.confidence
            if v0 < 0 {
                throw ValidationError(pointer: "/confidence", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/confidence", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.method
            if v0.count < 1 {
                throw ValidationError(pointer: "/method", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
        }
    }
}
