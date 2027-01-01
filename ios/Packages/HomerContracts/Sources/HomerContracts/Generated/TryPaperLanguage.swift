// GENERATED FILE - do not edit.
// Source: schemas/gateway/TryPaper.schema.json

import Foundation

/// The language the paper is in, as a two-letter code.
public enum TryPaperLanguage: Codable, Hashable, Sendable {
    case en
    case es
    case unrecognized(String)

    public static let allKnown: [TryPaperLanguage] = [.en, .es]

    public var rawValue: String {
        switch self {
        case .en: return "en"
        case .es: return "es"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "en": self = .en
        case "es": self = .es
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = TryPaperLanguage(rawValue: raw)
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
