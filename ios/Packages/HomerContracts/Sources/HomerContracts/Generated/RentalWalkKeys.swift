// GENERATED FILE - do not edit.
// Source: schemas/common/RentalWalk.schema.json

import Foundation

/// Key exchange and receipt status as reported during the check.
public enum RentalWalkKeys: Codable, Hashable, Sendable {
    case unsure
    case waiting
    case exchanged
    case receipt
    case unrecognized(String)

    public static let allKnown: [RentalWalkKeys] = [.unsure, .waiting, .exchanged, .receipt]

    public var rawValue: String {
        switch self {
        case .unsure: return "unsure"
        case .waiting: return "waiting"
        case .exchanged: return "exchanged"
        case .receipt: return "receipt"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unsure": self = .unsure
        case "waiting": self = .waiting
        case "exchanged": self = .exchanged
        case "receipt": self = .receipt
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalWalkKeys(rawValue: raw)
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
