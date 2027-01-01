// GENERATED FILE - do not edit.
// Source: schemas/shapes/Square.schema.json

import Foundation
import HomerContracts

/// Test fixture: the other member of a plain (non-dotted) discriminator union.
public struct Square: Codable, Hashable, Sendable {
    /// Discriminator; always "square".
    public let kind: String
    /// The square's side length.
    public let side: Double

    public init(kind: String, side: Double) {
        self.kind = kind
        self.side = side
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case side
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(String.self, forKey: .kind)
        self.side = try container.decode(Double.self, forKey: .side)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(side, forKey: .side)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
