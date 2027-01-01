// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanDimensions.schema.json

import Foundation

/// Approximate rectangular bounds of a detected floor section, plus the tallest recorded wall. A bound can include unusable space or cover only part of a room.
public struct RoomPlanDimensions: Codable, Hashable, Sendable {
    /// The floor's width, in feet, from RoomPlan's own floor surface dimensions.
    public let widthFt: Double
    /// The floor's length, in feet, from RoomPlan's own floor surface dimensions.
    public let lengthFt: Double
    /// Height of the tallest recorded wall in feet. Zero means no wall height is available. Ceiling height is unknown.
    public let wallHeightFt: Double

    public init(widthFt: Double, lengthFt: Double, wallHeightFt: Double) {
        self.widthFt = widthFt
        self.lengthFt = lengthFt
        self.wallHeightFt = wallHeightFt
    }

    private enum CodingKeys: String, CodingKey {
        case widthFt
        case lengthFt
        case wallHeightFt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.widthFt = try container.decode(Double.self, forKey: .widthFt)
        self.lengthFt = try container.decode(Double.self, forKey: .lengthFt)
        self.wallHeightFt = try container.decode(Double.self, forKey: .wallHeightFt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(widthFt, forKey: .widthFt)
        try container.encode(lengthFt, forKey: .lengthFt)
        try container.encode(wallHeightFt, forKey: .wallHeightFt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.widthFt
            if v0 < 0 {
                throw ValidationError(pointer: "/widthFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 200 {
                throw ValidationError(pointer: "/widthFt", keyword: "maximum", message: "must be <= 200, got \(v0)")
            }
        }
        do {
            let v0 = self.lengthFt
            if v0 < 0 {
                throw ValidationError(pointer: "/lengthFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 200 {
                throw ValidationError(pointer: "/lengthFt", keyword: "maximum", message: "must be <= 200, got \(v0)")
            }
        }
        do {
            let v0 = self.wallHeightFt
            if v0 < 0 {
                throw ValidationError(pointer: "/wallHeightFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 60 {
                throw ValidationError(pointer: "/wallHeightFt", keyword: "maximum", message: "must be <= 60, got \(v0)")
            }
        }
    }
}
