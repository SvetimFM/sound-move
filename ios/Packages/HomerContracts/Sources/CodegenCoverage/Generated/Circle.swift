// GENERATED FILE - do not edit.
// Source: schemas/shapes/Circle.schema.json

import Foundation
import HomerContracts

/// Test fixture: one member of a plain (non-dotted) discriminator union.
public struct Circle: Codable, Hashable, Sendable {
    /// Discriminator; always "circle".
    public let kind: String
    /// The circle's radius.
    public let radius: Double

    public init(kind: String, radius: Double) {
        self.kind = kind
        self.radius = radius
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case radius
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(String.self, forKey: .kind)
        self.radius = try container.decode(Double.self, forKey: .radius)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(radius, forKey: .radius)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
