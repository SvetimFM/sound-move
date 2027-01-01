// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverRecord.schema.json

import Foundation

/// A mover's public federal record, read from FMCSA's open data through Swytchcode.
public struct MoverRecord: Codable, Hashable, Sendable {
    /// USDOT number, digits only.
    public let usdot: String
    /// Registered legal name.
    public let legalName: String
    /// Other name it does business under. Null when none is on file.
    public let dbaName: String?
    /// Whether the registration is active.
    public let active: Bool
    /// Whether the active authority is as a carrier, a broker or both. `none` means no active interstate authority was found.
    public let role: MoverRecordRole
    /// Whether it is authorized to carry household goods. Null when the record does not say.
    public let householdGoods: Bool?
    /// Whether liability insurance is on file. Null when the record does not say.
    public let insuranceOnFile: Bool?
    /// The office phone number on the federal record, digits only with no country code. The only number Homer suggests calling.
    public let phone: String?
    /// City and state of the office on record.
    public let city: String?
    /// Trucks and tractors reported. Null when not reported.
    public let powerUnits: Int?
    /// When the registration was first added. Null when unknown.
    public let registeredOn: CalendarDate?
    /// When this was looked up.
    public let checkedAt: Date

    public init(usdot: String, legalName: String, dbaName: String?, active: Bool, role: MoverRecordRole, householdGoods: Bool?, insuranceOnFile: Bool?, phone: String?, city: String?, powerUnits: Int?, registeredOn: CalendarDate?, checkedAt: Date) {
        self.usdot = usdot
        self.legalName = legalName
        self.dbaName = dbaName
        self.active = active
        self.role = role
        self.householdGoods = householdGoods
        self.insuranceOnFile = insuranceOnFile
        self.phone = phone
        self.city = city
        self.powerUnits = powerUnits
        self.registeredOn = registeredOn
        self.checkedAt = checkedAt
    }

    private enum CodingKeys: String, CodingKey {
        case usdot
        case legalName
        case dbaName
        case active
        case role
        case householdGoods
        case insuranceOnFile
        case phone
        case city
        case powerUnits
        case registeredOn
        case checkedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.usdot = try container.decode(String.self, forKey: .usdot)
        self.legalName = try container.decode(String.self, forKey: .legalName)
        self.dbaName = try container.decodeIfPresent(String.self, forKey: .dbaName)
        self.active = try container.decode(Bool.self, forKey: .active)
        self.role = try container.decode(MoverRecordRole.self, forKey: .role)
        self.householdGoods = try container.decodeIfPresent(Bool.self, forKey: .householdGoods)
        self.insuranceOnFile = try container.decodeIfPresent(Bool.self, forKey: .insuranceOnFile)
        self.phone = try container.decodeIfPresent(String.self, forKey: .phone)
        self.city = try container.decodeIfPresent(String.self, forKey: .city)
        self.powerUnits = try container.decodeIfPresent(Int.self, forKey: .powerUnits)
        self.registeredOn = try container.decodeIfPresent(CalendarDate.self, forKey: .registeredOn)
        self.checkedAt = try container.decode(Date.self, forKey: .checkedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(usdot, forKey: .usdot)
        try container.encode(legalName, forKey: .legalName)
        try container.encode(dbaName, forKey: .dbaName)
        try container.encode(active, forKey: .active)
        try container.encode(role, forKey: .role)
        try container.encode(householdGoods, forKey: .householdGoods)
        try container.encode(insuranceOnFile, forKey: .insuranceOnFile)
        try container.encode(phone, forKey: .phone)
        try container.encode(city, forKey: .city)
        try container.encode(powerUnits, forKey: .powerUnits)
        try container.encode(registeredOn, forKey: .registeredOn)
        try container.encode(checkedAt, forKey: .checkedAt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.usdot
            if v0.range(of: "^[0-9]{1,8}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/usdot", keyword: "pattern", message: "does not match pattern " + "^[0-9]{1,8}$")
            }
        }
        do {
            let v0 = self.legalName
            if v0.count < 1 {
                throw ValidationError(pointer: "/legalName", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/legalName", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.dbaName {
            if v0.count < 1 {
                throw ValidationError(pointer: "/dbaName", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/dbaName", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.role
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/role")
            }
        }
        if let v0 = self.phone {
            if v0.count < 1 {
                throw ValidationError(pointer: "/phone", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 20 {
                throw ValidationError(pointer: "/phone", keyword: "maxLength", message: "expected at most 20 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.city {
            if v0.count < 1 {
                throw ValidationError(pointer: "/city", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 200 {
                throw ValidationError(pointer: "/city", keyword: "maxLength", message: "expected at most 200 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.powerUnits {
            if v0 < 0 {
                throw ValidationError(pointer: "/powerUnits", keyword: "minimum", message: "must be >= 0, got \(v0)")
            }
            if v0 > 1000000 {
                throw ValidationError(pointer: "/powerUnits", keyword: "maximum", message: "must be <= 1000000, got \(v0)")
            }
        }
    }
}
