// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePlacement.schema.json

import Foundation

/// New room and optional care date for a received loose piece.
public struct SeattlePlacement: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Loose piece in the enclosed move.
    public let itemId: UUID
    /// Room in the new home.
    public let room: String
    /// Optional home care date.
    public let careOn: CalendarDate?

    public init(id: UUID, occurredAt: Date, itemId: UUID, room: String, careOn: CalendarDate?) {
        self.id = id
        self.occurredAt = occurredAt
        self.itemId = itemId
        self.room = room
        self.careOn = careOn
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case itemId
        case room
        case careOn
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.room = try container.decode(String.self, forKey: .room)
        self.careOn = try container.decodeIfPresent(CalendarDate.self, forKey: .careOn)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(room, forKey: .room)
        try container.encode(careOn, forKey: .careOn)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.room
            if v0.count < 1 {
                throw ValidationError(pointer: "/room", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 80 {
                throw ValidationError(pointer: "/room", keyword: "maxLength", message: "expected at most 80 character(s), got \(v0.count)")
            }
        }
    }
}
