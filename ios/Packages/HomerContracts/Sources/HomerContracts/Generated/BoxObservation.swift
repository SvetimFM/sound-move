// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxObservation.schema.json

import Foundation

/// One thing visibly going into the open carton. Only a person can accept it.
public struct BoxObservation: Codable, Hashable, Sendable {
    /// The household's box number, 1 through 9999.
    public let boxNumber: Int
    /// Position of the supporting frame in the current step.
    public let frameIndex: Int
    /// Matching reference in the plan, or null for loose contents.
    public let itemRef: Int?
    /// Simple visual description without identifying text.
    public let label: String
    /// How many are visible.
    public let quantity: Int
    /// Confidence in the observation from 0 to 1.
    public let confidence: Double

    public init(boxNumber: Int, frameIndex: Int, itemRef: Int?, label: String, quantity: Int, confidence: Double) {
        self.boxNumber = boxNumber
        self.frameIndex = frameIndex
        self.itemRef = itemRef
        self.label = label
        self.quantity = quantity
        self.confidence = confidence
    }

    private enum CodingKeys: String, CodingKey {
        case boxNumber
        case frameIndex
        case itemRef
        case label
        case quantity
        case confidence
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.boxNumber = try container.decode(Int.self, forKey: .boxNumber)
        self.frameIndex = try container.decode(Int.self, forKey: .frameIndex)
        self.itemRef = try container.decodeIfPresent(Int.self, forKey: .itemRef)
        self.label = try container.decode(String.self, forKey: .label)
        self.quantity = try container.decode(Int.self, forKey: .quantity)
        self.confidence = try container.decode(Double.self, forKey: .confidence)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(boxNumber, forKey: .boxNumber)
        try container.encode(frameIndex, forKey: .frameIndex)
        try container.encode(itemRef, forKey: .itemRef)
        try container.encode(label, forKey: .label)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(confidence, forKey: .confidence)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.boxNumber
            if v0 < 1 {
                throw ValidationError(pointer: "/boxNumber", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 9999 {
                throw ValidationError(pointer: "/boxNumber", keyword: "maximum", message: "must be <= 9999, got \(v0)")
            }
        }
        do {
            let v0 = self.frameIndex
            if v0 < 0 {
                throw ValidationError(pointer: "/frameIndex", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 3 {
                throw ValidationError(pointer: "/frameIndex", keyword: "maximum", message: "must be <= 3, got \(v0)")
            }
        }
        if let v0 = self.itemRef {
            if v0 < 1 {
                throw ValidationError(pointer: "/itemRef", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 80 {
                throw ValidationError(pointer: "/itemRef", keyword: "maximum", message: "must be <= 80, got \(v0)")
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
            let v0 = self.quantity
            if v0 < 1 {
                throw ValidationError(pointer: "/quantity", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 10000 {
                throw ValidationError(pointer: "/quantity", keyword: "maximum", message: "must be <= 10000, got \(v0)")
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
