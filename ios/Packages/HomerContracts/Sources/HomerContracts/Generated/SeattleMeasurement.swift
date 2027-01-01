// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleMeasurement.schema.json

import Foundation

/// Shipment figures reported with an offer or an extra request.
public struct SeattleMeasurement: Codable, Hashable, Sendable {
    /// Reference valid only inside this file. Never use as an event, stream, or household ID.
    public let id: UUID
    /// Time reported in the file, without server verification.
    public let occurredAt: Date
    /// Offer or extra request whose stated measurements these are.
    public let entryId: UUID
    /// Reported shipment volume in cubic feet.
    public let volumeCuFt: Double?
    /// Reported shipment weight in pounds.
    public let weightLb: Double?

    public init(id: UUID, occurredAt: Date, entryId: UUID, volumeCuFt: Double?, weightLb: Double?) {
        self.id = id
        self.occurredAt = occurredAt
        self.entryId = entryId
        self.volumeCuFt = volumeCuFt
        self.weightLb = weightLb
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case occurredAt
        case entryId
        case volumeCuFt
        case weightLb
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let idString = try container.decode(String.self, forKey: .id)
        guard let idValue = UUID(uuidString: idString) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: container, debugDescription: "Invalid UUID string for id")
        }
        self.id = idValue
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        let entryIdString = try container.decode(String.self, forKey: .entryId)
        guard let entryIdValue = UUID(uuidString: entryIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .entryId, in: container, debugDescription: "Invalid UUID string for entryId")
        }
        self.entryId = entryIdValue
        self.volumeCuFt = try container.decodeIfPresent(Double.self, forKey: .volumeCuFt)
        self.weightLb = try container.decodeIfPresent(Double.self, forKey: .weightLb)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id.uuidString.lowercased(), forKey: .id)
        try container.encode(occurredAt, forKey: .occurredAt)
        try container.encode(entryId.uuidString.lowercased(), forKey: .entryId)
        try container.encode(volumeCuFt, forKey: .volumeCuFt)
        try container.encode(weightLb, forKey: .weightLb)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.volumeCuFt {
            if v0 < 0.01 {
                throw ValidationError(pointer: "/volumeCuFt", keyword: "minimum", message: "must be >= 0.01, got \(v0)")
            }
            if v0 > 1000000 {
                throw ValidationError(pointer: "/volumeCuFt", keyword: "maximum", message: "must be <= 1000000, got \(v0)")
            }
        }
        if let v0 = self.weightLb {
            if v0 < 0.01 {
                throw ValidationError(pointer: "/weightLb", keyword: "minimum", message: "must be >= 0.01, got \(v0)")
            }
            if v0 > 2000000 {
                throw ValidationError(pointer: "/weightLb", keyword: "maximum", message: "must be <= 2000000, got \(v0)")
            }
        }
    }
}
