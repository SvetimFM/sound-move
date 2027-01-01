// GENERATED FILE - do not edit.
// Source: schemas/events/MoveTaskChanged.schema.json

import Foundation

/// A reversible checklist action for a stable task key.
public struct MoveTaskChanged: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Stable task key independent of display order or wording.
    public let key: String
    /// Whether the task is checked.
    public let done: Bool

    public init(type: String, moveId: UUID, key: String, done: Bool) {
        self.type = type
        self.moveId = moveId
        self.key = key
        self.done = done
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case key
        case done
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.key = try container.decode(String.self, forKey: .key)
        self.done = try container.decode(Bool.self, forKey: .done)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(key, forKey: .key)
        try container.encode(done, forKey: .done)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.key
            if v0.count < 1 {
                throw ValidationError(pointer: "/key", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 128 {
                throw ValidationError(pointer: "/key", keyword: "maxLength", message: "expected at most 128 character(s), got \(v0.count)")
            }
        }
    }
}
