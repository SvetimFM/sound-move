// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryCandidateItem.schema.json

import Foundation

/// One candidate inventory item identified from a room's photos. Count a group of identical or near-identical items (a stack of books, a run of moving boxes) as a single item with a `quantity` greater than 1, rather than listing each one separately. Never state a brand or model name you cannot actually read in the photo - describe the item generically instead (for example "blue sofa", not a guessed brand).
public struct InventoryCandidateItem: Codable, Hashable, Sendable {
    /// A short, generic description of the item or item group (for example "Blue sofa" or "Moving boxes, medium"). Never a guessed brand or model name you cannot actually read in the photo.
    public let label: String
    /// The item's broad category.
    public let category: ItemCategory
    /// How many of this item this entry represents. A counted group (books, boxes) is one entry with a quantity greater than 1, not one entry per item. Capped well above any real household quantity (security review L3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number.
    public let quantity: Int
    /// True when `quantity` is a visual estimate (for example a stack of books you could not count exactly) rather than an exact count.
    public let quantityIsEstimate: Bool
    /// The item's estimated volume (for the whole quantity, not per unit).
    public let volume: VolumeRange
    /// The item's estimated weight (for the whole quantity, not per unit).
    public let weight: WeightRange
    /// The item's longest single dimension, when it is reasonably estimable from the photo (for example to judge whether it fits through a doorway). Null when there is not enough visual information to estimate it.
    public let dimensionRange: DimensionRange?
    /// The `index` of the image (from InventoryFromCaptureInput.images) this item was identified in.
    public let seenInImageIndex: Int
    /// Where in that image the item appears. Null when a specific box cannot be given.
    public let boundingBox: BoundingBox?
    /// True when the item looks fragile (glass, electronics, ceramics, framed art) and should be flagged for careful packing.
    public let fragile: Bool
    /// A short note when the item likely needs disassembly to move (for example "legs detach" on a table). Null when disassembly is not expected.
    public let disassemblyNotes: String?
    /// How confident this identification is, from 0 (a guess) to 1 (certain).
    public let confidence: Double

    public init(label: String, category: ItemCategory, quantity: Int, quantityIsEstimate: Bool, volume: VolumeRange, weight: WeightRange, dimensionRange: DimensionRange?, seenInImageIndex: Int, boundingBox: BoundingBox?, fragile: Bool, disassemblyNotes: String?, confidence: Double) {
        self.label = label
        self.category = category
        self.quantity = quantity
        self.quantityIsEstimate = quantityIsEstimate
        self.volume = volume
        self.weight = weight
        self.dimensionRange = dimensionRange
        self.seenInImageIndex = seenInImageIndex
        self.boundingBox = boundingBox
        self.fragile = fragile
        self.disassemblyNotes = disassemblyNotes
        self.confidence = confidence
    }

    private enum CodingKeys: String, CodingKey {
        case label
        case category
        case quantity
        case quantityIsEstimate
        case volume
        case weight
        case dimensionRange
        case seenInImageIndex
        case boundingBox
        case fragile
        case disassemblyNotes
        case confidence
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.label = try container.decode(String.self, forKey: .label)
        self.category = try container.decode(ItemCategory.self, forKey: .category)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.quantityIsEstimate = try container.decode(Bool.self, forKey: .quantityIsEstimate)
        self.volume = try container.decode(VolumeRange.self, forKey: .volume)
        self.weight = try container.decode(WeightRange.self, forKey: .weight)
        self.dimensionRange = try container.decodeIfPresent(DimensionRange.self, forKey: .dimensionRange)
        self.seenInImageIndex = try container.decode(Int.self, forKey: .seenInImageIndex)
        self.boundingBox = try container.decodeIfPresent(BoundingBox.self, forKey: .boundingBox)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.disassemblyNotes = try container.decodeIfPresent(String.self, forKey: .disassemblyNotes)
        self.confidence = try container.decode(Double.self, forKey: .confidence)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(label, forKey: .label)
        try container.encode(category, forKey: .category)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(quantityIsEstimate, forKey: .quantityIsEstimate)
        try container.encode(volume, forKey: .volume)
        try container.encode(weight, forKey: .weight)
        try container.encode(dimensionRange, forKey: .dimensionRange)
        try container.encode(seenInImageIndex, forKey: .seenInImageIndex)
        try container.encode(boundingBox, forKey: .boundingBox)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(disassemblyNotes, forKey: .disassemblyNotes)
        try container.encode(confidence, forKey: .confidence)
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
        do {
            let v0 = self.seenInImageIndex
            if v0 < 0 {
                throw ValidationError(pointer: "/seenInImageIndex", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 9 {
                throw ValidationError(pointer: "/seenInImageIndex", keyword: "maximum", message: "must be <= 9, got \(v0)")
            }
        }
        if let v0 = self.boundingBox {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/boundingBox")
            }
        }
        if let v0 = self.disassemblyNotes {
            if v0.count > 500 {
                throw ValidationError(pointer: "/disassemblyNotes", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.confidence
            if v0 < 0 {
                throw ValidationError(pointer: "/confidence", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/confidence", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
    }
}
