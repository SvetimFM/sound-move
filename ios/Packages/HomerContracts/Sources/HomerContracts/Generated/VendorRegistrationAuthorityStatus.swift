// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistrationAuthority.schema.json

import Foundation

/// `active` means currently authorized. `inactive` means revoked, suspended, or otherwise no longer in effect. `pending` means an application is in progress. `none` means FMCSA has no record of this authority kind for this carrier at all. `unknown` means FMCSA returned a status value this client doesn't recognize - the upstream vocabulary for this field is not fully documented (packages/fmcsa/src/mapping.ts's module note), so an unrecognized value is reported as unknown rather than guessed at as `none` (fix round 1, correctness item 1).
public enum VendorRegistrationAuthorityStatus: Codable, Hashable, Sendable {
    case active
    case inactive
    case pending
    case none
    case unknown
    case unrecognized(String)

    public static let allKnown: [VendorRegistrationAuthorityStatus] = [.active, .inactive, .pending, .none, .unknown]

    public var rawValue: String {
        switch self {
        case .active: return "active"
        case .inactive: return "inactive"
        case .pending: return "pending"
        case .none: return "none"
        case .unknown: return "unknown"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "active": self = .active
        case "inactive": self = .inactive
        case "pending": self = .pending
        case "none": self = .none
        case "unknown": self = .unknown
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = VendorRegistrationAuthorityStatus(rawValue: raw)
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
