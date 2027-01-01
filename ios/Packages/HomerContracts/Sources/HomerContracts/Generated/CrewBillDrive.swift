// GENERATED FILE - do not edit.
// Source: schemas/common/CrewBill.schema.json

import Foundation

/// Whether the observed drive is included in this time rate.
public enum CrewBillDrive: Codable, Hashable, Sendable {
    case unknown
    case include
    case exclude
    case unrecognized(String)

    public static let allKnown: [CrewBillDrive] = [.unknown, .include, .exclude]

    public var rawValue: String {
        switch self {
        case .unknown: return "unknown"
        case .include: return "include"
        case .exclude: return "exclude"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unknown": self = .unknown
        case "include": self = .include
        case "exclude": self = .exclude
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CrewBillDrive(rawValue: raw)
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
