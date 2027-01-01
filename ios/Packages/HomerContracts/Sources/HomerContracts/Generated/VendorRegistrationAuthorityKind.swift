// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistrationAuthority.schema.json

import Foundation

/// `carrier_common` and `carrier_contract` are the two forms of for-hire motor carrier authority; `broker` is household-goods broker authority. A mover needs carrier_common or carrier_contract authority to transport goods itself, or broker authority to arrange the move through another carrier (docs/glossary.md: Carrier, Broker).
public enum VendorRegistrationAuthorityKind: Codable, Hashable, Sendable {
    case carrierCommon
    case carrierContract
    case broker
    case unrecognized(String)

    public static let allKnown: [VendorRegistrationAuthorityKind] = [.carrierCommon, .carrierContract, .broker]

    public var rawValue: String {
        switch self {
        case .carrierCommon: return "carrier_common"
        case .carrierContract: return "carrier_contract"
        case .broker: return "broker"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "carrier_common": self = .carrierCommon
        case "carrier_contract": self = .carrierContract
        case "broker": self = .broker
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = VendorRegistrationAuthorityKind(rawValue: raw)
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
