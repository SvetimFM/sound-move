// GENERATED FILE - do not edit.
// Source: schemas/common/CrewBill.schema.json

import Foundation

/// How the written terms record time.
public enum CrewBillRecording: Codable, Hashable, Sendable {
    case unknown
    case minute
    case nearest
    case up
    case unrecognized(String)

    public static let allKnown: [CrewBillRecording] = [.unknown, .minute, .nearest, .up]

    public var rawValue: String {
        switch self {
        case .unknown: return "unknown"
        case .minute: return "minute"
        case .nearest: return "nearest"
        case .up: return "up"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unknown": self = .unknown
        case "minute": self = .minute
        case "nearest": self = .nearest
        case "up": self = .up
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CrewBillRecording(rawValue: raw)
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
