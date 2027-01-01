// GENERATED FILE - do not edit.
// Source: schemas/events/ItemPackingSet.schema.json

import Foundation

/// A person confirmed the total size and weight of an item line for this quantity, any long dimension, fragile handling and whether to check a valuable. No price or assurance of coverage.
public struct ItemPackingSet: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// Item that was reviewed.
    public let itemId: UUID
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
    /// Household marked the line as valuable for a private coverage review. Do not print on external labels.
    public let highValue: Bool

    public init(type: String, itemId: UUID, quantity: Int, quantityIsEstimate: Bool, volume: VolumeRange, weight: WeightRange, dimensionRange: DimensionRange?, fragile: Bool, highValue: Bool) {
        self.type = type
        self.itemId = itemId
        self.quantity = quantity
        self.quantityIsEstimate = quantityIsEstimate
        self.volume = volume
        self.weight = weight
        self.dimensionRange = dimensionRange
        self.fragile = fragile
        self.highValue = highValue
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case itemId
        case quantity
        case quantityIsEstimate
        case volume
        case weight
        case dimensionRange
        case fragile
        case highValue
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.quantityIsEstimate = try container.decode(Bool.self, forKey: .quantityIsEstimate)
        self.volume = try container.decode(VolumeRange.self, forKey: .volume)
        self.weight = try container.decode(WeightRange.self, forKey: .weight)
        self.dimensionRange = try container.decodeIfPresent(DimensionRange.self, forKey: .dimensionRange)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.highValue = try container.decode(Bool.self, forKey: .highValue)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(quantityIsEstimate, forKey: .quantityIsEstimate)
        try container.encode(volume, forKey: .volume)
        try container.encode(weight, forKey: .weight)
        try container.encode(dimensionRange, forKey: .dimensionRange)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(highValue, forKey: .highValue)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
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
    }
}
