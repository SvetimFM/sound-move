// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanObject.schema.json

import Foundation

/// One piece of furniture or a fixed appliance RoomPlan recognized and measured while scanning a room. Becomes an inventory candidate with a measured (not estimated) volume.
public struct RoomPlanObject: Codable, Hashable, Sendable {
    /// The kind of object RoomPlan recognized. "other" covers any category this app version does not know by name, including a future RoomPlan category - never fails the scan over an unrecognized value.
    public let category: RoomPlanObjectCategory
    /// The object's width, in feet, from RoomPlan's own measurement.
    public let widthFt: Double
    /// The object's length (depth), in feet, from RoomPlan's own measurement.
    public let lengthFt: Double
    /// The object's height, in feet, from RoomPlan's own measurement.
    public let heightFt: Double
    /// RoomPlan's own confidence that it identified this object's category correctly.
    public let confidence: RoomPlanObjectConfidence

    public init(category: RoomPlanObjectCategory, widthFt: Double, lengthFt: Double, heightFt: Double, confidence: RoomPlanObjectConfidence) {
        self.category = category
        self.widthFt = widthFt
        self.lengthFt = lengthFt
        self.heightFt = heightFt
        self.confidence = confidence
    }

    private enum CodingKeys: String, CodingKey {
        case category
        case widthFt
        case lengthFt
        case heightFt
        case confidence
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.category = try container.decode(RoomPlanObjectCategory.self, forKey: .category)
        self.widthFt = try container.decode(Double.self, forKey: .widthFt)
        self.lengthFt = try container.decode(Double.self, forKey: .lengthFt)
        self.heightFt = try container.decode(Double.self, forKey: .heightFt)
        self.confidence = try container.decode(RoomPlanObjectConfidence.self, forKey: .confidence)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(category, forKey: .category)
        try container.encode(widthFt, forKey: .widthFt)
        try container.encode(lengthFt, forKey: .lengthFt)
        try container.encode(heightFt, forKey: .heightFt)
        try container.encode(confidence, forKey: .confidence)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.category
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/category")
            }
        }
        do {
            let v0 = self.widthFt
            if v0 < 0 {
                throw ValidationError(pointer: "/widthFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100 {
                throw ValidationError(pointer: "/widthFt", keyword: "maximum", message: "must be <= 100, got \(v0)")
            }
        }
        do {
            let v0 = self.lengthFt
            if v0 < 0 {
                throw ValidationError(pointer: "/lengthFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100 {
                throw ValidationError(pointer: "/lengthFt", keyword: "maximum", message: "must be <= 100, got \(v0)")
            }
        }
        do {
            let v0 = self.heightFt
            if v0 < 0 {
                throw ValidationError(pointer: "/heightFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100 {
                throw ValidationError(pointer: "/heightFt", keyword: "maximum", message: "must be <= 100, got \(v0)")
            }
        }
        do {
            let v0 = self.confidence
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/confidence")
            }
        }
    }
}
