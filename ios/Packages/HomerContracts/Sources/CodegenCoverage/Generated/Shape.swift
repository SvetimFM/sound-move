// GENERATED FILE - do not edit.
// Source: schemas/shapes/Shape.schema.json

import Foundation
import HomerContracts

/// Test fixture: a discriminated union outside events/, so its discriminator values must be plain lower_snake_case.
public enum Shape: Codable, Hashable, Sendable {
    case circle(Circle)
    case square(Square)
    case unrecognized(type: String, raw: JSONValue)

    private enum DiscriminatorKey: String, CodingKey {
        case kind
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DiscriminatorKey.self)
        let discriminatorValue = try container.decode(String.self, forKey: .kind)
        switch discriminatorValue {
        case "circle":
            self = .circle(try Circle(from: decoder))
        case "square":
            self = .square(try Square(from: decoder))
        default:
            let raw = try JSONValue(from: decoder)
            self = .unrecognized(type: discriminatorValue, raw: raw)
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .circle(let value): try value.encode(to: encoder)
        case .square(let value): try value.encode(to: encoder)
        case .unrecognized(_, let raw): try raw.encode(to: encoder)
        }
    }

    /// Recurses into the active member's own `validate()`, without prefixing its pointer:
    /// a member's fields sit at the same JSON level as the union itself (there is no
    /// wrapper key for the case name). An unrecognized member is always invalid to write,
    /// even though decoding it succeeds (schemas/README.md "Validation in each language").
    public func validate() throws {
        switch self {
        case .circle(let value): try value.validate()
        case .square(let value): try value.validate()
        case .unrecognized(let type, _):
            throw ValidationError(pointer: "", keyword: "discriminator", message: "unrecognized discriminator value \(type)")
        }
    }
}
