// GENERATED FILE - do not edit.
// Source: schemas/common/WeightRange.schema.json

import Foundation

/// An estimated weight as a range rather than a bare number, since estimates (an item's weight, a move's total shipment weight) are never exact. Mirrors VolumeRange's shape.
public struct WeightRange: Codable, Hashable, Sendable {
    /// The low end of the estimated weight, in pounds.
    public let lowLb: Double
    /// The high end of the estimated weight, in pounds. Greater than or equal to `lowLb`. Capped well above any real single item or room (security review L3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number.
    public let highLb: Double
    /// How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score.
    public let confidence: Double?
    /// A short label for how the range was produced (for example "category_prior" or "roomplan_scan"). Null when the method is not recorded.
    public let method: String?

    public init(lowLb: Double, highLb: Double, confidence: Double?, method: String?) {
        self.lowLb = lowLb
        self.highLb = highLb
        self.confidence = confidence
        self.method = method
    }

    private enum CodingKeys: String, CodingKey {
        case lowLb
        case highLb
        case confidence
        case method
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.lowLb = try container.decode(Double.self, forKey: .lowLb)
        self.highLb = try container.decode(Double.self, forKey: .highLb)
        self.confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
        self.method = try container.decodeIfPresent(String.self, forKey: .method)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lowLb, forKey: .lowLb)
        try container.encode(highLb, forKey: .highLb)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(method, forKey: .method)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.lowLb
            if v0 < 0 {
                throw ValidationError(pointer: "/lowLb", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        do {
            let v0 = self.highLb
            if v0 < 0 {
                throw ValidationError(pointer: "/highLb", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 5000 {
                throw ValidationError(pointer: "/highLb", keyword: "maximum", message: "must be <= 5000, got \(v0)")
            }
        }
        if let v0 = self.confidence {
            if v0 < 0 {
                throw ValidationError(pointer: "/confidence", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/confidence", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
    }
}
