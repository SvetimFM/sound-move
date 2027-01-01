// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistration.schema.json

import Foundation

/// A human-facing summary of `allowedToOperate` and the out-of-service flag together: "out_of_service" takes priority over "not_authorized" when both would otherwise apply, since an out-of-service order is the more specific and more urgent fact.
public enum VendorRegistrationOperatingStatus: Codable, Hashable, Sendable {
    case active
    case notAuthorized
    case outOfService
    case unrecognized(String)

    public static let allKnown: [VendorRegistrationOperatingStatus] = [.active, .notAuthorized, .outOfService]

    public var rawValue: String {
        switch self {
        case .active: return "active"
        case .notAuthorized: return "not_authorized"
        case .outOfService: return "out_of_service"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "active": self = .active
        case "not_authorized": self = .notAuthorized
        case "out_of_service": self = .outOfService
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = VendorRegistrationOperatingStatus(rawValue: raw)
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
