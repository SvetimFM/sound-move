// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceCard.schema.json

import Foundation

/// The discriminated union of every card the packing_guidance task's response can be made of, keyed on `type`: ordered technique steps, a material to buy, a time estimate, a warning, a question for the user, or a note. New card types may be added later; an older app ignores a type it does not recognize. Delivered as cards and checklists, never chat (CLAUDE.md invariant 6).
public enum GuidanceCard: Codable, Hashable, Sendable {
    case guidanceTechniqueAction(GuidanceTechniqueAction)
    case guidanceMaterialsAction(GuidanceMaterialsAction)
    case guidanceTimeEstimateAction(GuidanceTimeEstimateAction)
    case guidanceWarningAction(GuidanceWarningAction)
    case guidanceAskUserAction(GuidanceAskUserAction)
    case guidanceNoteAction(GuidanceNoteAction)
    case unrecognized(type: String, raw: JSONValue)

    private enum DiscriminatorKey: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DiscriminatorKey.self)
        let discriminatorValue = try container.decode(String.self, forKey: .type)
        switch discriminatorValue {
        case "technique":
            self = .guidanceTechniqueAction(try GuidanceTechniqueAction(from: decoder))
        case "materials":
            self = .guidanceMaterialsAction(try GuidanceMaterialsAction(from: decoder))
        case "time_estimate":
            self = .guidanceTimeEstimateAction(try GuidanceTimeEstimateAction(from: decoder))
        case "warning":
            self = .guidanceWarningAction(try GuidanceWarningAction(from: decoder))
        case "ask_user":
            self = .guidanceAskUserAction(try GuidanceAskUserAction(from: decoder))
        case "note":
            self = .guidanceNoteAction(try GuidanceNoteAction(from: decoder))
        default:
            let raw = try JSONValue(from: decoder)
            self = .unrecognized(type: discriminatorValue, raw: raw)
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .guidanceTechniqueAction(let value): try value.encode(to: encoder)
        case .guidanceMaterialsAction(let value): try value.encode(to: encoder)
        case .guidanceTimeEstimateAction(let value): try value.encode(to: encoder)
        case .guidanceWarningAction(let value): try value.encode(to: encoder)
        case .guidanceAskUserAction(let value): try value.encode(to: encoder)
        case .guidanceNoteAction(let value): try value.encode(to: encoder)
        case .unrecognized(_, let raw): try raw.encode(to: encoder)
        }
    }

    /// Recurses into the active member's own `validate()`, without prefixing its pointer:
    /// a member's fields sit at the same JSON level as the union itself (there is no
    /// wrapper key for the case name). An unrecognized member is always invalid to write,
    /// even though decoding it succeeds (schemas/README.md "Validation in each language").
    public func validate() throws {
        switch self {
        case .guidanceTechniqueAction(let value): try value.validate()
        case .guidanceMaterialsAction(let value): try value.validate()
        case .guidanceTimeEstimateAction(let value): try value.validate()
        case .guidanceWarningAction(let value): try value.validate()
        case .guidanceAskUserAction(let value): try value.validate()
        case .guidanceNoteAction(let value): try value.validate()
        case .unrecognized(let type, _):
            throw ValidationError(pointer: "", keyword: "discriminator", message: "unrecognized discriminator value \(type)")
        }
    }
}
