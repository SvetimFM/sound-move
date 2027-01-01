// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisFlag.schema.json

import Foundation

/// How urgently this flag needs the user's attention. `critical` is most urgent.
public enum QuoteAnalysisFlagSeverity: Codable, Hashable, Sendable {
    case critical
    case high
    case medium
    case unrecognized(String)

    public static let allKnown: [QuoteAnalysisFlagSeverity] = [.critical, .high, .medium]

    public var rawValue: String {
        switch self {
        case .critical: return "critical"
        case .high: return "high"
        case .medium: return "medium"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "critical": self = .critical
        case "high": self = .high
        case "medium": self = .medium
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = QuoteAnalysisFlagSeverity(rawValue: raw)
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
