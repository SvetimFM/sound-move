// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistration.schema.json

import Foundation

/// A mover's federal registration, looked up from FMCSA by USDOT or MC number (POST /v1/lookups/fmcsa; docs/glossary.md, US moving terms: FMCSA, USDOT number, MC number, Carrier, Broker). Lets Homer tell a carrier apart from a broker and flag an unauthorized or out-of-service mover, for the on-device risk rules that consume it. Public registration data, not user data - no model ever sees this.
public struct VendorRegistration: Codable, Hashable, Sendable {
    /// Where this registration data came from: "fmcsa_qcmobile" is FMCSA's QCMobile API, and "fmcsa_open_data" is FMCSA's public tables on data.transportation.gov, which need no key.
    public let source: VendorRegistrationSource
    /// The carrier's USDOT number, as returned by FMCSA, digits only.
    public let usdot: String
    /// The carrier's legal registered name.
    public let legalName: String
    /// The carrier's alternative operating ("doing business as") name. Null when FMCSA has none on file.
    public let dbaName: String?
    /// The carrier or broker's MC (motor carrier operating authority) numbers. Empty when FMCSA has none on file (for example an intrastate-only carrier with a USDOT number but no interstate operating authority).
    public let mcNumbers: [String]
    /// Whether FMCSA currently allows this carrier to operate at all, independent of which specific authority kinds it holds.
    public let allowedToOperate: Bool
    /// A human-facing summary of `allowedToOperate` and the out-of-service flag together: "out_of_service" takes priority over "not_authorized" when both would otherwise apply, since an out-of-service order is the more specific and more urgent fact.
    public let operatingStatus: VendorRegistrationOperatingStatus
    /// This carrier or broker's status for each of the three FMCSA authority kinds, always exactly one entry per kind.
    public let authorities: [VendorRegistrationAuthority]
    /// Whether household goods appear in the FMCSA cargo list. Null when cargo information is unavailable. Confirm authorization for household goods separately.
    public let householdGoods: Bool?
    /// The date FMCSA issued an out-of-service order, when one is currently in effect. Null when the carrier is not out of service.
    public let outOfServiceOn: CalendarDate?
    /// FMCSA's safety rating for this carrier, as returned verbatim (for example "Satisfactory", "Conditional" or "Unsatisfactory"). Null when FMCSA has not rated this carrier.
    public let safetyRating: String?
    /// When this lookup was performed.
    public let checkedAt: Date

    public init(source: VendorRegistrationSource, usdot: String, legalName: String, dbaName: String?, mcNumbers: [String], allowedToOperate: Bool, operatingStatus: VendorRegistrationOperatingStatus, authorities: [VendorRegistrationAuthority], householdGoods: Bool?, outOfServiceOn: CalendarDate?, safetyRating: String?, checkedAt: Date) {
        self.source = source
        self.usdot = usdot
        self.legalName = legalName
        self.dbaName = dbaName
        self.mcNumbers = mcNumbers
        self.allowedToOperate = allowedToOperate
        self.operatingStatus = operatingStatus
        self.authorities = authorities
        self.householdGoods = householdGoods
        self.outOfServiceOn = outOfServiceOn
        self.safetyRating = safetyRating
        self.checkedAt = checkedAt
    }

    private enum CodingKeys: String, CodingKey {
        case source
        case usdot
        case legalName
        case dbaName
        case mcNumbers
        case allowedToOperate
        case operatingStatus
        case authorities
        case householdGoods
        case outOfServiceOn
        case safetyRating
        case checkedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.source = try container.decode(VendorRegistrationSource.self, forKey: .source)
        self.usdot = try container.decode(String.self, forKey: .usdot)
        self.legalName = try container.decode(String.self, forKey: .legalName)
        self.dbaName = try container.decodeIfPresent(String.self, forKey: .dbaName)
        self.mcNumbers = try container.decode([String].self, forKey: .mcNumbers)
        self.allowedToOperate = try container.decode(Bool.self, forKey: .allowedToOperate)
        self.operatingStatus = try container.decode(VendorRegistrationOperatingStatus.self, forKey: .operatingStatus)
        self.authorities = try container.decode([VendorRegistrationAuthority].self, forKey: .authorities)
        self.householdGoods = try container.decodeIfPresent(Bool.self, forKey: .householdGoods)
        self.outOfServiceOn = try container.decodeIfPresent(CalendarDate.self, forKey: .outOfServiceOn)
        self.safetyRating = try container.decodeIfPresent(String.self, forKey: .safetyRating)
        self.checkedAt = try container.decode(Date.self, forKey: .checkedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(source, forKey: .source)
        try container.encode(usdot, forKey: .usdot)
        try container.encode(legalName, forKey: .legalName)
        try container.encode(dbaName, forKey: .dbaName)
        try container.encode(mcNumbers, forKey: .mcNumbers)
        try container.encode(allowedToOperate, forKey: .allowedToOperate)
        try container.encode(operatingStatus, forKey: .operatingStatus)
        try container.encode(authorities, forKey: .authorities)
        try container.encode(householdGoods, forKey: .householdGoods)
        try container.encode(outOfServiceOn, forKey: .outOfServiceOn)
        try container.encode(safetyRating, forKey: .safetyRating)
        try container.encode(checkedAt, forKey: .checkedAt)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.source
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/source")
            }
        }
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
            let v0 = self.mcNumbers
            if v0.count > 50 {
                throw ValidationError(pointer: "/mcNumbers", keyword: "maxItems", message: "expected at most 50 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.range(of: "^[0-9]{1,8}$", options: .regularExpression) == nil {
                        throw ValidationError(pointer: "/mcNumbers" + "/\(i1)", keyword: "pattern", message: "does not match pattern " + "^[0-9]{1,8}$")
                    }
                }
            }
        }
        do {
            let v0 = self.operatingStatus
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/operatingStatus")
            }
        }
        do {
            let v0 = self.authorities
            if v0.count < 3 {
                throw ValidationError(pointer: "/authorities", keyword: "minItems", message: "expected at least 3 item(s), got \(v0.count)")
            }
            if v0.count > 3 {
                throw ValidationError(pointer: "/authorities", keyword: "maxItems", message: "expected at most 3 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/authorities" + "/\(i1)")
                    }
                }
            }
        }
        if let v0 = self.safetyRating {
            if v0.count < 1 {
                throw ValidationError(pointer: "/safetyRating", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/safetyRating", keyword: "maxLength", message: "expected at most 100 character(s), got \(v0.count)")
            }
        }
    }
}
