// GENERATED FILE - do not edit.
// Source: schemas/ai/PlanBoxAction.schema.json

import Foundation

/// The kind of box to use, from the reference hints given in context.
public enum PlanBoxActionBoxType: Codable, Hashable, Sendable {
    case small
    case medium
    case large
    case wardrobe
    case dishPack
    case unrecognized(String)

    public static let allKnown: [PlanBoxActionBoxType] = [.small, .medium, .large, .wardrobe, .dishPack]

    public var rawValue: String {
        switch self {
        case .small: return "small"
        case .medium: return "medium"
        case .large: return "large"
        case .wardrobe: return "wardrobe"
        case .dishPack: return "dish_pack"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "small": self = .small
        case "medium": self = .medium
        case "large": self = .large
        case "wardrobe": self = .wardrobe
        case "dish_pack": self = .dishPack
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = PlanBoxActionBoxType(rawValue: raw)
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
