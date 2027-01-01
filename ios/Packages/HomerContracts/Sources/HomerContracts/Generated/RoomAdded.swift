// GENERATED FILE - do not edit.
// Source: schemas/events/RoomAdded.schema.json

import Foundation

/// A room was added to a home, so its captures (and later its inventory) have somewhere to belong. Rooms belong to the household stream, like homes (docs/architecture/domain-model.md Streams).
public struct RoomAdded: Codable, Hashable, Sendable {
    /// Discriminator; always "room.added".
    public let type: String
    /// The id of the home this room belongs to.
    public let homeId: UUID
    /// The id of the room that was added.
    public let roomId: UUID
    /// A display name for the room, chosen by the user (for example "Primary bedroom").
    public let name: String
    /// What kind of room this is, chosen when the room is added.
    public let kind: RoomKind

    public init(type: String, homeId: UUID, roomId: UUID, name: String, kind: RoomKind) {
        self.type = type
        self.homeId = homeId
        self.roomId = roomId
        self.name = name
        self.kind = kind
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case homeId
        case roomId
        case name
        case kind
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let homeIdString = try container.decode(String.self, forKey: .homeId)
        guard let homeIdValue = UUID(uuidString: homeIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .homeId, in: container, debugDescription: "Invalid UUID string for homeId")
        }
        self.homeId = homeIdValue
        let roomIdString = try container.decode(String.self, forKey: .roomId)
        guard let roomIdValue = UUID(uuidString: roomIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .roomId, in: container, debugDescription: "Invalid UUID string for roomId")
        }
        self.roomId = roomIdValue
        self.name = try container.decode(String.self, forKey: .name)
        self.kind = try container.decode(RoomKind.self, forKey: .kind)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(homeId.uuidString.lowercased(), forKey: .homeId)
        try container.encode(roomId.uuidString.lowercased(), forKey: .roomId)
        try container.encode(name, forKey: .name)
        try container.encode(kind, forKey: .kind)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.name
            if v0.count < 1 {
                throw ValidationError(pointer: "/name", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/name", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
    }
}
