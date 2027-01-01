// GENERATED FILE - do not edit.
// Source: schemas/events/MoveStageChanged.schema.json

import Foundation

/// User changes the active stage. The pickup manifest stays independent of later inventory edits.
public struct MoveStageChanged: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Current phase.
    public let stage: MoveStageChangedStage
    /// Inventory expected at pickup, empty on other transitions.
    public let itemIds: [UUID]
    /// Box IDs expected at pickup, empty on other transitions.
    public let boxIds: [UUID]

    public init(type: String, moveId: UUID, stage: MoveStageChangedStage, itemIds: [UUID], boxIds: [UUID]) {
        self.type = type
        self.moveId = moveId
        self.stage = stage
        self.itemIds = itemIds
        self.boxIds = boxIds
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case stage
        case itemIds
        case boxIds
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
        self.stage = try container.decode(MoveStageChangedStage.self, forKey: .stage)
        self.itemIds = try container.decode([UUID].self, forKey: .itemIds)
        self.boxIds = try container.decode([UUID].self, forKey: .boxIds)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
        try container.encode(stage, forKey: .stage)
        try container.encode(itemIds.map { value0 in value0.uuidString.lowercased() }, forKey: .itemIds)
        try container.encode(boxIds.map { value0 in value0.uuidString.lowercased() }, forKey: .boxIds)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.stage
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/stage")
            }
        }
        do {
            let v0 = self.itemIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/itemIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/itemIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
        do {
            let v0 = self.boxIds
            if v0.count > 3000 {
                throw ValidationError(pointer: "/boxIds", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/boxIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
    }
}
