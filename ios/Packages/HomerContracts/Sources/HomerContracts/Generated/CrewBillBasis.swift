// GENERATED FILE - do not edit.
// Source: schemas/common/CrewBill.schema.json

import Foundation

/// The rate covers the whole crew, one worker or is unclear.
public enum CrewBillBasis: Codable, Hashable, Sendable {
    case unknown
    case crew
    case worker
    case unrecognized(String)

    public static let allKnown: [CrewBillBasis] = [.unknown, .crew, .worker]

    public var rawValue: String {
        switch self {
        case .unknown: return "unknown"
        case .crew: return "crew"
        case .worker: return "worker"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unknown": self = .unknown
        case "crew": self = .crew
        case "worker": self = .worker
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CrewBillBasis(rawValue: raw)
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
