// GENERATED FILE - do not edit.
// Source: schemas/events/MoveMoneyRecorded.schema.json

import Foundation

/// Effect on the ledger.
public enum MoveMoneyRecordedKind: Codable, Hashable, Sendable {
    case extraRequested
    case payment
    case refund
    case expense
    case unrecognized(String)

    public static let allKnown: [MoveMoneyRecordedKind] = [.extraRequested, .payment, .refund, .expense]

    public var rawValue: String {
        switch self {
        case .extraRequested: return "extra_requested"
        case .payment: return "payment"
        case .refund: return "refund"
        case .expense: return "expense"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "extra_requested": self = .extraRequested
        case "payment": self = .payment
        case "refund": self = .refund
        case "expense": self = .expense
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveMoneyRecordedKind(rawValue: raw)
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
