// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteType.schema.json

import Foundation

/// How a moving quote's price is committed (docs/glossary.md, US moving terms: Binding estimate, Non-binding estimate, Binding not-to-exceed). `hourly` is a local/hourly-rate quote rather than a weight- or volume-based estimate. `unknown` means the document does not state this.
public enum QuoteType: Codable, Hashable, Sendable {
    case binding
    case nonbinding
    case bindingNotToExceed
    case hourly
    case unknown
    case unrecognized(String)

    public static let allKnown: [QuoteType] = [.binding, .nonbinding, .bindingNotToExceed, .hourly, .unknown]

    public var rawValue: String {
        switch self {
        case .binding: return "binding"
        case .nonbinding: return "nonbinding"
        case .bindingNotToExceed: return "binding_not_to_exceed"
        case .hourly: return "hourly"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "binding": self = .binding
        case "nonbinding": self = .nonbinding
        case "binding_not_to_exceed": self = .bindingNotToExceed
        case "hourly": self = .hourly
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = QuoteType(rawValue: raw)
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
