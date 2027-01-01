// GENERATED FILE - do not edit.
// Source: schemas/common/CompanyInquiry.schema.json

import Foundation

/// Whether a call to a number obtained independently confirmed this offer and who should receive payment.
public enum CompanyInquiryCallback: Codable, Hashable, Sendable {
    case confirmed
    case denied
    case unanswered
    case unrecognized(String)

    public static let allKnown: [CompanyInquiryCallback] = [.confirmed, .denied, .unanswered]

    public var rawValue: String {
        switch self {
        case .confirmed: return "confirmed"
        case .denied: return "denied"
        case .unanswered: return "unanswered"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "confirmed": self = .confirmed
        case "denied": self = .denied
        case "unanswered": self = .unanswered
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CompanyInquiryCallback(rawValue: raw)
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
