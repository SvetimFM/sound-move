// GENERATED FILE - do not edit.
// Source: schemas/common/CaptureIntent.schema.json

import Foundation

/// How the household wants to capture what they're moving, chosen on the "What are we moving?" screen. `scan_home` walks through rooms with the camera/RoomPlan, `have_inventory` means they'll bring an existing list, and `quick_estimate` skips capture for a fast, rough estimate.
public enum CaptureIntent: Codable, Hashable, Sendable {
    case scanHome
    case haveInventory
    case quickEstimate
    case unrecognized(String)

    public static let allKnown: [CaptureIntent] = [.scanHome, .haveInventory, .quickEstimate]

    public var rawValue: String {
        switch self {
        case .scanHome: return "scan_home"
        case .haveInventory: return "have_inventory"
        case .quickEstimate: return "quick_estimate"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "scan_home": self = .scanHome
        case "have_inventory": self = .haveInventory
        case "quick_estimate": self = .quickEstimate
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CaptureIntent(rawValue: raw)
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
