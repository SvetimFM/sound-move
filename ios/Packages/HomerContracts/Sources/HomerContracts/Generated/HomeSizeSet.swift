// GENERATED FILE - do not edit.
// Source: schemas/events/HomeSizeSet.schema.json

import Foundation

/// The user told Homer roughly how big a home is, from a small skippable card ('How big is the new place?' / 'How big is your current place?') with bands to tap rather than typing (docs/briefs/phase-2b-make-everything-fit.md). Applies to any home - origin or destination. Homes belong to the household stream, like `home.added` (docs/architecture/domain-model.md Streams), so this carries no stream id of its own beyond `homeId`. `floorArea` is always a range: the UI derives it from whichever band the user tapped (HomerDomain's HomeSizeBand table), so the ledger always stores one honest shape rather than a separate 'band' fact that would just restate the same thing less precisely.
public struct HomeSizeSet: Codable, Hashable, Sendable {
    /// Discriminator; always "home.size_set".
    public let type: String
    /// The id of the home this size applies to.
    public let homeId: UUID
    /// The number of bedrooms, 0 for a studio. The top band ("4+") is recorded as 4.
    public let bedrooms: Int
    /// The home's approximate total floor area.
    public let floorArea: AreaRange
    /// Whether the home has a garage available for storage.
    public let hasGarage: Bool
    /// Whether the home has a basement (or attic) available for storage.
    public let hasBasement: Bool
    /// Whether the household already has a separate storage unit for this home.
    public let hasStorageUnit: Bool

    public init(type: String, homeId: UUID, bedrooms: Int, floorArea: AreaRange, hasGarage: Bool, hasBasement: Bool, hasStorageUnit: Bool) {
        self.type = type
        self.homeId = homeId
        self.bedrooms = bedrooms
        self.floorArea = floorArea
        self.hasGarage = hasGarage
        self.hasBasement = hasBasement
        self.hasStorageUnit = hasStorageUnit
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case homeId
        case bedrooms
        case floorArea
        case hasGarage
        case hasBasement
        case hasStorageUnit
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decode(String.self, forKey: .type)
        let homeIdString = try container.decode(String.self, forKey: .homeId)
        guard let homeIdValue = UUID(uuidString: homeIdString) else {
            throw DecodingError.dataCorruptedError(forKey: .homeId, in: container, debugDescription: "Invalid UUID string for homeId")
        }
        self.homeId = homeIdValue
        self.bedrooms = try container.decode(Int.self, forKey: .bedrooms)
        self.floorArea = try container.decode(AreaRange.self, forKey: .floorArea)
        self.hasGarage = try container.decode(Bool.self, forKey: .hasGarage)
        self.hasBasement = try container.decode(Bool.self, forKey: .hasBasement)
        self.hasStorageUnit = try container.decode(Bool.self, forKey: .hasStorageUnit)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encode(homeId.uuidString.lowercased(), forKey: .homeId)
        try container.encode(bedrooms, forKey: .bedrooms)
        try container.encode(floorArea, forKey: .floorArea)
        try container.encode(hasGarage, forKey: .hasGarage)
        try container.encode(hasBasement, forKey: .hasBasement)
        try container.encode(hasStorageUnit, forKey: .hasStorageUnit)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.bedrooms
            if v0 < 0 {
                throw ValidationError(pointer: "/bedrooms", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 10 {
                throw ValidationError(pointer: "/bedrooms", keyword: "maximum", message: "must be <= 10, got \(v0)")
            }
        }
        do {
            let v0 = self.floorArea
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/floorArea")
            }
        }
    }
}
