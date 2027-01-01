// GENERATED FILE - do not edit.
// Source: schemas/common/HomeKind.schema.json

import Foundation

/// The kind of dwelling a home is. Used on the home itself and wherever a fact depends on dwelling type (for example access and parking questions).
public enum HomeKind: Codable, Hashable, Sendable {
    case apartment
    case house
    case condo
    case townhouse
    case storageUnit
    case other
    case unrecognized(String)

    public static let allKnown: [HomeKind] = [.apartment, .house, .condo, .townhouse, .storageUnit, .other]

    public var rawValue: String {
        switch self {
        case .apartment: return "apartment"
        case .house: return "house"
        case .condo: return "condo"
        case .townhouse: return "townhouse"
        case .storageUnit: return "storage_unit"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "apartment": self = .apartment
        case "house": self = .house
        case "condo": self = .condo
        case "townhouse": self = .townhouse
        case "storage_unit": self = .storageUnit
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = HomeKind(rawValue: raw)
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
