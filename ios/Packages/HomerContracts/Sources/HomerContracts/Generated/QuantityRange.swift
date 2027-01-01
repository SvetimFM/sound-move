// GENERATED FILE - do not edit.
// Source: schemas/common/QuantityRange.schema.json

import Foundation

/// An estimated count as a range rather than a bare number, used for things counted rather than measured (for example how many medium boxes to buy). Mirrors VolumeRange's and WeightRange's shape, with counts instead of a physical unit.
public struct QuantityRange: Codable, Hashable, Sendable {
    /// The low end of the estimated count.
    public let lowCount: Int
    /// The high end of the estimated count. Greater than or equal to `lowCount`. Capped well above any real single-item or single-move need - untrusted text must never be able to inflate this into an unreasonable number.
    public let highCount: Int
    /// How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score.
    public let confidence: Double?
    /// A short label for how the range was produced (for example "model_estimate" or "volume_heuristic"). Null when the method is not recorded.
    public let method: String?

    public init(lowCount: Int, highCount: Int, confidence: Double?, method: String?) {
        self.lowCount = lowCount
        self.highCount = highCount
        self.confidence = confidence
        self.method = method
    }

    private enum CodingKeys: String, CodingKey {
        case lowCount
        case highCount
        case confidence
        case method
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.lowCount = try container.decode(Int.self, forKey: .lowCount)
        self.highCount = try container.decode(Int.self, forKey: .highCount)
        self.confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
        self.method = try container.decodeIfPresent(String.self, forKey: .method)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lowCount, forKey: .lowCount)
        try container.encode(highCount, forKey: .highCount)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(method, forKey: .method)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.lowCount
            if v0 < 0 {
                throw ValidationError(pointer: "/lowCount", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        do {
            let v0 = self.highCount
            if v0 < 0 {
                throw ValidationError(pointer: "/highCount", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/highCount", keyword: "maximum", message: "must be <= 500, got \(v0)")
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
