// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleProfile.schema.json

import Foundation

/// City-level itinerary in the standalone Seattle guide. No street address, coordinates or contact data.
public struct SeattleProfile: Codable, Hashable, Sendable {
    /// Origin city, or empty if undecided.
    public let fromCity: String
    /// Two-letter US state or DC, or empty if unknown.
    public let fromState: String
    /// Destination city, or empty if undecided.
    public let toCity: String
    /// Two-letter US state or DC, or empty if unknown.
    public let toState: String
    /// Resident's intended pickup day.
    public let pickupOn: CalendarDate?
    /// Resident's intended delivery day.
    public let deliveryOn: CalendarDate?
    /// Transport method.
    public let method: SeattleProfileMethod

    public init(fromCity: String, fromState: String, toCity: String, toState: String, pickupOn: CalendarDate?, deliveryOn: CalendarDate?, method: SeattleProfileMethod) {
        self.fromCity = fromCity
        self.fromState = fromState
        self.toCity = toCity
        self.toState = toState
        self.pickupOn = pickupOn
        self.deliveryOn = deliveryOn
        self.method = method
    }

    private enum CodingKeys: String, CodingKey {
        case fromCity
        case fromState
        case toCity
        case toState
        case pickupOn
        case deliveryOn
        case method
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.fromCity = try container.decode(String.self, forKey: .fromCity)
        self.fromState = try container.decode(String.self, forKey: .fromState)
        self.toCity = try container.decode(String.self, forKey: .toCity)
        self.toState = try container.decode(String.self, forKey: .toState)
        self.pickupOn = try container.decodeIfPresent(CalendarDate.self, forKey: .pickupOn)
        self.deliveryOn = try container.decodeIfPresent(CalendarDate.self, forKey: .deliveryOn)
        self.method = try container.decode(SeattleProfileMethod.self, forKey: .method)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(fromCity, forKey: .fromCity)
        try container.encode(fromState, forKey: .fromState)
        try container.encode(toCity, forKey: .toCity)
        try container.encode(toState, forKey: .toState)
        try container.encode(pickupOn, forKey: .pickupOn)
        try container.encode(deliveryOn, forKey: .deliveryOn)
        try container.encode(method, forKey: .method)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.fromCity
            if v0.count < 0 {
                throw ValidationError(pointer: "/fromCity", keyword: "minLength", message: "expected at least 0 character(s), got \(v0.count)")
            }
            if v0.count > 80 {
                throw ValidationError(pointer: "/fromCity", keyword: "maxLength", message: "expected at most 80 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.fromState
            if v0.count < 0 {
                throw ValidationError(pointer: "/fromState", keyword: "minLength", message: "expected at least 0 character(s), got \(v0.count)")
            }
            if v0.count > 2 {
                throw ValidationError(pointer: "/fromState", keyword: "maxLength", message: "expected at most 2 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.toCity
            if v0.count < 0 {
                throw ValidationError(pointer: "/toCity", keyword: "minLength", message: "expected at least 0 character(s), got \(v0.count)")
            }
            if v0.count > 80 {
                throw ValidationError(pointer: "/toCity", keyword: "maxLength", message: "expected at most 80 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.toState
            if v0.count < 0 {
                throw ValidationError(pointer: "/toState", keyword: "minLength", message: "expected at least 0 character(s), got \(v0.count)")
            }
            if v0.count > 2 {
                throw ValidationError(pointer: "/toState", keyword: "maxLength", message: "expected at most 2 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.method
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/method")
            }
        }
    }
}
