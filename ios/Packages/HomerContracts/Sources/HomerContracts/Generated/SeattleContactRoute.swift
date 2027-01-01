// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleContact.schema.json

import Foundation

/// Route at the time of contact.
public enum SeattleContactRoute: Codable, Hashable, Sendable {
    case washington
    case interstate
    case otherState
    case unknown
    case unrecognized(String)

    public static let allKnown: [SeattleContactRoute] = [.washington, .interstate, .otherState, .unknown]

    public var rawValue: String {
        switch self {
        case .washington: return "washington"
        case .interstate: return "interstate"
        case .otherState: return "other_state"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "washington": self = .washington
        case "interstate": self = .interstate
        case "other_state": self = .otherState
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeattleContactRoute(rawValue: raw)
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
