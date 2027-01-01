// GENERATED FILE - do not edit.
// Source: schemas/common/BoxCustodyPoint.schema.json

import Foundation

/// Where a labeled box is in the move's physical custody chain: packed and sealed, loaded onto the truck or into the container, unloaded at the destination, delivered to its final room, or opened by the household. Distinct from CustodyPoint (a capture's or observation's place in the move's timeline - survey, pickup, in_transit, delivery, post_move): this is a scan-driven, per-box record, recorded one tap at a time as a box moves through custody (docs/briefs/phase-2d-diy-and-container-moves.md). The hash-chained custody log itself arrives in Phase 4 (the flight recorder); box.custody_recorded is designed to feed it.
public enum BoxCustodyPoint: Codable, Hashable, Sendable {
    case packed
    case loaded
    case unloaded
    case delivered
    case opened
    case unrecognized(String)

    public static let allKnown: [BoxCustodyPoint] = [.packed, .loaded, .unloaded, .delivered, .opened]

    public var rawValue: String {
        switch self {
        case .packed: return "packed"
        case .loaded: return "loaded"
        case .unloaded: return "unloaded"
        case .delivered: return "delivered"
        case .opened: return "opened"
        case .unrecognized(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue {
        case "packed": self = .packed
        case "loaded": self = .loaded
        case "unloaded": self = .unloaded
        case "delivered": self = .delivered
        case "opened": self = .opened
        default: self = .unrecognized(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BoxCustodyPoint(rawValue: raw)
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
