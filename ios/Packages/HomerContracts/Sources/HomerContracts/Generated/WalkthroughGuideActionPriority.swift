// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuideAction.schema.json

import Foundation

/// How urgent this prompt is relative to any others this step - "high" for something likely to matter a lot (a large closet, a probable high-value item), "low" for a minor nicety.
public enum WalkthroughGuideActionPriority: Codable, Hashable, Sendable {
    case high
    case normal
    case low
    case unrecognized(String)

    public static let allKnown: [WalkthroughGuideActionPriority] = [.high, .normal, .low]

    public var rawValue: String {
        switch self {
        case .high: return "high"
        case .normal: return "normal"
        case .low: return "low"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "high": self = .high
        case "normal": self = .normal
        case "low": self = .low
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WalkthroughGuideActionPriority(rawValue: raw)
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
