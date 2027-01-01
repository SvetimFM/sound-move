// GENERATED FILE - do not edit.
// Source: schemas/events/ItemDispositionSet.schema.json

import Foundation

/// The user set (or changed) what will happen to an item for this move - move, sell, donate, storage or discard (docs/briefs/phase-2b-make-everything-fit.md "Make everything fit"). On the item's own stream, like `item.corrected`; items carry no moveId (docs/architecture/domain-model.md Streams: items outlive the move that recorded them), so this reflects the item's current disposition rather than one move's historical record of it. The default, before this event is ever written, is `undecided` (docs/glossary.md), which counts as `move` for every total.
public struct ItemDispositionSet: Codable, Hashable, Sendable {
    /// Discriminator; always "item.disposition_set".
    public let type: String
    /// The id of the item whose disposition was set.
    public let itemId: UUID
    /// What will happen to this item.
    public let disposition: ItemDisposition

    public init(type: String, itemId: UUID, disposition: ItemDisposition) {
        self.type = type
        self.itemId = itemId
        self.disposition = disposition
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case itemId
        case disposition
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.disposition = try container.decode(ItemDisposition.self, forKey: .disposition)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(disposition, forKey: .disposition)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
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
