// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostCategory.schema.json

import Foundation

/// Cost area to check independently for every alternative.
public enum MoveCostCategory: Codable, Hashable, Sendable {
    case transport
    case labor
    case travel
    case supplies
    case storage
    case access
    case protection
    case other
    case unrecognized(String)

    public static let allKnown: [MoveCostCategory] = [.transport, .labor, .travel, .supplies, .storage, .access, .protection, .other]

    public var rawValue: String {
        switch self {
        case .transport: return "transport"
        case .labor: return "labor"
        case .travel: return "travel"
        case .supplies: return "supplies"
        case .storage: return "storage"
        case .access: return "access"
        case .protection: return "protection"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "transport": self = .transport
        case "labor": self = .labor
        case "travel": self = .travel
        case "supplies": self = .supplies
        case "storage": self = .storage
        case "access": self = .access
        case "protection": self = .protection
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveCostCategory(rawValue: raw)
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
