// GENERATED FILE - do not edit.
// Source: schemas/events/MoveIssueUpdated.schema.json

import Foundation

/// State explicitly recorded.
public enum MoveIssueUpdatedState: Codable, Hashable, Sendable {
    case open
    case submitted
    case resolved
    case unrecognized(String)

    public static let allKnown: [MoveIssueUpdatedState] = [.open, .submitted, .resolved]

    public var rawValue: String {
        switch self {
        case .open: return "open"
        case .submitted: return "submitted"
        case .resolved: return "resolved"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "open": self = .open
        case "submitted": self = .submitted
        case "resolved": self = .resolved
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveIssueUpdatedState(rawValue: raw)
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
