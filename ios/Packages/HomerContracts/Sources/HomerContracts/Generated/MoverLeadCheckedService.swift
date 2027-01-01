// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadChecked.schema.json

import Foundation

/// A cargo or general authority listing requires separate confirmation of the specific household goods service.
public enum MoverLeadCheckedService: Codable, Hashable, Sendable {
    case carrierConfirmed
    case brokerConfirmed
    case restricted
    case unclear
    case carrierListing
    case brokerListing
    case dualListing
    case unrecognized(String)

    public static let allKnown: [MoverLeadCheckedService] = [.carrierConfirmed, .brokerConfirmed, .restricted, .unclear, .carrierListing, .brokerListing, .dualListing]

    public var rawValue: String {
        switch self {
        case .carrierConfirmed: return "carrier_confirmed"
        case .brokerConfirmed: return "broker_confirmed"
        case .restricted: return "restricted"
        case .unclear: return "unclear"
        case .carrierListing: return "carrier_listing"
        case .brokerListing: return "broker_listing"
        case .dualListing: return "dual_listing"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "carrier_confirmed": self = .carrierConfirmed
        case "broker_confirmed": self = .brokerConfirmed
        case "restricted": self = .restricted
        case "unclear": self = .unclear
        case "carrier_listing": self = .carrierListing
        case "broker_listing": self = .brokerListing
        case "dual_listing": self = .dualListing
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverLeadCheckedService(rawValue: raw)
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
