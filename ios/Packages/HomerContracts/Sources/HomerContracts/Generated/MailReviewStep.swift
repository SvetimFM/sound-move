// GENERATED FILE - do not edit.
// Source: schemas/common/MailReviewStep.schema.json

import Foundation

/// A general mail review step. A mark says only that the household reviewed the step.
public enum MailReviewStep: Codable, Hashable, Sendable {
    case post
    case senders
    case records
    case unrecognized(String)

    public static let allKnown: [MailReviewStep] = [.post, .senders, .records]

    public var rawValue: String {
        switch self {
        case .post: return "post"
        case .senders: return "senders"
        case .records: return "records"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "post": self = .post
        case "senders": self = .senders
        case "records": self = .records
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MailReviewStep(rawValue: raw)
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
