// GENERATED FILE - do not edit.
// Source: schemas/events/MoveBookingRecorded.schema.json

import Foundation

/// Kind of reservation or deadline.
public enum MoveBookingRecordedKind: Codable, Hashable, Sendable {
    case pickup
    case delivery
    case elevatorOrigin
    case elevatorDestination
    case parkingOrigin
    case parkingDestination
    case utility
    case servicesOld
    case servicesNew
    case deposit
    case reminder
    case homeCare
    case unrecognized(String)

    public static let allKnown: [MoveBookingRecordedKind] = [.pickup, .delivery, .elevatorOrigin, .elevatorDestination, .parkingOrigin, .parkingDestination, .utility, .servicesOld, .servicesNew, .deposit, .reminder, .homeCare]

    public var rawValue: String {
        switch self {
        case .pickup: return "pickup"
        case .delivery: return "delivery"
        case .elevatorOrigin: return "elevator_origin"
        case .elevatorDestination: return "elevator_destination"
        case .parkingOrigin: return "parking_origin"
        case .parkingDestination: return "parking_destination"
        case .utility: return "utility"
        case .servicesOld: return "services_old"
        case .servicesNew: return "services_new"
        case .deposit: return "deposit"
        case .reminder: return "reminder"
        case .homeCare: return "home_care"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "pickup": self = .pickup
        case "delivery": self = .delivery
        case "elevator_origin": self = .elevatorOrigin
        case "elevator_destination": self = .elevatorDestination
        case "parking_origin": self = .parkingOrigin
        case "parking_destination": self = .parkingDestination
        case "utility": self = .utility
        case "services_old": self = .servicesOld
        case "services_new": self = .servicesNew
        case "deposit": self = .deposit
        case "reminder": self = .reminder
        case "home_care": self = .homeCare
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveBookingRecordedKind(rawValue: raw)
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
