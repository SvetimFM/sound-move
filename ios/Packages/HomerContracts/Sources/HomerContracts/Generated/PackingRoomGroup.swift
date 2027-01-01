// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingRoomGroup.schema.json

import Foundation

/// One room's moving inventory, as sent to plan_packing. A PlanBoxAction's `roomIndex` refers to this group's 0-based position in PlanPackingInput.rooms, the same way InventoryCandidateItem.seenInImageIndex refers to a position in InventoryFromCaptureInput.images.
public struct PackingRoomGroup: Codable, Hashable, Sendable {
    /// What kind of room this is.
    public let roomKind: RoomKind
    /// The room's own name in the household (for example "Guest bedroom"), so a box's packing notes can refer to it naturally.
    public let roomName: String
    /// This room's moving inventory - items with disposition `move` or `undecided` only (docs/glossary.md Manifest). May be empty for a room with nothing left to pack.
    public let items: [PackingInventoryItem]

    public init(roomKind: RoomKind, roomName: String, items: [PackingInventoryItem]) {
        self.roomKind = roomKind
        self.roomName = roomName
        self.items = items
    }

    private enum CodingKeys: String, CodingKey {
        case roomKind
        case roomName
        case items
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.roomKind = try container.decode(RoomKind.self, forKey: .roomKind)
        self.roomName = try container.decode(String.self, forKey: .roomName)
        self.items = try container.decode([PackingInventoryItem].self, forKey: .items)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(roomKind, forKey: .roomKind)
        try container.encode(roomName, forKey: .roomName)
        try container.encode(items, forKey: .items)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.roomKind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/roomKind")
            }
        }
        do {
            let v0 = self.roomName
            if v0.count < 1 {
                throw ValidationError(pointer: "/roomName", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/roomName", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.items
            if v0.count > 500 {
                throw ValidationError(pointer: "/items", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/items" + "/\(i1)")
                    }
                }
            }
        }
    }
}
