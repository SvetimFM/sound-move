// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverRecord.schema.json

import Foundation

/// Whether the active authority is as a carrier, a broker or both. `none` means no active interstate authority was found.
public enum MoverRecordRole: Codable, Hashable, Sendable {
    case carrier
    case broker
    case both
    case none
    case unrecognized(String)

    public static let allKnown: [MoverRecordRole] = [.carrier, .broker, .both, .none]

    public var rawValue: String {
        switch self {
        case .carrier: return "carrier"
        case .broker: return "broker"
        case .both: return "both"
        case .none: return "none"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "carrier": self = .carrier
        case "broker": self = .broker
        case "both": self = .both
        case "none": self = .none
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverRecordRole(rawValue: raw)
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
