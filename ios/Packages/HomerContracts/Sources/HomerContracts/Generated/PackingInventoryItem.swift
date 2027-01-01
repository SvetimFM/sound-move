// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingInventoryItem.schema.json

import Foundation

/// One already-committed household item, sent to plan_packing as part of its room's inventory. Mirrors the household's own item facts (ItemAdded) - this task never invents an item, only plans which box its id goes in.
public struct PackingInventoryItem: Codable, Hashable, Sendable {
    /// A fresh ID for this inventory line, valid only for this request. Echo the same ID in itemRefs for a proposed box.
    public let itemId: UUID
    /// A short, human-readable name for the item (for example "Blue sofa" or "Moving boxes, medium").
    public let label: String
    /// The item's broad category.
    public let category: ItemCategory
    /// How many of this item this entry represents.
    public let quantity: Int
    /// True when the count is approximate. Volume and weight cover the whole group, even for an estimated count.
    public let quantityIsEstimate: Bool
    /// Longest single dimension in inches, when available. This may be estimated and cannot establish fit.
    public let dimensionRange: DimensionRange?
    /// The item's estimated volume, for the whole quantity.
    public let volume: VolumeRange
    /// The item's estimated weight, for the whole quantity.
    public let weight: WeightRange
    /// True when the item should be packed carefully (glass, electronics, ceramics, framed art).
    public let fragile: Bool
    /// Reserved for older clients. Current requests send null and packing services omit these notes from prompts.
    public let disassemblyNotes: String?

    public init(itemId: UUID, label: String, category: ItemCategory, quantity: Int, quantityIsEstimate: Bool, dimensionRange: DimensionRange?, volume: VolumeRange, weight: WeightRange, fragile: Bool, disassemblyNotes: String?) {
        self.itemId = itemId
        self.label = label
        self.category = category
        self.quantity = quantity
        self.quantityIsEstimate = quantityIsEstimate
        self.dimensionRange = dimensionRange
        self.volume = volume
        self.weight = weight
        self.fragile = fragile
        self.disassemblyNotes = disassemblyNotes
    }

    private enum CodingKeys: String, CodingKey {
        case itemId
        case label
        case category
        case quantity
        case quantityIsEstimate
        case dimensionRange
        case volume
        case weight
        case fragile
        case disassemblyNotes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.label = try container.decode(String.self, forKey: .label)
        self.category = try container.decode(ItemCategory.self, forKey: .category)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.quantityIsEstimate = try container.decode(Bool.self, forKey: .quantityIsEstimate)
        self.dimensionRange = try container.decodeIfPresent(DimensionRange.self, forKey: .dimensionRange)
        self.volume = try container.decode(VolumeRange.self, forKey: .volume)
        self.weight = try container.decode(WeightRange.self, forKey: .weight)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.disassemblyNotes = try container.decodeIfPresent(String.self, forKey: .disassemblyNotes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(label, forKey: .label)
        try container.encode(category, forKey: .category)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(quantityIsEstimate, forKey: .quantityIsEstimate)
        try container.encode(dimensionRange, forKey: .dimensionRange)
        try container.encode(volume, forKey: .volume)
        try container.encode(weight, forKey: .weight)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(disassemblyNotes, forKey: .disassemblyNotes)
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
        if let v0 = self.dimensionRange {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/dimensionRange")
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
        if let v0 = self.disassemblyNotes {
            if v0.count > 500 {
                throw ValidationError(pointer: "/disassemblyNotes", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
    }
}
