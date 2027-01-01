// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxPlannedItem.schema.json

import Foundation

/// One planned line in the selected box. References have meaning only during this session.
public struct BoxPlannedItem: Codable, Hashable, Sendable {
    /// Session-local reference.
    public let ref: Int
    /// Reviewed item label.
    public let label: String
    /// Planned quantity.
    public let quantity: Int
    /// User or inventory marks this as fragile.
    public let fragile: Bool
    /// Estimated total for this line.
    public let weight: WeightRange

    public init(ref: Int, label: String, quantity: Int, fragile: Bool, weight: WeightRange) {
        self.ref = ref
        self.label = label
        self.quantity = quantity
        self.fragile = fragile
        self.weight = weight
    }

    private enum CodingKeys: String, CodingKey {
        case ref
        case label
        case quantity
        case fragile
        case weight
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.ref = try container.decode(Int.self, forKey: .ref)
        self.label = try container.decode(String.self, forKey: .label)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.fragile = try container.decode(Bool.self, forKey: .fragile)
        self.weight = try container.decode(WeightRange.self, forKey: .weight)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ref, forKey: .ref)
        try container.encode(label, forKey: .label)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(fragile, forKey: .fragile)
        try container.encode(weight, forKey: .weight)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.ref
            if v0 < 1 {
                throw ValidationError(pointer: "/ref", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 80 {
                throw ValidationError(pointer: "/ref", keyword: "maximum", message: "must be <= 80, got \(v0)")
            }
        }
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
            let v0 = self.quantity
            if v0 < 1 {
                throw ValidationError(pointer: "/quantity", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/quantity", keyword: "maximum", message: "must be <= 100000, got \(v0)")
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
    }
}
