// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceInput.schema.json

import Foundation

/// The input to the packing_guidance task: one item (or small group) from the household's own inventory, the room it's in, who is packing it, and the move's date window, so the guidance is specific to this item rather than generic tips.
public struct PackingGuidanceInput: Codable, Hashable, Sendable {
    /// The item (or small group of identical items) to give packing guidance for.
    public let item: PackingGuidanceItem
    /// The kind of room this item is in.
    public let roomKind: RoomKind
    /// Whether the moving company's crew packs this item, or the household packs it themselves. Guidance differs: a household-packed item gets techniques and materials, a mover-packed item mainly gets hazard and access warnings. ("self" is a reserved Swift keyword and cannot be a generated enum case, so this uses "household" instead.)
    public let whoPacks: PackingGuidanceInputWhoPacks
    /// The move's own date window, when one has been set. Null before a move date is chosen.
    public let moveDateWindow: DateWindow?

    public init(item: PackingGuidanceItem, roomKind: RoomKind, whoPacks: PackingGuidanceInputWhoPacks, moveDateWindow: DateWindow?) {
        self.item = item
        self.roomKind = roomKind
        self.whoPacks = whoPacks
        self.moveDateWindow = moveDateWindow
    }

    private enum CodingKeys: String, CodingKey {
        case item
        case roomKind
        case whoPacks
        case moveDateWindow
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.item = try container.decode(PackingGuidanceItem.self, forKey: .item)
        self.roomKind = try container.decode(RoomKind.self, forKey: .roomKind)
        self.whoPacks = try container.decode(PackingGuidanceInputWhoPacks.self, forKey: .whoPacks)
        self.moveDateWindow = try container.decodeIfPresent(DateWindow.self, forKey: .moveDateWindow)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(item, forKey: .item)
        try container.encode(roomKind, forKey: .roomKind)
        try container.encode(whoPacks, forKey: .whoPacks)
        try container.encode(moveDateWindow, forKey: .moveDateWindow)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.item
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/item")
            }
        }
        do {
            let v0 = self.roomKind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/roomKind")
            }
        }
        do {
            let v0 = self.whoPacks
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/whoPacks")
            }
        }
        if let v0 = self.moveDateWindow {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/moveDateWindow")
            }
        }
    }
}
