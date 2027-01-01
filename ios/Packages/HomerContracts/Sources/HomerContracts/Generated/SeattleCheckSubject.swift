// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCheck.schema.json

import Foundation

/// Company on the offer, or the named company that takes custody.
public enum SeattleCheckSubject: Codable, Hashable, Sendable {
    case company
    case carrier
    case unrecognized(String)

    public static let allKnown: [SeattleCheckSubject] = [.company, .carrier]

    public var rawValue: String {
        switch self {
        case .company: return "company"
        case .carrier: return "carrier"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "company": self = .company
        case "carrier": self = .carrier
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeattleCheckSubject(rawValue: raw)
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
