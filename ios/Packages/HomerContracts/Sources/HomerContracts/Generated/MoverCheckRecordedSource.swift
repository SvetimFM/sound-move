// GENERATED FILE - do not edit.
// Source: schemas/events/MoverCheckRecorded.schema.json

import Foundation

/// Registry chosen for this route.
public enum MoverCheckRecordedSource: Codable, Hashable, Sendable {
    case waUtc
    case fmcsa
    case other
    case unrecognized(String)

    public static let allKnown: [MoverCheckRecordedSource] = [.waUtc, .fmcsa, .other]

    public var rawValue: String {
        switch self {
        case .waUtc: return "wa_utc"
        case .fmcsa: return "fmcsa"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "wa_utc": self = .waUtc
        case "fmcsa": self = .fmcsa
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoverCheckRecordedSource(rawValue: raw)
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
