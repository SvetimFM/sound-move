// GENERATED FILE - do not edit.
// Source: schemas/events/ItemAdded.schema.json

import Foundation

/// A household item was confirmed from an inventory review (docs/briefs/phase-1c-inventory-review.md), or added by hand. Items get their own stream, keyed by itemId, and outlive the move that recorded them (docs/architecture/domain-model.md Streams: "forever, across moves") - this event never carries a moveId. Items proposed from captures are always reviewed by the user before this commits (domain-model.md "Proposals and the commit policy"), so this event's actor is always `user`, never `ai`.
public struct ItemAdded: Codable, Hashable, Sendable {
    /// Discriminator; always "item.added".
    public let type: String
    /// The id of the item that was added, and of its own event stream.
    public let itemId: UUID
    /// A short, human-readable name for the item (for example "Blue sofa" or "Moving boxes, medium").
    public let label: String
    /// The item's broad category.
    public let category: ItemCategory
    /// How many of this item this entry represents. A counted group (books, boxes) is one entry with a quantity greater than 1, not one entry per item.
    public let quantity: Int
    /// True when `quantity` is a visual estimate rather than an exact count.
    public let quantityIsEstimate: Bool
    /// The item's estimated volume, for the whole quantity.
    public let volume: VolumeRange
    /// The item's estimated weight, for the whole quantity.
    public let weight: WeightRange
    /// The item's longest single dimension, when estimable. Null when there is not enough information to estimate it.
    public let dimensionRange: DimensionRange?
    /// True when the item should be flagged for careful packing (glass, electronics, ceramics, framed art).
    public let fragile: Bool
    /// A short note when the item likely needs disassembly to move. Null when disassembly is not expected.
    public let disassemblyNotes: String?
    /// The home this item was found in at the time it was added.
    public let homeId: UUID
    /// The room this item was found in at the time it was added.
    public let roomId: UUID

    public init(type: String, itemId: UUID, label: String, category: ItemCategory, quantity: Int, quantityIsEstimate: Bool, volume: VolumeRange, weight: WeightRange, dimensionRange: DimensionRange?, fragile: Bool, disassemblyNotes: String?, homeId: UUID, roomId: UUID) {
        self.type = type
        self.itemId = itemId
        self.label = label
        self.category = category
        self.quantity = quantity
        self.quantityIsEstimate = quantityIsEstimate
        self.volume = volume
        self.weight = weight
        self.dimensionRange = dimensionRange
        self.fragile = fragile
        self.disassemblyNotes = disassemblyNotes
        self.homeId = homeId
        self.roomId = roomId
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case itemId
        case label
        case category
        case quantity
        case quantityIsEstimate
        case volume
        case weight
        case dimensionRange
        case fragile
        case disassemblyNotes
        case homeId
        case roomId
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.label = try container.decode(String.self, forKey: .label)
        self.category = try container.decode(ItemCategory.self, forKey: .category)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.quantityIsEstimate = try container.decode(Bool.self, forKey: .quantityIsEstimate)
        self.volume = try container.decode(VolumeRange.self, forKey: .volume)
        self.weight = try container.decode(WeightRange.self, forKey: .weight)
        self.dimensionRange = try container.decodeIfPresent(DimensionRange.self, forKey: .dimensionRange)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.disassemblyNotes = try container.decodeIfPresent(String.self, forKey: .disassemblyNotes)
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
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(label, forKey: .label)
        try container.encode(category, forKey: .category)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(quantityIsEstimate, forKey: .quantityIsEstimate)
        try container.encode(volume, forKey: .volume)
        try container.encode(weight, forKey: .weight)
        try container.encode(dimensionRange, forKey: .dimensionRange)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(disassemblyNotes, forKey: .disassemblyNotes)
        try container.encode(homeId.uuidString.lowercased(), forKey: .homeId)
        try container.encode(roomId.uuidString.lowercased(), forKey: .roomId)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.label
            if v0.count < 1 {
                throw ValidationError(pointer: "/label", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/label", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.category
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/category")
            }
        }
        do {
            let v0 = self.quantity
            if v0 < 1 {
                throw ValidationError(pointer: "/quantity", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 500 {
                throw ValidationError(pointer: "/quantity", keyword: "maximum", message: "must be <= 500, got \(v0)")
            }
        }
        do {
            let v0 = self.volume
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/volume")
            }
        }
        do {
            let v0 = self.weight
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/weight")
            }
        }
        if let v0 = self.dimensionRange {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/dimensionRange")
            }
        }
        if let v0 = self.disassemblyNotes {
            if v0.count > 500 {
                throw ValidationError(pointer: "/disassemblyNotes", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
    }
}
