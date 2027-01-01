// GENERATED FILE - do not edit.
// Source: schemas/common/RentalWalk.schema.json

import Foundation

/// The departing or receiving home in this move.
public enum RentalWalkHome: Codable, Hashable, Sendable {
    case leaving
    case entering
    case unrecognized(String)

    public static let allKnown: [RentalWalkHome] = [.leaving, .entering]

    public var rawValue: String {
        switch self {
        case .leaving: return "leaving"
        case .entering: return "entering"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "leaving": self = .leaving
        case "entering": self = .entering
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalWalkHome(rawValue: raw)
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
