// GENERATED FILE - do not edit.
// Source: schemas/common/MoverProfile.schema.json

import Foundation

/// How this company described its role. A claim, never proof of authority.
public enum MoverProfileRole: Codable, Hashable, Sendable {
    case carrier
    case broker
    case both
    case labor
    case unknown
    case unrecognized(String)

    public static let allKnown: [MoverProfileRole] = [.carrier, .broker, .both, .labor, .unknown]

    public var rawValue: String {
        switch self {
        case .carrier: return "carrier"
        case .broker: return "broker"
        case .both: return "both"
        case .labor: return "labor"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "carrier": self = .carrier
        case "broker": self = .broker
        case "both": self = .both
        case "labor": self = .labor
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverProfileRole(rawValue: raw)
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
