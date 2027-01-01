// GENERATED FILE - do not edit.
// Source: schemas/common/OfferServiceTerm.schema.json

import Foundation

/// Whether it is included, priced separately, excluded or unclear.
public enum OfferServiceTermTreatment: Codable, Hashable, Sendable {
    case included
    case extra
    case excluded
    case unclear
    case unrecognized(String)

    public static let allKnown: [OfferServiceTermTreatment] = [.included, .extra, .excluded, .unclear]

    public var rawValue: String {
        switch self {
        case .included: return "included"
        case .extra: return "extra"
        case .excluded: return "excluded"
        case .unclear: return "unclear"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "included": self = .included
        case "extra": self = .extra
        case "excluded": self = .excluded
        case "unclear": self = .unclear
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = OfferServiceTermTreatment(rawValue: raw)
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
