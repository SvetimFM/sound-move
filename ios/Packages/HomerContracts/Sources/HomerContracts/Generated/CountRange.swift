// GENERATED FILE - do not edit.
// Source: schemas/common/CountRange.schema.json

import Foundation

/// An estimated count as a range rather than a bare number, since a quantity inferred from volume or typical use (for example how many medium boxes a move will need) is never exact. Mirrors VolumeRange/WeightRange's shape.
public struct CountRange: Codable, Hashable, Sendable {
    /// The low end of the estimated count.
    public let low: Int
    /// The high end of the estimated count. Greater than or equal to `low`. Capped well above any real household's needs - untrusted text must never be able to inflate this into an unreasonable number.
    public let high: Int
    /// How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score.
    public let confidence: Double?
    /// A short label for how the range was produced (for example "volume_estimate" or "model_estimate"). Null when the method is not recorded.
    public let method: String?

    public init(low: Int, high: Int, confidence: Double?, method: String?) {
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
        self.low = try container.decode(Int.self, forKey: .low)
        self.high = try container.decode(Int.self, forKey: .high)
        self.confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
        self.method = try container.decodeIfPresent(String.self, forKey: .method)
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
            if v0 < 0 {
                throw ValidationError(pointer: "/low", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        do {
            let v0 = self.high
            if v0 < 0 {
                throw ValidationError(pointer: "/high", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 2000 {
                throw ValidationError(pointer: "/high", keyword: "maximum", message: "must be <= 2000, got \(v0)")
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
