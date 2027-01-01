// GENERATED FILE - do not edit.
// Source: schemas/common/RentalWalk.schema.json

import Foundation

/// Type of space recorded.
public enum RentalWalkRoom: Codable, Hashable, Sendable {
    case entry
    case living
    case dining
    case kitchen
    case bedroom
    case bathroom
    case laundry
    case hall
    case storage
    case outside
    case other
    case unrecognized(String)

    public static let allKnown: [RentalWalkRoom] = [.entry, .living, .dining, .kitchen, .bedroom, .bathroom, .laundry, .hall, .storage, .outside, .other]

    public var rawValue: String {
        switch self {
        case .entry: return "entry"
        case .living: return "living"
        case .dining: return "dining"
        case .kitchen: return "kitchen"
        case .bedroom: return "bedroom"
        case .bathroom: return "bathroom"
        case .laundry: return "laundry"
        case .hall: return "hall"
        case .storage: return "storage"
        case .outside: return "outside"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "entry": self = .entry
        case "living": self = .living
        case "dining": self = .dining
        case "kitchen": self = .kitchen
        case "bedroom": self = .bedroom
        case "bathroom": self = .bathroom
        case "laundry": self = .laundry
        case "hall": self = .hall
        case "storage": self = .storage
        case "outside": self = .outside
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalWalkRoom(rawValue: raw)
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
