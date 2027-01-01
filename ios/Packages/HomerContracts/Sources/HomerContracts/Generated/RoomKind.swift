// GENERATED FILE - do not edit.
// Source: schemas/common/RoomKind.schema.json

import Foundation

/// What kind of room a room is, chosen when the room is added. Groups its captures and its inventory for the walkthrough and for review.
public enum RoomKind: Codable, Hashable, Sendable {
    case living
    case kitchen
    case dining
    case bedroom
    case bathroom
    case office
    case garage
    case storage
    case outdoor
    case other
    case unrecognized(String)

    public static let allKnown: [RoomKind] = [.living, .kitchen, .dining, .bedroom, .bathroom, .office, .garage, .storage, .outdoor, .other]

    public var rawValue: String {
        switch self {
        case .living: return "living"
        case .kitchen: return "kitchen"
        case .dining: return "dining"
        case .bedroom: return "bedroom"
        case .bathroom: return "bathroom"
        case .office: return "office"
        case .garage: return "garage"
        case .storage: return "storage"
        case .outdoor: return "outdoor"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "living": self = .living
        case "kitchen": self = .kitchen
        case "dining": self = .dining
        case "bedroom": self = .bedroom
        case "bathroom": self = .bathroom
        case "office": self = .office
        case "garage": self = .garage
        case "storage": self = .storage
        case "outdoor": self = .outdoor
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RoomKind(rawValue: raw)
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
