// GENERATED FILE - do not edit.
// Source: schemas/common/RentalConcern.schema.json

import Foundation

/// One observation about a surface in a rental, without deciding cause or responsibility.
public enum RentalConcern: Codable, Hashable, Sendable {
    case mark
    case cleaning
    case crack
    case loose
    case leak
    case operation
    case missing
    case other
    case unrecognized(String)

    public static let allKnown: [RentalConcern] = [.mark, .cleaning, .crack, .loose, .leak, .operation, .missing, .other]

    public var rawValue: String {
        switch self {
        case .mark: return "mark"
        case .cleaning: return "cleaning"
        case .crack: return "crack"
        case .loose: return "loose"
        case .leak: return "leak"
        case .operation: return "operation"
        case .missing: return "missing"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "mark": self = .mark
        case "cleaning": self = .cleaning
        case "crack": self = .crack
        case "loose": self = .loose
        case "leak": self = .leak
        case "operation": self = .operation
        case "missing": self = .missing
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalConcern(rawValue: raw)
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
