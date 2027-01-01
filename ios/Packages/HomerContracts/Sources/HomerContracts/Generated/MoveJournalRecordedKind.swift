// GENERATED FILE - do not edit.
// Source: schemas/events/MoveJournalRecorded.schema.json

import Foundation

/// Type of milestone.
public enum MoveJournalRecordedKind: Codable, Hashable, Sendable {
    case crew
    case paperwork
    case loadingStarted
    case loadingFinished
    case promise
    case correspondence
    case note
    case unrecognized(String)

    public static let allKnown: [MoveJournalRecordedKind] = [.crew, .paperwork, .loadingStarted, .loadingFinished, .promise, .correspondence, .note]

    public var rawValue: String {
        switch self {
        case .crew: return "crew"
        case .paperwork: return "paperwork"
        case .loadingStarted: return "loading_started"
        case .loadingFinished: return "loading_finished"
        case .promise: return "promise"
        case .correspondence: return "correspondence"
        case .note: return "note"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "crew": self = .crew
        case "paperwork": self = .paperwork
        case "loading_started": self = .loadingStarted
        case "loading_finished": self = .loadingFinished
        case "promise": self = .promise
        case "correspondence": self = .correspondence
        case "note": self = .note
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = MoveJournalRecordedKind(rawValue: raw)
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
