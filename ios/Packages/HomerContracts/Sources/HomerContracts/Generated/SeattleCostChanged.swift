// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCost.schema.json

import Foundation

/// Move changes since the last review. A new session always requires a fresh review before comparing.
public enum SeattleCostChanged: Codable, Hashable, Sendable {
    case trip
    case load
    case sources
    case unrecognized(String)

    public static let allKnown: [SeattleCostChanged] = [.trip, .load, .sources]

    public var rawValue: String {
        switch self {
        case .trip: return "trip"
        case .load: return "load"
        case .sources: return "sources"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "trip": self = .trip
        case "load": self = .load
        case "sources": self = .sources
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SeattleCostChanged(rawValue: raw)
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
