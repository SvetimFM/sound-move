// GENERATED FILE - do not edit.
// Source: schemas/common/CompanyInquiry.schema.json

import Foundation

/// Role and status the person saw for the relevant household goods service, on the detail page.
public enum CompanyInquiryAuthority: Codable, Hashable, Sendable {
    case carrierActive
    case brokerActive
    case restricted
    case unclear
    case unrecognized(String)

    public static let allKnown: [CompanyInquiryAuthority] = [.carrierActive, .brokerActive, .restricted, .unclear]

    public var rawValue: String {
        switch self {
        case .carrierActive: return "carrier_active"
        case .brokerActive: return "broker_active"
        case .restricted: return "restricted"
        case .unclear: return "unclear"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "carrier_active": self = .carrierActive
        case "broker_active": self = .brokerActive
        case "restricted": self = .restricted
        case "unclear": self = .unclear
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CompanyInquiryAuthority(rawValue: raw)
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
