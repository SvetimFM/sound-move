// GENERATED FILE - do not edit.
// Source: schemas/common/BuildingAccess.schema.json

import Foundation

/// Physical access requirements for one end of the move. No addresses, building names or codes.
public struct BuildingAccess: Codable, Hashable, Sendable {
    /// Flights of stairs carrying items, excluding trips by elevator.
    public let stairs: Int?
    /// Whether an elevator is needed for the move.
    public let elevator: Bool?
    /// Approximate feet from curb to door, if known.
    public let carryFeet: Int?
    /// Whether a large moving truck can get close enough.
    public let truck: BuildingAccessTruck

    public init(stairs: Int?, elevator: Bool?, carryFeet: Int?, truck: BuildingAccessTruck) {
        self.stairs = stairs
        self.elevator = elevator
        self.carryFeet = carryFeet
        self.truck = truck
    }

    private enum CodingKeys: String, CodingKey {
        case stairs
        case elevator
        case carryFeet
        case truck
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.stairs = try container.decodeIfPresent(Int.self, forKey: .stairs)
        self.elevator = try container.decodeIfPresent(Bool.self, forKey: .elevator)
        self.carryFeet = try container.decodeIfPresent(Int.self, forKey: .carryFeet)
        self.truck = try container.decode(BuildingAccessTruck.self, forKey: .truck)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(stairs, forKey: .stairs)
        try container.encode(elevator, forKey: .elevator)
        try container.encode(carryFeet, forKey: .carryFeet)
        try container.encode(truck, forKey: .truck)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.stairs {
            if v0 < 0 {
                throw ValidationError(pointer: "/stairs", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 200 {
                throw ValidationError(pointer: "/stairs", keyword: "maximum", message: "must be <= 200, got \(v0)")
            }
        }
        if let v0 = self.carryFeet {
            if v0 < 0 {
                throw ValidationError(pointer: "/carryFeet", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 100000 {
                throw ValidationError(pointer: "/carryFeet", keyword: "maximum", message: "must be <= 100000, got \(v0)")
            }
        }
        do {
            let v0 = self.truck
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/truck")
            }
        }
    }
}
