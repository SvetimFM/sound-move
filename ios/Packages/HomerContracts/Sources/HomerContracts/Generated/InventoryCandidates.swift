// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryCandidates.schema.json

import Foundation

/// The output of the inventory_from_capture task: candidate inventory items identified from a room's photos, with plausibility checks run afterward by code. Count groups of identical items (books, boxes) as one item with a quantity, rather than one entry per item. Never guess a brand or model name you cannot actually read in a photo.
public struct InventoryCandidates: Codable, Hashable, Sendable {
    /// The candidate items identified across all of the room's photos.
    public let items: [InventoryCandidateItem]
    /// A short free-text note about the room overall (for example clutter level, visible damage, or anything that made the photos hard to assess). Null when there is nothing notable to add.
    public let roomNotes: String?

    public init(items: [InventoryCandidateItem], roomNotes: String?) {
        self.items = items
        self.roomNotes = roomNotes
    }

    private enum CodingKeys: String, CodingKey {
        case items
        case roomNotes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.items = try container.decode([InventoryCandidateItem].self, forKey: .items)
        self.roomNotes = try container.decodeIfPresent(String.self, forKey: .roomNotes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(items, forKey: .items)
        try container.encode(roomNotes, forKey: .roomNotes)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.items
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
        if let v0 = self.roomNotes {
            if v0.count > 1000 {
                throw ValidationError(pointer: "/roomNotes", keyword: "maxLength", message: "expected at most 1000 character(s), got \(v0.count)")
            }
        }
    }
}
