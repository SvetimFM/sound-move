// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceInput.schema.json

import Foundation

/// Whether the moving company's crew packs this item, or the household packs it themselves. Guidance differs: a household-packed item gets techniques and materials, a mover-packed item mainly gets hazard and access warnings. ("self" is a reserved Swift keyword and cannot be a generated enum case, so this uses "household" instead.)
public enum PackingGuidanceInputWhoPacks: Codable, Hashable, Sendable {
    case mover
    case household
    case unrecognized(String)

    public static let allKnown: [PackingGuidanceInputWhoPacks] = [.mover, .household]

    public var rawValue: String {
        switch self {
        case .mover: return "mover"
        case .household: return "household"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "mover": self = .mover
        case "household": self = .household
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = PackingGuidanceInputWhoPacks(rawValue: raw)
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
