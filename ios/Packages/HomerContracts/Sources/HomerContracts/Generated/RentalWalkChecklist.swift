// GENERATED FILE - do not edit.
// Source: schemas/common/RentalWalk.schema.json

import Foundation

/// State of the original move-in condition checklist, as reported.
public enum RentalWalkChecklist: Codable, Hashable, Sendable {
    case unsure
    case signed
    case incomplete
    case missing
    case lost
    case unrecognized(String)

    public static let allKnown: [RentalWalkChecklist] = [.unsure, .signed, .incomplete, .missing, .lost]

    public var rawValue: String {
        switch self {
        case .unsure: return "unsure"
        case .signed: return "signed"
        case .incomplete: return "incomplete"
        case .missing: return "missing"
        case .lost: return "lost"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "unsure": self = .unsure
        case "signed": self = .signed
        case "incomplete": self = .incomplete
        case "missing": self = .missing
        case "lost": self = .lost
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = RentalWalkChecklist(rawValue: raw)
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
