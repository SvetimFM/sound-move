// GENERATED FILE - do not edit.
// Source: schemas/common/ReleaseReport.schema.json

import Foundation

/// What the mover said the demand represents. Leave unknown if unclear or no amount is known.
public enum ReleaseReportBasis: Codable, Hashable, Sendable {
    case unknown
    case invoice
    case dueNow
    case extra
    case unrecognized(String)

    public static let allKnown: [ReleaseReportBasis] = [.unknown, .invoice, .dueNow, .extra]

    public var rawValue: String {
        switch self {
        case .unknown: return "unknown"
        case .invoice: return "invoice"
        case .dueNow: return "due_now"
        case .extra: return "extra"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unknown": self = .unknown
        case "invoice": self = .invoice
        case "due_now": self = .dueNow
        case "extra": self = .extra
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ReleaseReportBasis(rawValue: raw)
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
