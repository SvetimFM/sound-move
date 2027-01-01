// GENERATED FILE - do not edit.
// Source: schemas/common/DurationRange.schema.json

import Foundation

/// An estimated duration as a range rather than a bare number, in minutes. Used wherever a task's time (for example how long packing an item is likely to take) is estimated rather than measured. Mirrors VolumeRange's and WeightRange's shape.
public struct DurationRange: Codable, Hashable, Sendable {
    /// The low end of the estimated duration, in minutes.
    public let lowMin: Double
    /// The high end of the estimated duration, in minutes. Greater than or equal to `lowMin`. Capped well above any single item or small group's packing time - untrusted text must never be able to inflate this into an unreasonable number.
    public let highMin: Double
    /// How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score.
    public let confidence: Double?
    /// A short label for how the range was produced (for example "model_estimate"). Null when the method is not recorded.
    public let method: String?

    public init(lowMin: Double, highMin: Double, confidence: Double?, method: String?) {
        self.lowMin = lowMin
        self.highMin = highMin
        self.confidence = confidence
        self.method = method
    }

    private enum CodingKeys: String, CodingKey {
        case lowMin
        case highMin
        case confidence
        case method
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.lowMin = try container.decode(Double.self, forKey: .lowMin)
        self.highMin = try container.decode(Double.self, forKey: .highMin)
        self.confidence = try container.decodeIfPresent(Double.self, forKey: .confidence)
        self.method = try container.decodeIfPresent(String.self, forKey: .method)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lowMin, forKey: .lowMin)
        try container.encode(highMin, forKey: .highMin)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(method, forKey: .method)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.lowMin
            if v0 < 0 {
                throw ValidationError(pointer: "/lowMin", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
        }
        do {
            let v0 = self.highMin
            if v0 < 0 {
                throw ValidationError(pointer: "/highMin", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1440 {
                throw ValidationError(pointer: "/highMin", keyword: "maximum", message: "must be <= 1440, got \(v0)")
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
