// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceItem.schema.json

import Foundation

/// One item, or a small group of identical items (quantity greater than 1), the self-packing guidance task is about. Every field here is the user's own already-recorded inventory fact, never invented by the model - the task's job is to give guidance grounded in these facts, not generic tips.
public struct PackingGuidanceItem: Codable, Hashable, Sendable {
    /// A short, generic description of the item or item group (for example "Blue sofa" or "Dishes, everyday set").
    public let label: String
    /// The item's broad category.
    public let category: ItemCategory
    /// How many of this item this entry represents. A counted group (dishes, books) is one entry with a quantity greater than 1, not one entry per item.
    public let quantity: Int
    /// True when the count is approximate. Volume and weight cover the whole group, even for an estimated count.
    public let quantityIsEstimate: Bool
    /// True when the household has flagged this item as fragile (glass, electronics, ceramics, framed art) and it should be packed with extra care.
    public let fragile: Bool
    /// Reserved for older clients. Current requests send null and packing services omit these notes from prompts.
    public let disassemblyNotes: String?
    /// The item's recorded longest single dimension, when one has been measured or estimated. Null when not recorded.
    public let dimensionRange: DimensionRange?
    /// The item's recorded estimated volume (for the whole quantity, not per unit). Null when not recorded.
    public let volume: VolumeRange?
    /// The item's recorded estimated weight (for the whole quantity, not per unit). Null when not recorded.
    public let weight: WeightRange?
    /// Legacy optional image. The reviewed iPhone packing request sends null.
    public let photo: PackingGuidanceImage?

    public init(label: String, category: ItemCategory, quantity: Int, quantityIsEstimate: Bool, fragile: Bool, disassemblyNotes: String?, dimensionRange: DimensionRange?, volume: VolumeRange?, weight: WeightRange?, photo: PackingGuidanceImage?) {
        self.label = label
        self.category = category
        self.quantity = quantity
        self.quantityIsEstimate = quantityIsEstimate
        self.fragile = fragile
        self.disassemblyNotes = disassemblyNotes
        self.dimensionRange = dimensionRange
        self.volume = volume
        self.weight = weight
        self.photo = photo
    }

    private enum CodingKeys: String, CodingKey {
        case label
        case category
        case quantity
        case quantityIsEstimate
        case fragile
        case disassemblyNotes
        case dimensionRange
        case volume
        case weight
        case photo
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.label = try container.decode(String.self, forKey: .label)
        self.category = try container.decode(ItemCategory.self, forKey: .category)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.quantityIsEstimate = try container.decode(Bool.self, forKey: .quantityIsEstimate)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.disassemblyNotes = try container.decodeIfPresent(String.self, forKey: .disassemblyNotes)
        self.dimensionRange = try container.decodeIfPresent(DimensionRange.self, forKey: .dimensionRange)
        self.volume = try container.decodeIfPresent(VolumeRange.self, forKey: .volume)
        self.weight = try container.decodeIfPresent(WeightRange.self, forKey: .weight)
        self.photo = try container.decodeIfPresent(PackingGuidanceImage.self, forKey: .photo)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(label, forKey: .label)
        try container.encode(category, forKey: .category)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(quantityIsEstimate, forKey: .quantityIsEstimate)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(disassemblyNotes, forKey: .disassemblyNotes)
        try container.encode(dimensionRange, forKey: .dimensionRange)
        try container.encode(volume, forKey: .volume)
        try container.encode(weight, forKey: .weight)
        try container.encode(photo, forKey: .photo)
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
        if let v0 = self.disassemblyNotes {
            if v0.count > 500 {
                throw ValidationError(pointer: "/disassemblyNotes", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.dimensionRange {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/dimensionRange")
            }
        }
        if let v0 = self.volume {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/volume")
            }
        }
        if let v0 = self.weight {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/weight")
            }
        }
        if let v0 = self.photo {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/photo")
            }
        }
    }
}
