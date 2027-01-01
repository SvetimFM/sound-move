// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanSummary.schema.json

import Foundation

/// A selection from a single on-device RoomPlan scan. Floor bounds and surfaces are optional in the review. Objects can omit fixtures, items left behind and missed detections. A summary can reveal details of a home. Sharing needs a separate decision.
public struct RoomPlanSummary: Codable, Hashable, Sendable {
    /// Bounds of a floor section and the tallest recorded wall, or null when unavailable or omitted.
    public let dimensions: RoomPlanDimensions?
    /// Recorded surfaces. The list can be incomplete or withheld.
    public let surfaces: [RoomPlanSurface]
    /// Objects retained from the scan, with approximate dimensions and category confidence.
    public let objects: [RoomPlanObject]

    public init(dimensions: RoomPlanDimensions?, surfaces: [RoomPlanSurface], objects: [RoomPlanObject]) {
        self.dimensions = dimensions
        self.surfaces = surfaces
        self.objects = objects
    }

    private enum CodingKeys: String, CodingKey {
        case dimensions
        case surfaces
        case objects
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.dimensions = try container.decodeIfPresent(RoomPlanDimensions.self, forKey: .dimensions)
        self.surfaces = try container.decode([RoomPlanSurface].self, forKey: .surfaces)
        self.objects = try container.decode([RoomPlanObject].self, forKey: .objects)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(dimensions, forKey: .dimensions)
        try container.encode(surfaces, forKey: .surfaces)
        try container.encode(objects, forKey: .objects)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.dimensions {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/dimensions")
            }
        }
        do {
            let v0 = self.surfaces
            if v0.count > 64 {
                throw ValidationError(pointer: "/surfaces", keyword: "maxItems", message: "expected at most 64 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/surfaces" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.objects
            if v0.count > 64 {
                throw ValidationError(pointer: "/objects", keyword: "maxItems", message: "expected at most 64 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/objects" + "/\(i1)")
                    }
                }
            }
        }
    }
}
