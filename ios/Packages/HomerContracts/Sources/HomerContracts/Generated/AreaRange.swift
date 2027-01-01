// GENERATED FILE - do not edit.
// Source: schemas/common/AreaRange.schema.json

import Foundation

/// An estimated floor area as a range rather than a bare number, since a home's size is rarely known exactly when it's first entered. Follows the same shape as VolumeRange/WeightRange.
public struct AreaRange: Codable, Hashable, Sendable {
    /// The low end of the estimated floor area, in square feet.
    public let lowSqFt: Double
    /// The high end of the estimated floor area, in square feet. Greater than or equal to `lowSqFt`. Capped well above any real home - untrusted input must never be able to inflate this into an unreasonable number.
    public let highSqFt: Double
    /// How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score.
    public let confidence: Double?
    /// A short label for how the range was produced (for example "size_band" when picked from a tappable band, or "user_entered"). Null when the method is not recorded.
    public let method: String?

    public init(lowSqFt: Double, highSqFt: Double, confidence: Double?, method: String?) {
        self.lowSqFt = lowSqFt
        self.highSqFt = highSqFt
        self.confidence = confidence
        self.method = method
    }

    private enum CodingKeys: String, CodingKey {
        case lowSqFt
        case highSqFt
        case confidence
        case method
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.lowSqFt = try container.decode(Double.self, forKey: .lowSqFt)
        self.highSqFt = try container.decode(Double.self, forKey: .highSqFt)
        self.confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
        self.method = try container.decodeIfPresent(String.self, forKey: .method)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lowSqFt, forKey: .lowSqFt)
        try container.encode(highSqFt, forKey: .highSqFt)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(method, forKey: .method)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.lowSqFt
            if v0 < 0 {
                throw ValidationError(pointer: "/lowSqFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        do {
            let v0 = self.highSqFt
            if v0 < 0 {
                throw ValidationError(pointer: "/highSqFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 20000 {
                throw ValidationError(pointer: "/highSqFt", keyword: "maximum", message: "must be <= 20000, got \(v0)")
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
