// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleChoices.schema.json

import Foundation

/// Confirmed answers for comparing moving methods. Unknown answers are null. The active method lives on the move profile.
public struct SeattleChoices: Codable, Hashable, Sendable {
    /// Most important constraint.
    public let priority: SeattleChoicesPriority
    /// Who packs the belongings.
    public let packing: SeattleChoicesPacking
    /// A driver in the household or a trusted helper can handle the vehicle.
    public let canDrive: Bool?
    /// The household has a suitable vehicle available for this load.
    public let vehicle: Bool?
    /// The household can place a portable container at both addresses.
    public let placement: Bool?
    /// The household wants paid loading and unloading assistance.
    public let hiredLoading: Bool?
    /// The household needs specific pickup and delivery days.
    public let firmDays: Bool?
    /// Spending limit in USD from the household. A zero limit is intentional.
    public let budget: Money?

    public init(priority: SeattleChoicesPriority, packing: SeattleChoicesPacking, canDrive: Bool?, vehicle: Bool?, placement: Bool?, hiredLoading: Bool?, firmDays: Bool?, budget: Money?) {
        self.priority = priority
        self.packing = packing
        self.canDrive = canDrive
        self.vehicle = vehicle
        self.placement = placement
        self.hiredLoading = hiredLoading
        self.firmDays = firmDays
        self.budget = budget
    }

    private enum CodingKeys: String, CodingKey {
        case priority
        case packing
        case canDrive
        case vehicle
        case placement
        case hiredLoading
        case firmDays
        case budget
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.priority = try container.decode(SeattleChoicesPriority.self, forKey: .priority)
        self.packing = try container.decode(SeattleChoicesPacking.self, forKey: .packing)
        self.canDrive = try container.decodeIfPresent(Bool.self, forKey: .canDrive)
        self.vehicle = try container.decodeIfPresent(Bool.self, forKey: .vehicle)
        self.placement = try container.decodeIfPresent(Bool.self, forKey: .placement)
        self.hiredLoading = try container.decodeIfPresent(Bool.self, forKey: .hiredLoading)
        self.firmDays = try container.decodeIfPresent(Bool.self, forKey: .firmDays)
        self.budget = try container.decodeIfPresent(Money.self, forKey: .budget)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(priority, forKey: .priority)
        try container.encode(packing, forKey: .packing)
        try container.encode(canDrive, forKey: .canDrive)
        try container.encode(vehicle, forKey: .vehicle)
        try container.encode(placement, forKey: .placement)
        try container.encode(hiredLoading, forKey: .hiredLoading)
        try container.encode(firmDays, forKey: .firmDays)
        try container.encode(budget, forKey: .budget)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.priority
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/priority")
            }
        }
        do {
            let v0 = self.packing
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/packing")
            }
        }
        if let v0 = self.budget {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/budget")
            }
        }
    }
}
