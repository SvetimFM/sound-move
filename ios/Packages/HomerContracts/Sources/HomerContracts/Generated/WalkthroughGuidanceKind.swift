// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuidanceKind.schema.json

import Foundation

/// The kind of thing a walkthrough_step `guide` action is asking the user to do: zoom in on something, open a closed container, look inside/under/behind something, step back for a wider view, pan the camera, improve lighting, hold still, or something else described only in words. Shared between WalkthroughGuidanceRecord (the session's history of prompts already given) and the `guide` action itself, so a prompt and its outcome always speak the same vocabulary.
public enum WalkthroughGuidanceKind: Codable, Hashable, Sendable {
    case zoomIn
    case open
    case lookInside
    case lookUnder
    case lookBehind
    case stepBack
    case pan
    case betterLight
    case holdStill
    case other
    case unrecognized(String)

    public static let allKnown: [WalkthroughGuidanceKind] = [.zoomIn, .open, .lookInside, .lookUnder, .lookBehind, .stepBack, .pan, .betterLight, .holdStill, .other]

    public var rawValue: String {
        switch self {
        case .zoomIn: return "zoom_in"
        case .open: return "open"
        case .lookInside: return "look_inside"
        case .lookUnder: return "look_under"
        case .lookBehind: return "look_behind"
        case .stepBack: return "step_back"
        case .pan: return "pan"
        case .betterLight: return "better_light"
        case .holdStill: return "hold_still"
        case .other: return "other"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "zoom_in": self = .zoomIn
        case "open": self = .open
        case "look_inside": self = .lookInside
        case "look_under": self = .lookUnder
        case "look_behind": self = .lookBehind
        case "step_back": self = .stepBack
        case "pan": self = .pan
        case "better_light": self = .betterLight
        case "hold_still": self = .holdStill
        case "other": self = .other
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WalkthroughGuidanceKind(rawValue: raw)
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
