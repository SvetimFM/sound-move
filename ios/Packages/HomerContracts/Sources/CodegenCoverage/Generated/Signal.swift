// GENERATED FILE - do not edit.
// Source: schemas/events/Signal.schema.json

import Foundation
import HomerContracts

/// Test fixture: a discriminated union under events/, so its discriminator values must be dotted lower_snake_case.
public enum Signal: Codable, Hashable, Sendable {
    case ping(Ping)
    case pong(Pong)
    case unrecognized(type: String, raw: JSONValue)

    private enum DiscriminatorKey: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DiscriminatorKey.self)
        let discriminatorValue = try container.decode(String.self, forKey: .type)
        switch discriminatorValue {
        case "signal.ping":
            self = .ping(try Ping(from: decoder))
        case "signal.pong":
            self = .pong(try Pong(from: decoder))
        default:
            let raw = try JSONValue(from: decoder)
            self = .unrecognized(type: discriminatorValue, raw: raw)
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .ping(let value): try value.encode(to: encoder)
        case .pong(let value): try value.encode(to: encoder)
        case .unrecognized(_, let raw): try raw.encode(to: encoder)
        }
    }

    /// Recurses into the active member's own `validate()`, without prefixing its pointer:
    /// a member's fields sit at the same JSON level as the union itself (there is no
    /// wrapper key for the case name). An unrecognized member is always invalid to write,
    /// even though decoding it succeeds (schemas/README.md "Validation in each language").
    public func validate() throws {
        switch self {
        case .ping(let value): try value.validate()
        case .pong(let value): try value.validate()
        case .unrecognized(let type, _):
            throw ValidationError(pointer: "", keyword: "discriminator", message: "unrecognized discriminator value \(type)")
        }
    }
}
