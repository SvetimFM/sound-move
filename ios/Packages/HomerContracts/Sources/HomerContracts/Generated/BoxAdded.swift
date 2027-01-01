// GENERATED FILE - do not edit.
// Source: schemas/events/BoxAdded.schema.json

import Foundation

/// A labeled moving box was created (docs/briefs/phase-2d-diy-and-container-moves.md, part 2d-2 "Boxes as subjects"). Boxes get their own stream, keyed by boxId, like items and captures (docs/architecture/domain-model.md Streams) - a box can be deleted (subject.deleted) without touching any other event. Always actor `user`: a box is created directly, by hand or from a printed label, never proposed by a model.
public struct BoxAdded: Codable, Hashable, Sendable {
    /// Discriminator; always "box.added".
    public let type: String
    /// The id of the box that was added, and of its own event stream - this is the only content a printed label's QR code ever encodes.
    public let boxId: UUID
    /// The box's short human number, shown on its label as "Box 14".
    public let number: Int
    /// The home this box belongs to.
    public let homeId: UUID
    /// The room this box is labeled for - by moving-day convention, the room it will be unpacked into, which is also where it's packed from for most DIY moves.
    public let roomId: UUID
    /// A short, human-written description of what's inside ("Books, picture frames"). Null when not yet described.
    public let contentsSummary: String?
    /// True when this box should be flagged for careful handling.
    public let fragile: Bool
    /// Ids of any capture (photo) taken of this box's contents. Empty when none.
    public let captureIds: [UUID]
    /// Ids of household items known to be packed in this box. Empty when not yet known.
    public let itemIds: [UUID]

    public init(type: String, boxId: UUID, number: Int, homeId: UUID, roomId: UUID, contentsSummary: String?, fragile: Bool, captureIds: [UUID], itemIds: [UUID]) {
        self.type = type
        self.boxId = boxId
        self.number = number
        self.homeId = homeId
        self.roomId = roomId
        self.contentsSummary = contentsSummary
        self.fragile = fragile
        self.captureIds = captureIds
        self.itemIds = itemIds
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case boxId
        case number
        case homeId
        case roomId
        case contentsSummary
        case fragile
        case captureIds
        case itemIds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let boxIdString = try container.decode(String.self, forKey: .boxId)
        guard let boxIdValue = UUID(uuidString: boxIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .boxId, in: container, debugDescription: "Invalid UUID string for boxId")
        }
        self.boxId = boxIdValue
        self.number = try container.decode(Int.self, forKey: .number)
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
        self.contentsSummary = try container.decodeIfPresent(String.self, forKey: .contentsSummary)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.captureIds = try container.decode([UUID].self, forKey: .captureIds)
        self.itemIds = try container.decode([UUID].self, forKey: .itemIds)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(boxId.uuidString.lowercased(), forKey: .boxId)
        try container.encode(number, forKey: .number)
        try container.encode(homeId.uuidString.lowercased(), forKey: .homeId)
        try container.encode(roomId.uuidString.lowercased(), forKey: .roomId)
        try container.encode(contentsSummary, forKey: .contentsSummary)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(captureIds.map { value0 in value0.uuidString.lowercased() }, forKey: .captureIds)
        try container.encode(itemIds.map { value0 in value0.uuidString.lowercased() }, forKey: .itemIds)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.number
            if v0 < 1 {
                throw ValidationError(pointer: "/number", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 9999 {
                throw ValidationError(pointer: "/number", keyword: "maximum", message: "must be <= 9999, got \(v0)")
            }
        }
        if let v0 = self.contentsSummary {
            if v0.count > 500 {
                throw ValidationError(pointer: "/contentsSummary", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.captureIds
            if v0.count > 10 {
                throw ValidationError(pointer: "/captureIds", keyword: "maxItems", message: "expected at most 10 item(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.itemIds
            if v0.count > 500 {
                throw ValidationError(pointer: "/itemIds", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
        }
    }
}
