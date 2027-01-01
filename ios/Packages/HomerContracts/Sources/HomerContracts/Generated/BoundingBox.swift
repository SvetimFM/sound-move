// GENERATED FILE - do not edit.
// Source: schemas/common/BoundingBox.schema.json

import Foundation

/// A rectangle within one image, normalized to the image's own width and height so it does not depend on the image's actual pixel dimensions: (0,0) is the top-left corner and (1,1) is the bottom-right corner. `x + width` and `y + height` must each be at most 1 (the box stays inside the image) - checked by code, since JSON Schema cannot express a sum of two fields.
public struct BoundingBox: Codable, Hashable, Sendable {
    /// The box's left edge, as a fraction of the image width (0 = left edge, 1 = right edge).
    public let x: Double
    /// The box's top edge, as a fraction of the image height (0 = top edge, 1 = bottom edge).
    public let y: Double
    /// The box's width, as a fraction of the image width.
    public let width: Double
    /// The box's height, as a fraction of the image height.
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    private enum CodingKeys: String, CodingKey {
        case x
        case y
        case width
        case height
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.x = try container.decode(Double.self, forKey: .x)
        self.y = try container.decode(Double.self, forKey: .y)
        self.width = try container.decode(Double.self, forKey: .width)
        self.height = try container.decode(Double.self, forKey: .height)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(x, forKey: .x)
        try container.encode(y, forKey: .y)
        try container.encode(width, forKey: .width)
        try container.encode(height, forKey: .height)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.x
            if v0 < 0 {
                throw ValidationError(pointer: "/x", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/x", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.y
            if v0 < 0 {
                throw ValidationError(pointer: "/y", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/y", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.width
            if v0 < 0 {
                throw ValidationError(pointer: "/width", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/width", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.height
            if v0 < 0 {
                throw ValidationError(pointer: "/height", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/height", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
    }
}
