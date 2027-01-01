// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostContext.schema.json

import Foundation

/// Change detection for the reviewed move. Opaque digests keep names, addresses and possessions out of the cost record.
public struct MoveCostContext: Codable, Hashable, Sendable {
    /// Dates, route and access reviewed.
    public let trip: String
    /// Inventory reviewed.
    public let load: String
    /// Versions of selected offers, scope, prices and reservations reviewed.
    public let sources: String

    public init(trip: String, load: String, sources: String) {
        self.trip = trip
        self.load = load
        self.sources = sources
    }

    private enum CodingKeys: String, CodingKey {
        case trip
        case load
        case sources
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.trip = try container.decode(String.self, forKey: .trip)
        self.load = try container.decode(String.self, forKey: .load)
        self.sources = try container.decode(String.self, forKey: .sources)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(trip, forKey: .trip)
        try container.encode(load, forKey: .load)
        try container.encode(sources, forKey: .sources)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.trip
            if v0.range(of: "^[a-f0-9]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/trip", keyword: "pattern", message: "does not match pattern " + "^[a-f0-9]{64}$")
            }
        }
        do {
            let v0 = self.load
            if v0.range(of: "^[a-f0-9]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/load", keyword: "pattern", message: "does not match pattern " + "^[a-f0-9]{64}$")
            }
        }
        do {
            let v0 = self.sources
            if v0.range(of: "^[a-f0-9]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/sources", keyword: "pattern", message: "does not match pattern " + "^[a-f0-9]{64}$")
            }
        }
    }
}
