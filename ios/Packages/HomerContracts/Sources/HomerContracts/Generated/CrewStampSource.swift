// GENERATED FILE - do not edit.
// Source: schemas/common/CrewStamp.schema.json

import Foundation

/// Device clock, entered by hand or a correction to an earlier record.
public enum CrewStampSource: Codable, Hashable, Sendable {
    case clock
    case entered
    case corrected
    case unrecognized(String)

    public static let allKnown: [CrewStampSource] = [.clock, .entered, .corrected]

    public var rawValue: String {
        switch self {
        case .clock: return "clock"
        case .entered: return "entered"
        case .corrected: return "corrected"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "clock": self = .clock
        case "entered": self = .entered
        case "corrected": self = .corrected
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CrewStampSource(rawValue: raw)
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
