// GENERATED FILE - do not edit.
// Source: schemas/common/VolumeRange.schema.json

import Foundation

/// An estimated volume as a range rather than a bare number, since estimates (an item's size, a move's total cubic footage) are never exact. Follows the same shape later ranges (weight, distance) should use.
public struct VolumeRange: Codable, Hashable, Sendable {
    /// The low end of the estimated volume, in cubic feet.
    public let lowCuFt: Double
    /// The high end of the estimated volume, in cubic feet. Greater than or equal to `lowCuFt`. Capped well above any real single item or room (security review L3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number.
    public let highCuFt: Double
    /// How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score.
    public let confidence: Double?
    /// A short label for how the range was produced (for example "category_prior" or "roomplan_scan"). Null when the method is not recorded.
    public let method: String?

    public init(lowCuFt: Double, highCuFt: Double, confidence: Double?, method: String?) {
        self.lowCuFt = lowCuFt
        self.highCuFt = highCuFt
        self.confidence = confidence
        self.method = method
    }

    private enum CodingKeys: String, CodingKey {
        case lowCuFt
        case highCuFt
        case confidence
        case method
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.lowCuFt = try container.decode(Double.self, forKey: .lowCuFt)
        self.highCuFt = try container.decode(Double.self, forKey: .highCuFt)
        self.confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
        self.method = try container.decodeIfPresent(String.self, forKey: .method)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lowCuFt, forKey: .lowCuFt)
        try container.encode(highCuFt, forKey: .highCuFt)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(method, forKey: .method)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.lowCuFt
            if v0 < 0 {
                throw ValidationError(pointer: "/lowCuFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        do {
            let v0 = self.highCuFt
            if v0 < 0 {
                throw ValidationError(pointer: "/highCuFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 2000 {
                throw ValidationError(pointer: "/highCuFt", keyword: "maximum", message: "must be <= 2000, got \(v0)")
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
