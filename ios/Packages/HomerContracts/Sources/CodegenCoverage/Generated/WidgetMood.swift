// GENERATED FILE - do not edit.
// Source: schemas/common/Widget.schema.json

import Foundation
import HomerContracts

/// A nullable inline enum. Includes "unknown" on purpose, to exercise the fallback-case collision: every generated enum already has a case named `unknown` for unrecognized values.
public enum WidgetMood: Codable, Hashable, Sendable {
    case happy
    case sad
    case unknown
    case unrecognized(String)

    public static let allKnown: [WidgetMood] = [.happy, .sad, .unknown]

    public var rawValue: String {
        switch self {
        case .happy: return "happy"
        case .sad: return "sad"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "happy": self = .happy
        case "sad": self = .sad
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WidgetMood(rawValue: raw)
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
