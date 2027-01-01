// GENERATED FILE - do not edit.
// Source: schemas/events/MoveHomeServiceRecorded.schema.json

import Foundation

/// What the household reports as completed work.
public enum MoveHomeServiceRecordedKind: Codable, Hashable, Sendable {
    case maintenance
    case repair
    case inspection
    case installation
    case warranty
    case unrecognized(String)

    public static let allKnown: [MoveHomeServiceRecordedKind] = [.maintenance, .repair, .inspection, .installation, .warranty]

    public var rawValue: String {
        switch self {
        case .maintenance: return "maintenance"
        case .repair: return "repair"
        case .inspection: return "inspection"
        case .installation: return "installation"
        case .warranty: return "warranty"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "maintenance": self = .maintenance
        case "repair": self = .repair
        case "inspection": self = .inspection
        case "installation": self = .installation
        case "warranty": self = .warranty
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveHomeServiceRecordedKind(rawValue: raw)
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
