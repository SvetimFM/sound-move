// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadChecked.schema.json

import Foundation

/// Personal review of the relevant sources, or the summary of a public registration lookup.
public enum MoverLeadCheckedMethod: Codable, Hashable, Sendable {
    case resident
    case federalLookup
    case unrecognized(String)

    public static let allKnown: [MoverLeadCheckedMethod] = [.resident, .federalLookup]

    public var rawValue: String {
        switch self {
        case .resident: return "resident"
        case .federalLookup: return "federal_lookup"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "resident": self = .resident
        case "federal_lookup": self = .federalLookup
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverLeadCheckedMethod(rawValue: raw)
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
