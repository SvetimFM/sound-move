// GENERATED FILE - do not edit.
// Source: schemas/common/BuildingAccess.schema.json

import Foundation

/// Whether a large moving truck can get close enough.
public enum BuildingAccessTruck: Codable, Hashable, Sendable {
    case unknown
    case suitable
    case limited
    case unrecognized(String)

    public static let allKnown: [BuildingAccessTruck] = [.unknown, .suitable, .limited]

    public var rawValue: String {
        switch self {
        case .unknown: return "unknown"
        case .suitable: return "suitable"
        case .limited: return "limited"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unknown": self = .unknown
        case "suitable": self = .suitable
        case "limited": self = .limited
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BuildingAccessTruck(rawValue: raw)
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
