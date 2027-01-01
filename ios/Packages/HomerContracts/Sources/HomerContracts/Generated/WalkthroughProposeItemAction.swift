// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughProposeItemAction.schema.json

import Foundation

/// A candidate inventory item the model is proposing this step - something it actually saw in a frame (`basis: "seen"`, citing the frame and box it saw it in), or something it is inferring probably exists without having seen it directly (`basis: "inferred"`, for example "a closed dresser in a bedroom probably holds folded clothes" - always with a `basisReason` explaining the inference). Count a group of identical items as one entry with a quantity greater than 1. Set `refines` when this replaces an earlier proposal in `knownItems` (for example a better count after zooming in) rather than proposing a new item.
public struct WalkthroughProposeItemAction: Codable, Hashable, Sendable {
    /// Discriminator; always "propose_item".
    public let type: String
    /// This item's stable id, assigned by the model. Reuse the same ref across steps for the same physical item (via `refines`) rather than minting a new one.
    public let ref: String
    /// A short, generic description of the item or item group (for example "Blue sofa" or "Moving boxes, medium"). Never a guessed brand or model name.
    public let label: String
    /// The item's broad category.
    public let category: ItemCategory
    /// How many of this item this entry represents. Capped well above any real household quantity - untrusted text visible in a frame must never be able to inflate this into an unreasonable number.
    public let quantity: Int
    /// True when `quantity` is a visual estimate rather than an exact count.
    public let quantityIsEstimate: Bool
    /// The item's estimated volume (for the whole quantity, not per unit).
    public let volume: VolumeRange
    /// The item's estimated weight (for the whole quantity, not per unit).
    public let weight: WeightRange
    /// The item's longest single dimension, when reasonably estimable. Null when there is not enough information.
    public let dimensionRange: DimensionRange?
    /// True when the item looks fragile and should be flagged for careful packing.
    public let fragile: Bool
    /// A short note when the item likely needs disassembly to move. Null when disassembly is not expected.
    public let disassemblyNotes: String?
    /// How confident this identification is, from 0 (a guess) to 1 (certain).
    public let confidence: Double
    /// "seen": actually visible in a frame this step or an earlier one - cite `frameIndex` (its evidence), and `boundingBox` too when you can give one. "inferred": not directly seen, inferred from context (cite `basisReason`).
    public let basis: WalkthroughProposeItemActionBasis
    /// Why this item is being inferred rather than seen (for example "closed dresser in a bedroom typically holds folded clothes"). Required (non-null, non-empty) when `basis` is "inferred"; null when `basis` is "seen".
    public let basisReason: String?
    /// The `index` of the frame (from this step's `frames`) this item was seen in - its evidence. Required (non-null) when `basis` is "seen"; null when `basis` is "inferred".
    public let frameIndex: Int?
    /// Where in that frame the item appears. Optional even when `basis` is "seen" - give one when you can, but an amorphous pile or a stack of boxes has no single box worth drawing. Null when `basis` is "inferred", or when no specific box applies.
    public let boundingBox: BoundingBox?
    /// The `ref` of an earlier proposal (from `knownItems`, or from another `propose_item` action earlier in this same step) that this replaces - for example a better count after a zoom-in, or a correction. Null when this is a new item.
    public let refines: String?

    public init(type: String, ref: String, label: String, category: ItemCategory, quantity: Int, quantityIsEstimate: Bool, volume: VolumeRange, weight: WeightRange, dimensionRange: DimensionRange?, fragile: Bool, disassemblyNotes: String?, confidence: Double, basis: WalkthroughProposeItemActionBasis, basisReason: String?, frameIndex: Int?, boundingBox: BoundingBox?, refines: String?) {
        self.type = type
        self.ref = ref
        self.label = label
        self.category = category
        self.quantity = quantity
        self.quantityIsEstimate = quantityIsEstimate
        self.volume = volume
        self.weight = weight
        self.dimensionRange = dimensionRange
        self.fragile = fragile
        self.disassemblyNotes = disassemblyNotes
        self.confidence = confidence
        self.basis = basis
        self.basisReason = basisReason
        self.frameIndex = frameIndex
        self.boundingBox = boundingBox
        self.refines = refines
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case ref
        case label
        case category
        case quantity
        case quantityIsEstimate
        case volume
        case weight
        case dimensionRange
        case fragile
        case disassemblyNotes
        case confidence
        case basis
        case basisReason
        case frameIndex
        case boundingBox
        case refines
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        self.ref = try container.decode(String.self, forKey: .ref)
        self.label = try container.decode(String.self, forKey: .label)
        self.category = try container.decode(ItemCategory.self, forKey: .category)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.quantityIsEstimate = try container.decode(Bool.self, forKey: .quantityIsEstimate)
        self.volume = try container.decode(VolumeRange.self, forKey: .volume)
        self.weight = try container.decode(WeightRange.self, forKey: .weight)
        self.dimensionRange = try container.decodeIfPresent(DimensionRange.self, forKey: .dimensionRange)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.disassemblyNotes = try container.decodeIfPresent(String.self, forKey: .disassemblyNotes)
        self.confidence = try container.decode(Double.self, forKey: .confidence)
        self.basis = try container.decode(WalkthroughProposeItemActionBasis.self, forKey: .basis)
        self.basisReason = try container.decodeIfPresent(String.self, forKey: .basisReason)
        self.frameIndex = try container.decodeIfPresent(Int.self, forKey: .frameIndex)
        self.boundingBox = try container.decodeIfPresent(BoundingBox.self, forKey: .boundingBox)
        self.refines = try container.decodeIfPresent(String.self, forKey: .refines)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(ref, forKey: .ref)
        try container.encode(label, forKey: .label)
        try container.encode(category, forKey: .category)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(quantityIsEstimate, forKey: .quantityIsEstimate)
        try container.encode(volume, forKey: .volume)
        try container.encode(weight, forKey: .weight)
        try container.encode(dimensionRange, forKey: .dimensionRange)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(disassemblyNotes, forKey: .disassemblyNotes)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(basis, forKey: .basis)
        try container.encode(basisReason, forKey: .basisReason)
        try container.encode(frameIndex, forKey: .frameIndex)
        try container.encode(boundingBox, forKey: .boundingBox)
        try container.encode(refines, forKey: .refines)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.ref
            if v0.count < 1 {
                throw ValidationError(pointer: "/ref", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/ref", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9_-]{1,64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/ref", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9_-]{1,64}$")
            }
        }
        do {
            let v0 = self.label
            if v0.count < 1 {
                throw ValidationError(pointer: "/label", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/label", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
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
        do {
            let v0 = self.confidence
            if v0 < 0 {
                throw ValidationError(pointer: "/confidence", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1 {
                throw ValidationError(pointer: "/confidence", keyword: "maximum", message: "must be <= 1, got \(v0)")
            }
        }
        do {
            let v0 = self.basis
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/basis")
            }
        }
        if let v0 = self.basisReason {
            if v0.count < 1 {
                throw ValidationError(pointer: "/basisReason", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/basisReason", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.frameIndex {
            if v0 < 0 {
                throw ValidationError(pointer: "/frameIndex", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 3 {
                throw ValidationError(pointer: "/frameIndex", keyword: "maximum", message: "must be <= 3, got \(v0)")
            }
        }
        if let v0 = self.boundingBox {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/boundingBox")
            }
        }
        if let v0 = self.refines {
            if v0.count < 1 {
                throw ValidationError(pointer: "/refines", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/refines", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9_-]{1,64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/refines", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9_-]{1,64}$")
            }
        }
    }
}
