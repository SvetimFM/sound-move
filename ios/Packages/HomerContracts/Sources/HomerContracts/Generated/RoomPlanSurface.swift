// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanSurface.schema.json

import Foundation

/// One wall, door, window or opening RoomPlan found while scanning a room, with its size. Walls bound the room; doors, windows and openings are gaps RoomPlan found within a wall.
public struct RoomPlanSurface: Codable, Hashable, Sendable {
    /// What kind of surface this is.
    public let kind: RoomPlanSurfaceKind
    /// The surface's width, in feet.
    public let widthFt: Double
    /// The surface's height, in feet.
    public let heightFt: Double

    public init(kind: RoomPlanSurfaceKind, widthFt: Double, heightFt: Double) {
        self.kind = kind
        self.widthFt = widthFt
        self.heightFt = heightFt
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case widthFt
        case heightFt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(RoomPlanSurfaceKind.self, forKey: .kind)
        self.widthFt = try container.decode(Double.self, forKey: .widthFt)
        self.heightFt = try container.decode(Double.self, forKey: .heightFt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(widthFt, forKey: .widthFt)
        try container.encode(heightFt, forKey: .heightFt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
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
            let v0 = self.heightFt
            if v0 < 0 {
                throw ValidationError(pointer: "/heightFt", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 60 {
                throw ValidationError(pointer: "/heightFt", keyword: "maximum", message: "must be <= 60, got \(v0)")
            }
        }
    }
}
