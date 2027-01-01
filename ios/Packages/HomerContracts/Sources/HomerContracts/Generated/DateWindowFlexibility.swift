// GENERATED FILE - do not edit.
// Source: schemas/common/DateWindow.schema.json

import Foundation

/// How firm the window is. `exact` means the date cannot move, `flexible` means it can shift within or beyond the window, and `unknown` means flexibility has not been recorded yet.
public enum DateWindowFlexibility: Codable, Hashable, Sendable {
    case exact
    case flexible
    case unknown
    case unrecognized(String)

    public static let allKnown: [DateWindowFlexibility] = [.exact, .flexible, .unknown]

    public var rawValue: String {
        switch self {
        case .exact: return "exact"
        case .flexible: return "flexible"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "exact": self = .exact
        case "flexible": self = .flexible
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = DateWindowFlexibility(rawValue: raw)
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
