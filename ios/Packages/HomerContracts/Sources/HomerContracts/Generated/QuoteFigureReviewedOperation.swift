// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteFigureReviewed.schema.json

import Foundation

/// Record a value, omit one figure or confirm the rows of the current itemization.
public enum QuoteFigureReviewedOperation: Codable, Hashable, Sendable {
    case record
    case omit
    case checkList
    case unrecognized(String)

    public static let allKnown: [QuoteFigureReviewedOperation] = [.record, .omit, .checkList]

    public var rawValue: String {
        switch self {
        case .record: return "record"
        case .omit: return "omit"
        case .checkList: return "check_list"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "record": self = .record
        case "omit": self = .omit
        case "check_list": self = .checkList
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = QuoteFigureReviewedOperation(rawValue: raw)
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
