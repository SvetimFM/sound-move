// GENERATED FILE - do not edit.
// Source: schemas/events/DocumentReceived.schema.json

import Foundation

/// How this document reached the app.
public enum DocumentReceivedChannel: Codable, Hashable, Sendable {
    case shareSheet
    case fileImport
    case paperCopy
    case unrecognized(String)

    public static let allKnown: [DocumentReceivedChannel] = [.shareSheet, .fileImport, .paperCopy]

    public var rawValue: String {
        switch self {
        case .shareSheet: return "share_sheet"
        case .fileImport: return "file_import"
        case .paperCopy: return "paper_copy"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "share_sheet": self = .shareSheet
        case "file_import": self = .fileImport
        case "paper_copy": self = .paperCopy
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = DocumentReceivedChannel(rawValue: raw)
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
