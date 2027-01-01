// GENERATED FILE - do not edit.
// Source: schemas/common/MovePreferences.schema.json

import Foundation

/// Optional resident constraints for comparing methods. Null answers mean unknown. These answers do not represent a booking or verification.
public struct MovePreferences: Codable, Hashable, Sendable {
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
    /// Move-specific fingerprint for detecting a change of address. Never an address or access code.
    public let sites: String

    public init(canDrive: Bool?, vehicle: Bool?, placement: Bool?, hiredLoading: Bool?, firmDays: Bool?, budget: Money?, sites: String) {
        self.canDrive = canDrive
        self.vehicle = vehicle
        self.placement = placement
        self.hiredLoading = hiredLoading
        self.firmDays = firmDays
        self.budget = budget
        self.sites = sites
    }

    private enum CodingKeys: String, CodingKey {
        case canDrive
        case vehicle
        case placement
        case hiredLoading
        case firmDays
        case budget
        case sites
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.canDrive = try container.decodeIfPresent(Bool.self, forKey: .canDrive)
        self.vehicle = try container.decodeIfPresent(Bool.self, forKey: .vehicle)
        self.placement = try container.decodeIfPresent(Bool.self, forKey: .placement)
        self.hiredLoading = try container.decodeIfPresent(Bool.self, forKey: .hiredLoading)
        self.firmDays = try container.decodeIfPresent(Bool.self, forKey: .firmDays)
        self.budget = try container.decodeIfPresent(Money.self, forKey: .budget)
        self.sites = try container.decode(String.self, forKey: .sites)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(canDrive, forKey: .canDrive)
        try container.encode(vehicle, forKey: .vehicle)
        try container.encode(placement, forKey: .placement)
        try container.encode(hiredLoading, forKey: .hiredLoading)
        try container.encode(firmDays, forKey: .firmDays)
        try container.encode(budget, forKey: .budget)
        try container.encode(sites, forKey: .sites)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        if let v0 = self.budget {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/budget")
            }
        }
        do {
            let v0 = self.sites
            if v0.count < 64 {
                throw ValidationError(pointer: "/sites", keyword: "minLength", message: "expected at least 64 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/sites", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[a-f0-9]{64}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/sites", keyword: "pattern", message: "does not match pattern " + "^[a-f0-9]{64}$")
            }
        }
    }
}
