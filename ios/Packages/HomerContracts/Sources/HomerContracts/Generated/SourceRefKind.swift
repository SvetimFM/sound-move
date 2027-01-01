// GENERATED FILE - do not edit.
// Source: schemas/common/SourceRef.schema.json

import Foundation

/// The category of source. `document` is an uploaded or forwarded file, `capture` is a photo, video frame or RoomPlan scan, `user_input` is something a member typed or chose, `external_api` is data fetched from a third-party service (for example FMCSA), and `derived` is a fact computed from other already-committed facts.
public enum SourceRefKind: Codable, Hashable, Sendable {
    case document
    case capture
    case userInput
    case externalApi
    case derived
    case unrecognized(String)

    public static let allKnown: [SourceRefKind] = [.document, .capture, .userInput, .externalApi, .derived]

    public var rawValue: String {
        switch self {
        case .document: return "document"
        case .capture: return "capture"
        case .userInput: return "user_input"
        case .externalApi: return "external_api"
        case .derived: return "derived"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "document": self = .document
        case "capture": self = .capture
        case "user_input": self = .userInput
        case "external_api": self = .externalApi
        case "derived": self = .derived
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = SourceRefKind(rawValue: raw)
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
