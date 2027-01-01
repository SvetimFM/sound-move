// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughRoomStatusAction.schema.json

import Foundation

/// How covered this room looks so far, from "just_started" to "complete".
public enum WalkthroughRoomStatusActionCoverage: Codable, Hashable, Sendable {
    case justStarted
    case partial
    case mostlyCovered
    case complete
    case unrecognized(String)

    public static let allKnown: [WalkthroughRoomStatusActionCoverage] = [.justStarted, .partial, .mostlyCovered, .complete]

    public var rawValue: String {
        switch self {
        case .justStarted: return "just_started"
        case .partial: return "partial"
        case .mostlyCovered: return "mostly_covered"
        case .complete: return "complete"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "just_started": self = .justStarted
        case "partial": self = .partial
        case "mostly_covered": self = .mostlyCovered
        case "complete": self = .complete
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WalkthroughRoomStatusActionCoverage(rawValue: raw)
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
