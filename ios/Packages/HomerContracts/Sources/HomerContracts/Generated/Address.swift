// GENERATED FILE - do not edit.
// Source: schemas/common/Address.schema.json

import Foundation

/// A postal address for a home. Lines and locality are free text; country is a strict ISO code so downstream logic (tax, carrier rules) can branch on it reliably.
public struct Address: Codable, Hashable, Sendable {
    /// The primary street address line (street number and name, or a PO box).
    public let line1: String
    /// A secondary line: apartment, suite or unit number. Null when there is none.
    public let line2: String?
    /// The city or locality name.
    public let city: String
    /// The state, province or region name or code (for example "CA").
    public let region: String
    /// The postal or ZIP code, as written locally.
    public let postalCode: String
    /// The ISO 3166-1 alpha-2 country code, two uppercase letters (for example "US").
    public let country: String
    /// The geocoded latitude in decimal degrees. Null until the address has been geocoded.
    public let latitude: Double?
    /// The geocoded longitude in decimal degrees. Null until the address has been geocoded.
    public let longitude: Double?

    public init(line1: String, line2: String?, city: String, region: String, postalCode: String, country: String, latitude: Double?, longitude: Double?) {
        self.line1 = line1
        self.line2 = line2
        self.city = city
        self.region = region
        self.postalCode = postalCode
        self.country = country
        self.latitude = latitude
        self.longitude = longitude
    }

    private enum CodingKeys: String, CodingKey {
        case line1
        case line2
        case city
        case region
        case postalCode
        case country
        case latitude
        case longitude
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.line1 = try container.decode(String.self, forKey: .line1)
        self.line2 = try container.decodeIfPresent(String.self, forKey: .line2)
        self.city = try container.decode(String.self, forKey: .city)
        self.region = try container.decode(String.self, forKey: .region)
        self.postalCode = try container.decode(String.self, forKey: .postalCode)
        self.country = try container.decode(String.self, forKey: .country)
        self.latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        self.longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(line1, forKey: .line1)
        try container.encode(line2, forKey: .line2)
        try container.encode(city, forKey: .city)
        try container.encode(region, forKey: .region)
        try container.encode(postalCode, forKey: .postalCode)
        try container.encode(country, forKey: .country)
        try container.encode(latitude, forKey: .latitude)
        try container.encode(longitude, forKey: .longitude)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.country
            if v0.range(of: "^[A-Z]{2}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/country", keyword: "pattern", message: "does not match pattern " + "^[A-Z]{2}$")
            }
        }
        if let v0 = self.latitude {
            if v0 < -90 {
                throw ValidationError(pointer: "/latitude", keyword: "minimum", message: "must be >= -90, got \(v0)")
            }
            if v0 > 90 {
                throw ValidationError(pointer: "/latitude", keyword: "maximum", message: "must be <= 90, got \(v0)")
            }
        }
        if let v0 = self.longitude {
            if v0 < -180 {
                throw ValidationError(pointer: "/longitude", keyword: "minimum", message: "must be >= -180, got \(v0)")
            }
            if v0 > 180 {
                throw ValidationError(pointer: "/longitude", keyword: "maximum", message: "must be <= 180, got \(v0)")
            }
        }
    }
}
