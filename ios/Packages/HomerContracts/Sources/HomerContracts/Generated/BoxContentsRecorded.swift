// GENERATED FILE - do not edit.
// Source: schemas/events/BoxContentsRecorded.schema.json

import Foundation

/// Records the exact inventory lines and an optional photo on an existing box after human review. Summary and fragility edits use the existing box.corrected events in the same transaction.
public struct BoxContentsRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The existing box.
    public let boxId: UUID
    /// Complete, distinct list of inventory lines the user confirmed.
    public let itemIds: [UUID]
    /// A separately retained photo of the contents, if any.
    public let captureId: UUID?

    public init(type: String, boxId: UUID, itemIds: [UUID], captureId: UUID?) {
        self.type = type
        self.boxId = boxId
        self.itemIds = itemIds
        self.captureId = captureId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case boxId
        case itemIds
        case captureId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let boxIdString = try container.decode(String.self, forKey: .boxId)
        guard let boxIdValue = UUID(uuidString: boxIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .boxId, in: container, debugDescription: "Invalid UUID string for boxId")
        }
        self.boxId = boxIdValue
        self.itemIds = try container.decode([UUID].self, forKey: .itemIds)
        if let captureIdString = try container.decodeIfPresent(String.self, forKey: .captureId) {
            guard let captureIdValue = UUID(uuidString: captureIdString) else {
                throw DecodingError.dataCorruptedError(forKey: .captureId, in: container, debugDescription: "Invalid UUID string for captureId")
            }
            self.captureId = captureIdValue
        } else {
            self.captureId = nil
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(boxId.uuidString.lowercased(), forKey: .boxId)
        try container.encode(itemIds.map { value0 in value0.uuidString.lowercased() }, forKey: .itemIds)
        try container.encode(captureId?.uuidString.lowercased(), forKey: .captureId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.itemIds
            if v0.count > 500 {
                throw ValidationError(pointer: "/itemIds", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/itemIds", keyword: "uniqueItems", message: "items must be unique")
            }
        }
    }
}
