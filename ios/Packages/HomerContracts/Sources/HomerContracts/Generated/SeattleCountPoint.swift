// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCount.schema.json

import Foundation

/// Which end of the move was observed.
public enum SeattleCountPoint: Codable, Hashable, Sendable {
    case pickup
    case delivery
    case unrecognized(String)

    public static let allKnown: [SeattleCountPoint] = [.pickup, .delivery]

    public var rawValue: String {
        switch self {
        case .pickup: return "pickup"
        case .delivery: return "delivery"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "pickup": self = .pickup
        case "delivery": self = .delivery
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeattleCountPoint(rawValue: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// An unrecognized value is always invalid to write, even though decoding it succeeds
    /// (schemas/README.md "Validation in each language"): a case this app version does not
    /// know cannot have been a value it chose deliberately.
    public func validate() throws {
        if case .unrecognized(let raw) = self {
            throw ValidationError(pointer: "", keyword: "enum", message: "unrecognized value \(raw)")
        }
    }
}
