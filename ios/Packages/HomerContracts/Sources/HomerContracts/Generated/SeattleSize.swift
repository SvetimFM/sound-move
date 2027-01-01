// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleSize.schema.json

import Foundation

/// Household ranges for a single loose inventory line, in cubic feet, pounds and inches.
public struct SeattleSize: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Loose piece in the enclosed move.
    public let itemId: UUID
    /// Low volume in cubic feet.
    public let lowCuFt: Double?
    /// High volume in cubic feet.
    public let highCuFt: Double?
    /// Low weight in pounds.
    public let lowLb: Double?
    /// High weight in pounds.
    public let highLb: Double?
    /// Longest side in inches.
    public let longestIn: Double?

    public init(id: UUID, occurredAt: Date, itemId: UUID, lowCuFt: Double?, highCuFt: Double?, lowLb: Double?, highLb: Double?, longestIn: Double?) {
        self.id = id
        self.occurredAt = occurredAt
        self.itemId = itemId
        self.lowCuFt = lowCuFt
        self.highCuFt = highCuFt
        self.lowLb = lowLb
        self.highLb = highLb
        self.longestIn = longestIn
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case itemId
        case lowCuFt
        case highCuFt
        case lowLb
        case highLb
        case longestIn
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        let itemIdString = try container.decode(String.self, forKey: .itemId)
        guard let itemIdValue = UUID(uuidString: itemIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .itemId, in: container, debugDescription: "Invalid UUID string for itemId")
        }
        self.itemId = itemIdValue
        self.lowCuFt = try container.decodeIfPresent(Double.self, forKey: .lowCuFt)
        self.highCuFt = try container.decodeIfPresent(Double.self, forKey: .highCuFt)
        self.lowLb = try container.decodeIfPresent(Double.self, forKey: .lowLb)
        self.highLb = try container.decodeIfPresent(Double.self, forKey: .highLb)
        self.longestIn = try container.decodeIfPresent(Double.self, forKey: .longestIn)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(itemId.uuidString.lowercased(), forKey: .itemId)
        try container.encode(lowCuFt, forKey: .lowCuFt)
        try container.encode(highCuFt, forKey: .highCuFt)
        try container.encode(lowLb, forKey: .lowLb)
        try container.encode(highLb, forKey: .highLb)
        try container.encode(longestIn, forKey: .longestIn)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.lowCuFt {
            if v0 < 0.01 {
                throw ValidationError(pointer: "/lowCuFt", keyword: "minimum", message: "must be >= 0.01, got \(v0)")
            }
            if v0 > 2000 {
                throw ValidationError(pointer: "/lowCuFt", keyword: "maximum", message: "must be <= 2000, got \(v0)")
            }
        }
        if let v0 = self.highCuFt {
            if v0 < 0.01 {
                throw ValidationError(pointer: "/highCuFt", keyword: "minimum", message: "must be >= 0.01, got \(v0)")
            }
            if v0 > 2000 {
                throw ValidationError(pointer: "/highCuFt", keyword: "maximum", message: "must be <= 2000, got \(v0)")
            }
        }
        if let v0 = self.lowLb {
            if v0 < 0.01 {
                throw ValidationError(pointer: "/lowLb", keyword: "minimum", message: "must be >= 0.01, got \(v0)")
            }
            if v0 > 5000 {
                throw ValidationError(pointer: "/lowLb", keyword: "maximum", message: "must be <= 5000, got \(v0)")
            }
        }
        if let v0 = self.highLb {
            if v0 < 0.01 {
                throw ValidationError(pointer: "/highLb", keyword: "minimum", message: "must be >= 0.01, got \(v0)")
            }
            if v0 > 5000 {
                throw ValidationError(pointer: "/highLb", keyword: "maximum", message: "must be <= 5000, got \(v0)")
            }
        }
        if let v0 = self.longestIn {
            if v0 < 0.01 {
                throw ValidationError(pointer: "/longestIn", keyword: "minimum", message: "must be >= 0.01, got \(v0)")
            }
            if v0 > 600 {
                throw ValidationError(pointer: "/longestIn", keyword: "maximum", message: "must be <= 600, got \(v0)")
            }
        }
    }
}
