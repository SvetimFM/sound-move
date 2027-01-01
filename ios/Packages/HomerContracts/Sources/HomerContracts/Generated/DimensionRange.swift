// GENERATED FILE - do not edit.
// Source: schemas/common/DimensionRange.schema.json

import Foundation

/// An estimated length as a range rather than a bare number, in inches. Used for a single characteristic dimension of an item (for example its longest side), not a full length x width x height box - enough to answer "will this fit through a doorway or in the truck" without the extra precision a full 3D box would claim. Mirrors VolumeRange's and WeightRange's shape.
public struct DimensionRange: Codable, Hashable, Sendable {
    /// The low end of the estimated dimension, in inches. Capped well above any real single item (security review fix round 2, item 3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number.
    public let lowIn: Double
    /// The high end of the estimated dimension, in inches. Greater than or equal to `lowIn`. Capped well above any real single item (security review fix round 2, item 3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number.
    public let highIn: Double
    /// How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score.
    public let confidence: Double?
    /// A short label for how the range was produced (for example "category_prior" or "roomplan_scan"). Null when the method is not recorded.
    public let method: String?

    public init(lowIn: Double, highIn: Double, confidence: Double?, method: String?) {
        self.lowIn = lowIn
        self.highIn = highIn
        self.confidence = confidence
        self.method = method
    }

    private enum CodingKeys: String, CodingKey {
        case lowIn
        case highIn
        case confidence
        case method
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.lowIn = try container.decode(Double.self, forKey: .lowIn)
        self.highIn = try container.decode(Double.self, forKey: .highIn)
        self.confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
        self.method = try container.decodeIfPresent(String.self, forKey: .method)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lowIn, forKey: .lowIn)
        try container.encode(highIn, forKey: .highIn)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(method, forKey: .method)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.lowIn
            if v0 < 0 {
                throw ValidationError(pointer: "/lowIn", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 600 {
                throw ValidationError(pointer: "/lowIn", keyword: "maximum", message: "must be <= 600, got \(v0)")
            }
        }
        do {
            let v0 = self.highIn
            if v0 < 0 {
                throw ValidationError(pointer: "/highIn", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 600 {
                throw ValidationError(pointer: "/highIn", keyword: "maximum", message: "must be <= 600, got \(v0)")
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
