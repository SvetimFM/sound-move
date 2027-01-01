// GENERATED FILE - do not edit.
// Source: schemas/events/MoveErased.schema.json

import Foundation

/// Content-free removal of one move and its exclusive home records. The move stream retains only identifiers to reject late events. See docs/architecture/move-removal.md.
public struct MoveErased: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Private home identity used as the origin of this move.
    public let originHomeId: UUID
    /// Separate private home identity used as the destination of this move.
    public let destinationHomeId: UUID

    public init(type: String, moveId: UUID, originHomeId: UUID, destinationHomeId: UUID) {
        self.type = type
        self.moveId = moveId
        self.originHomeId = originHomeId
        self.destinationHomeId = destinationHomeId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case originHomeId
        case destinationHomeId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        let originHomeIdString = try container.decode(String.self, forKey: .originHomeId)
        guard let originHomeIdValue = UUID(uuidString: originHomeIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .originHomeId, in: container, debugDescription: "Invalid UUID string for originHomeId")
        }
        self.originHomeId = originHomeIdValue
        let destinationHomeIdString = try container.decode(String.self, forKey: .destinationHomeId)
        guard let destinationHomeIdValue = UUID(uuidString: destinationHomeIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .destinationHomeId, in: container, debugDescription: "Invalid UUID string for destinationHomeId")
        }
        self.destinationHomeId = destinationHomeIdValue
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(originHomeId.uuidString.lowercased(), forKey: .originHomeId)
        try container.encode(destinationHomeId.uuidString.lowercased(), forKey: .destinationHomeId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
    }
}
