// GENERATED FILE - do not edit.
// Source: schemas/ai/PlanPackingInput.schema.json

import Foundation

/// Who is doing the packing for this move - changes how cautious the plan's notes should be (a mover crew needs less hand-holding than someone packing for the first time).
public enum PlanPackingInputWhoPacks: Codable, Hashable, Sendable {
    case mover
    case household
    case mixed
    case unrecognized(String)

    public static let allKnown: [PlanPackingInputWhoPacks] = [.mover, .household, .mixed]

    public var rawValue: String {
        switch self {
        case .mover: return "mover"
        case .household: return "household"
        case .mixed: return "mixed"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "mover": self = .mover
        case "household": self = .household
        case "mixed": self = .mixed
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = PlanPackingInputWhoPacks(rawValue: raw)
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
