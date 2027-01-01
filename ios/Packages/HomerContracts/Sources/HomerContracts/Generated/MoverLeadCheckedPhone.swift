// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadChecked.schema.json

import Foundation

/// Ephemeral comparison of business numbers, without the numbers.
public enum MoverLeadCheckedPhone: Codable, Hashable, Sendable {
    case same
    case different
    case unknown
    case unrecognized(String)

    public static let allKnown: [MoverLeadCheckedPhone] = [.same, .different, .unknown]

    public var rawValue: String {
        switch self {
        case .same: return "same"
        case .different: return "different"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "same": self = .same
        case "different": self = .different
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverLeadCheckedPhone(rawValue: raw)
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
