// GENERATED FILE - do not edit.
// Source: schemas/common/RentalWalk.schema.json

import Foundation

/// Whether the resident reports a security deposit.
public enum RentalWalkDeposit: Codable, Hashable, Sendable {
    case unsure
    case yes
    case no
    case unrecognized(String)

    public static let allKnown: [RentalWalkDeposit] = [.unsure, .yes, .no]

    public var rawValue: String {
        switch self {
        case .unsure: return "unsure"
        case .yes: return "yes"
        case .no: return "no"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unsure": self = .unsure
        case "yes": self = .yes
        case "no": self = .no
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalWalkDeposit(rawValue: raw)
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
