// GENERATED FILE - do not edit.
// Source: schemas/events/MoveMeasurementRecorded.schema.json

import Foundation

/// The volume or weight the mover stated for one offer or additional charge. A reported value is distinct from an estimated household range.
public struct MoveMeasurementRecorded: Codable, Hashable, Sendable {
    /// Event discriminator.
    public let type: String
    /// The move this record belongs to.
    public let moveId: UUID
    /// Offer or extra request whose stated measurements these are.
    public let entryId: UUID
    /// Reported shipment volume in cubic feet.
    public let volumeCuFt: Double?
    /// Reported shipment weight in pounds.
    public let weightLb: Double?

    public init(type: String, moveId: UUID, entryId: UUID, volumeCuFt: Double?, weightLb: Double?) {
        self.type = type
        self.moveId = moveId
        self.entryId = entryId
        self.volumeCuFt = volumeCuFt
        self.weightLb = weightLb
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case moveId
        case entryId
        case volumeCuFt
        case weightLb
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let moveIdString = try container.decode(String.self, forKey: .moveId)
        guard let moveIdValue = UUID(uuidString: moveIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .moveId, in: container, debugDescription: "Invalid UUID string for moveId")
        }
        self.moveId = moveIdValue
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
        try container.encode(type, forKey: .type)
        try container.encode(moveId.uuidString.lowercased(), forKey: .moveId)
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
