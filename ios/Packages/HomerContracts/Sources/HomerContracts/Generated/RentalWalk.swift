// GENERATED FILE - do not edit.
// Source: schemas/common/RentalWalk.schema.json

import Foundation

/// One personal room inspection at one home. No signature, deposit decision, or finding about a mover.
public struct RentalWalk: Codable, Hashable, Sendable {
    /// The departing or receiving home in this move.
    public let home: RentalWalkHome
    /// The resident’s location category for this home only.
    public let region: RentalWalkRegion
    /// Whether the resident reports a security deposit.
    public let deposit: RentalWalkDeposit
    /// State of the original move-in condition checklist, as reported.
    public let checklist: RentalWalkChecklist
    /// Key exchange and receipt status as reported during the check.
    public let keys: RentalWalkKeys
    /// Type of space recorded.
    public let room: RentalWalkRoom
    /// Ordinal of this room among rooms of that type. Never the unit number.
    public let number: Int
    /// Optional civil date when the resident saw this space.
    public let observedOn: CalendarDate?
    /// Only areas with an explicit response, once per area.
    public let areas: [RentalArea]

    public init(home: RentalWalkHome, region: RentalWalkRegion, deposit: RentalWalkDeposit, checklist: RentalWalkChecklist, keys: RentalWalkKeys, room: RentalWalkRoom, number: Int, observedOn: CalendarDate?, areas: [RentalArea]) {
        self.home = home
        self.region = region
        self.deposit = deposit
        self.checklist = checklist
        self.keys = keys
        self.room = room
        self.number = number
        self.observedOn = observedOn
        self.areas = areas
    }

    private enum CodingKeys: String, CodingKey {
        case home
        case region
        case deposit
        case checklist
        case keys
        case room
        case number
        case observedOn
        case areas
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.home = try container.decode(RentalWalkHome.self, forKey: .home)
        self.region = try container.decode(RentalWalkRegion.self, forKey: .region)
        self.deposit = try container.decode(RentalWalkDeposit.self, forKey: .deposit)
        self.checklist = try container.decode(RentalWalkChecklist.self, forKey: .checklist)
        self.keys = try container.decode(RentalWalkKeys.self, forKey: .keys)
        self.room = try container.decode(RentalWalkRoom.self, forKey: .room)
        self.number = try container.decode(Int.self, forKey: .number)
        self.observedOn = try container.decodeIfPresent(CalendarDate.self, forKey: .observedOn)
        self.areas = try container.decode([RentalArea].self, forKey: .areas)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(home, forKey: .home)
        try container.encode(region, forKey: .region)
        try container.encode(deposit, forKey: .deposit)
        try container.encode(checklist, forKey: .checklist)
        try container.encode(keys, forKey: .keys)
        try container.encode(room, forKey: .room)
        try container.encode(number, forKey: .number)
        try container.encode(observedOn, forKey: .observedOn)
        try container.encode(areas, forKey: .areas)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.home
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/home")
            }
        }
        do {
            let v0 = self.region
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/region")
            }
        }
        do {
            let v0 = self.deposit
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/deposit")
            }
        }
        do {
            let v0 = self.checklist
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/checklist")
            }
        }
        do {
            let v0 = self.keys
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/keys")
            }
        }
        do {
            let v0 = self.room
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/room")
            }
        }
        do {
            let v0 = self.number
            if v0 < 1 {
                throw ValidationError(pointer: "/number", keyword: "minimum", message: "must be >= 1, got \(v0)")
            }
            if v0 > 40 {
                throw ValidationError(pointer: "/number", keyword: "maximum", message: "must be <= 40, got \(v0)")
            }
        }
        do {
            let v0 = self.areas
            if v0.count < 1 {
                throw ValidationError(pointer: "/areas", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 11 {
                throw ValidationError(pointer: "/areas", keyword: "maxItems", message: "expected at most 11 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/areas" + "/\(i1)")
                    }
                }
            }
        }
    }
}
