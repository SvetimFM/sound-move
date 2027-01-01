// GENERATED FILE - do not edit.
// Source: schemas/common/CrewStamp.schema.json

import Foundation

/// What began at this minute. End closes the preceding interval.
public enum CrewStampActivity: Codable, Hashable, Sendable {
    case work
    case drive
    case pause
    case wait
    case unseen
    case end
    case unrecognized(String)

    public static let allKnown: [CrewStampActivity] = [.work, .drive, .pause, .wait, .unseen, .end]

    public var rawValue: String {
        switch self {
        case .work: return "work"
        case .drive: return "drive"
        case .pause: return "pause"
        case .wait: return "wait"
        case .unseen: return "unseen"
        case .end: return "end"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "work": self = .work
        case "drive": self = .drive
        case "pause": self = .pause
        case "wait": self = .wait
        case "unseen": self = .unseen
        case "end": self = .end
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CrewStampActivity(rawValue: raw)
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
