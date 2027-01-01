// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadUpdate.schema.json

import Foundation

/// What the resident says happened.
public enum MoverLeadUpdateKind: Codable, Hashable, Sendable {
    case called
    case requested
    case survey
    case awaiting
    case replied
    case declined
    case unavailable
    case reopen
    case unrecognized(String)

    public static let allKnown: [MoverLeadUpdateKind] = [.called, .requested, .survey, .awaiting, .replied, .declined, .unavailable, .reopen]

    public var rawValue: String {
        switch self {
        case .called: return "called"
        case .requested: return "requested"
        case .survey: return "survey"
        case .awaiting: return "awaiting"
        case .replied: return "replied"
        case .declined: return "declined"
        case .unavailable: return "unavailable"
        case .reopen: return "reopen"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "called": self = .called
        case "requested": self = .requested
        case "survey": self = .survey
        case "awaiting": self = .awaiting
        case "replied": self = .replied
        case "declined": self = .declined
        case "unavailable": self = .unavailable
        case "reopen": self = .reopen
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverLeadUpdateKind(rawValue: raw)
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
