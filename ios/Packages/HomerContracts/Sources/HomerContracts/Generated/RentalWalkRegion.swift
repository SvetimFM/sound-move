// GENERATED FILE - do not edit.
// Source: schemas/common/RentalWalk.schema.json

import Foundation

/// The resident’s location category for this home only.
public enum RentalWalkRegion: Codable, Hashable, Sendable {
    case unsure
    case seattle
    case washington
    case elsewhere
    case unrecognized(String)

    public static let allKnown: [RentalWalkRegion] = [.unsure, .seattle, .washington, .elsewhere]

    public var rawValue: String {
        switch self {
        case .unsure: return "unsure"
        case .seattle: return "seattle"
        case .washington: return "washington"
        case .elsewhere: return "elsewhere"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unsure": self = .unsure
        case "seattle": self = .seattle
        case "washington": self = .washington
        case "elsewhere": self = .elsewhere
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalWalkRegion(rawValue: raw)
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
