// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadChecked.schema.json

import Foundation

/// Comparison of public business names and identifiers.
public enum MoverLeadCheckedIdentity: Codable, Hashable, Sendable {
    case matches
    case different
    case unclear
    case unrecognized(String)

    public static let allKnown: [MoverLeadCheckedIdentity] = [.matches, .different, .unclear]

    public var rawValue: String {
        switch self {
        case .matches: return "matches"
        case .different: return "different"
        case .unclear: return "unclear"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "matches": self = .matches
        case "different": self = .different
        case "unclear": self = .unclear
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverLeadCheckedIdentity(rawValue: raw)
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
