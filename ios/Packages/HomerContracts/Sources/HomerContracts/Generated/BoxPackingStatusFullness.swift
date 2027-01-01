// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxPackingStatus.schema.json

import Foundation

/// Visual fullness category.
public enum BoxPackingStatusFullness: Codable, Hashable, Sendable {
    case empty
    case started
    case halfFull
    case nearlyFull
    case full
    case unknown
    case unrecognized(String)

    public static let allKnown: [BoxPackingStatusFullness] = [.empty, .started, .halfFull, .nearlyFull, .full, .unknown]

    public var rawValue: String {
        switch self {
        case .empty: return "empty"
        case .started: return "started"
        case .halfFull: return "half_full"
        case .nearlyFull: return "nearly_full"
        case .full: return "full"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "empty": self = .empty
        case "started": self = .started
        case "half_full": self = .halfFull
        case "nearly_full": self = .nearlyFull
        case "full": self = .full
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BoxPackingStatusFullness(rawValue: raw)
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
