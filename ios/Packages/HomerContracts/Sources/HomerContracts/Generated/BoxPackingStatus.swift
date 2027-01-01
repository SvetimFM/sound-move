// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxPackingStatus.schema.json

import Foundation

/// How full the selected carton appears to be and an optional rough weight range.
public struct BoxPackingStatus: Codable, Hashable, Sendable {
    /// The household's box number, 1 through 9999.
    public let boxNumber: Int
    /// Position of the supporting frame in the current step.
    public let frameIndex: Int
    /// Visual fullness category.
    public let fullness: BoxPackingStatusFullness
    /// Rough range for the whole carton, when available.
    public let estimatedWeight: WeightRange?

    public init(boxNumber: Int, frameIndex: Int, fullness: BoxPackingStatusFullness, estimatedWeight: WeightRange?) {
        self.boxNumber = boxNumber
        self.frameIndex = frameIndex
        self.fullness = fullness
        self.estimatedWeight = estimatedWeight
    }

    private enum CodingKeys: String, CodingKey {
        case boxNumber
        case frameIndex
        case fullness
        case estimatedWeight
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.boxNumber = try container.decode(Int.self, forKey: .boxNumber)
        self.frameIndex = try container.decode(Int.self, forKey: .frameIndex)
        self.fullness = try container.decode(BoxPackingStatusFullness.self, forKey: .fullness)
        self.estimatedWeight = try container.decodeIfPresent(WeightRange.self, forKey: .estimatedWeight)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(boxNumber, forKey: .boxNumber)
        try container.encode(frameIndex, forKey: .frameIndex)
        try container.encode(fullness, forKey: .fullness)
        try container.encode(estimatedWeight, forKey: .estimatedWeight)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.boxNumber
            if v0 < 1 {
                throw ValidationError(pointer: "/boxNumber", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 9999 {
                throw ValidationError(pointer: "/boxNumber", keyword: "maximum", message: "must be <= 9999, got \(v0)")
            }
        }
        do {
            let v0 = self.frameIndex
            if v0 < 0 {
                throw ValidationError(pointer: "/frameIndex", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 3 {
                throw ValidationError(pointer: "/frameIndex", keyword: "maximum", message: "must be <= 3, got \(v0)")
            }
        }
        do {
            let v0 = self.fullness
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/fullness")
            }
        }
        if let v0 = self.estimatedWeight {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/estimatedWeight")
            }
        }
    }
}
