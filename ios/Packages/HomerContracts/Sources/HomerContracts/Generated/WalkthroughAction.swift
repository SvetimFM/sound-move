// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughAction.schema.json

import Foundation

/// The discriminated union of everything a walkthrough_step response can do this step, keyed on `type`: propose an item, guide the user to look somewhere, ask a question, leave a note for itself, or report room coverage. New action types may be added later; an older app ignores a type it does not recognize.
public enum WalkthroughAction: Codable, Hashable, Sendable {
    case walkthroughProposeItemAction(WalkthroughProposeItemAction)
    case walkthroughGuideAction(WalkthroughGuideAction)
    case walkthroughAskUserAction(WalkthroughAskUserAction)
    case walkthroughNoteAction(WalkthroughNoteAction)
    case walkthroughRoomStatusAction(WalkthroughRoomStatusAction)
    case unrecognized(type: String, raw: JSONValue)

    private enum DiscriminatorKey: String, CodingKey {
        case type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DiscriminatorKey.self)
        let discriminatorValue = try container.decode(String.self, forKey: .type)
        switch discriminatorValue {
        case "propose_item":
            self = .walkthroughProposeItemAction(try WalkthroughProposeItemAction(from: decoder))
        case "guide":
            self = .walkthroughGuideAction(try WalkthroughGuideAction(from: decoder))
        case "ask_user":
            self = .walkthroughAskUserAction(try WalkthroughAskUserAction(from: decoder))
        case "note":
            self = .walkthroughNoteAction(try WalkthroughNoteAction(from: decoder))
        case "room_status":
            self = .walkthroughRoomStatusAction(try WalkthroughRoomStatusAction(from: decoder))
        default:
            let raw = try JSONValue(from: decoder)
            self = .unrecognized(type: discriminatorValue, raw: raw)
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .walkthroughProposeItemAction(let value): try value.encode(to: encoder)
        case .walkthroughGuideAction(let value): try value.encode(to: encoder)
        case .walkthroughAskUserAction(let value): try value.encode(to: encoder)
        case .walkthroughNoteAction(let value): try value.encode(to: encoder)
        case .walkthroughRoomStatusAction(let value): try value.encode(to: encoder)
        case .unrecognized(_, let raw): try raw.encode(to: encoder)
        }
    }

    /// Recurses into the active member's own `validate()`, without prefixing its pointer:
    /// a member's fields sit at the same JSON level as the union itself (there is no
    /// wrapper key for the case name). An unrecognized member is always invalid to write,
    /// even though decoding it succeeds (schemas/README.md "Validation in each language").
    public func validate() throws {
        switch self {
        case .walkthroughProposeItemAction(let value): try value.validate()
        case .walkthroughGuideAction(let value): try value.validate()
        case .walkthroughAskUserAction(let value): try value.validate()
        case .walkthroughNoteAction(let value): try value.validate()
        case .walkthroughRoomStatusAction(let value): try value.validate()
        case .unrecognized(let type, _):
            throw ValidationError(pointer: "", keyword: "discriminator", message: "unrecognized discriminator value \(type)")
        }
    }
}
