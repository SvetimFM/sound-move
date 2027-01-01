// GENERATED FILE - do not edit.
// Source: schemas/common/ItemCategory.schema.json

import Foundation

/// The broad kind of a household item, used to group inventory candidates and to look up plausibility priors (typical volume and weight ranges) by category. Pick the closest fit; use "other" only when nothing else is close.
public enum ItemCategory: Codable, Hashable, Sendable {
    case furniture
    case appliance
    case electronics
    case boxes
    case decor
    case kitchenware
    case books
    case clothing
    case outdoor
    case fitness
    case tools
    case other
    case unrecognized(String)

    public static let allKnown: [ItemCategory] = [.furniture, .appliance, .electronics, .boxes, .decor, .kitchenware, .books, .clothing, .outdoor, .fitness, .tools, .other]

    public var rawValue: String {
        switch self {
        case .furniture: return "furniture"
        case .appliance: return "appliance"
        case .electronics: return "electronics"
        case .boxes: return "boxes"
        case .decor: return "decor"
        case .kitchenware: return "kitchenware"
        case .books: return "books"
        case .clothing: return "clothing"
        case .outdoor: return "outdoor"
        case .fitness: return "fitness"
        case .tools: return "tools"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "furniture": self = .furniture
        case "appliance": self = .appliance
        case "electronics": self = .electronics
        case "boxes": self = .boxes
        case "decor": self = .decor
        case "kitchenware": self = .kitchenware
        case "books": self = .books
        case "clothing": self = .clothing
        case "outdoor": self = .outdoor
        case "fitness": self = .fitness
        case "tools": self = .tools
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ItemCategory(rawValue: raw)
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
