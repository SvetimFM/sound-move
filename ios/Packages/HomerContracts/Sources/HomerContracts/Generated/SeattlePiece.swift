// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePiece.schema.json

import Foundation

/// One independently identified physical piece. A box description does not imply its contents were delivered.
public struct SeattlePiece: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// The box's short human number, shown on its label as "Box 14".
    public let number: Int
    /// One loose item or a description of one box.
    public let label: String
    /// Room name supplied by the person moving.
    public let room: String
    /// How to identify this line during the move.
    public let type: SeattlePieceType
    /// Handle with care.
    public let fragile: Bool
    /// The user marked the piece as packed.
    public let packed: Bool
    /// Only items marked move travel with this shipment.
    public let disposition: SeattlePieceDisposition

    public init(id: UUID, occurredAt: Date, number: Int, label: String, room: String, type: SeattlePieceType, fragile: Bool, packed: Bool, disposition: SeattlePieceDisposition) {
        self.id = id
        self.occurredAt = occurredAt
        self.number = number
        self.label = label
        self.room = room
        self.type = type
        self.fragile = fragile
        self.packed = packed
        self.disposition = disposition
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case number
        case label
        case room
        case type
        case fragile
        case packed
        case disposition
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.number = try container.decode(Int.self, forKey: .number)
        self.label = try container.decode(String.self, forKey: .label)
        self.room = try container.decode(String.self, forKey: .room)
        self.type = try container.decode(SeattlePieceType.self, forKey: .type)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.packed = try container.decode(Bool.self, forKey: .packed)
        self.disposition = try container.decode(SeattlePieceDisposition.self, forKey: .disposition)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(number, forKey: .number)
        try container.encode(label, forKey: .label)
        try container.encode(room, forKey: .room)
        try container.encode(type, forKey: .type)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(packed, forKey: .packed)
        try container.encode(disposition, forKey: .disposition)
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
        do {
            let v0 = self.label
            if v0.count < 1 {
                throw ValidationError(pointer: "/label", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/label", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.room
            if v0.count < 1 {
                throw ValidationError(pointer: "/room", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 60 {
                throw ValidationError(pointer: "/room", keyword: "maxLength", message: "expected at most 60 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.type
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/type")
            }
        }
        do {
            let v0 = self.disposition
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/disposition")
            }
        }
    }
}
