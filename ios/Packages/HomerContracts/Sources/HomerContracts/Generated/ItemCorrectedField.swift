// GENERATED FILE - do not edit.
// Source: schemas/events/ItemCorrected.schema.json

import Foundation

/// Which field was corrected. Fix round 1 item 1 adds disassemblyNotes: the review screen's edit sheet lets the user edit or clear an already-confirmed item's notes, same as any other field.
public enum ItemCorrectedField: Codable, Hashable, Sendable {
    case label
    case category
    case quantity
    case disassemblyNotes
    case unrecognized(String)

    public static let allKnown: [ItemCorrectedField] = [.label, .category, .quantity, .disassemblyNotes]

    public var rawValue: String {
        switch self {
        case .label: return "label"
        case .category: return "category"
        case .quantity: return "quantity"
        case .disassemblyNotes: return "disassembly_notes"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "label": self = .label
        case "category": self = .category
        case "quantity": self = .quantity
        case "disassembly_notes": self = .disassemblyNotes
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = ItemCorrectedField(rawValue: raw)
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
