// GENERATED FILE - do not edit.
// Source: schemas/ai/ValuationType.schema.json

import Foundation

/// The liability protection a moving quote offers for loss or damage (docs/glossary.md, US moving terms: Released Value Protection, Full Value Protection). `other` covers a named valuation scheme that is neither of those (for example third-party insurance). `unknown` means the document does not state this.
public enum ValuationType: Codable, Hashable, Sendable {
    case releasedValue
    case fullValue
    case other
    case unknown
    case unrecognized(String)

    public static let allKnown: [ValuationType] = [.releasedValue, .fullValue, .other, .unknown]

    public var rawValue: String {
        switch self {
        case .releasedValue: return "released_value"
        case .fullValue: return "full_value"
        case .other: return "other"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "released_value": self = .releasedValue
        case "full_value": self = .fullValue
        case "other": self = .other
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ValuationType(rawValue: raw)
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
