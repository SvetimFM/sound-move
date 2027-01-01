// GENERATED FILE - do not edit.
// Source: schemas/common/MoveTerms.schema.json

import Foundation

/// Terms entered or explicitly confirmed by a person. Unknown amounts and dates are null.
public struct MoveTerms: Codable, Hashable, Sendable {
    /// Name on the offer.
    public let vendor: String
    /// Role represented to the user.
    public let role: VendorRole
    /// The company expected to take custody.
    public let carrier: String?
    /// Permit, USDOT or MC printed on the offer.
    public let identifier: String?
    /// How the mover priced this offer.
    public let quoteType: QuoteType
    /// Written or represented total.
    public let total: Money?
    /// Requested deposit, separate from payments.
    public let deposit: Money?
    /// Pickup window.
    public let pickup: DateWindow?
    /// Delivery window.
    public let delivery: DateWindow?
    /// Stated loss and damage protection.
    public let valuation: ValuationType
    /// Last stated cancellation date.
    public let cancellationOn: CalendarDate?
    /// Notes about services, exclusions and cancellation.
    public let terms: String?
    /// User has a written estimate.
    public let written: Bool
    /// The mover surveyed the belongings.
    public let surveyed: Bool
    /// Mover requires cash only.
    public let cashOnly: Bool
    /// User noticed blank fields in documents to sign.
    public let blankFields: Bool

    public init(vendor: String, role: VendorRole, carrier: String?, identifier: String?, quoteType: QuoteType, total: Money?, deposit: Money?, pickup: DateWindow?, delivery: DateWindow?, valuation: ValuationType, cancellationOn: CalendarDate?, terms: String?, written: Bool, surveyed: Bool, cashOnly: Bool, blankFields: Bool) {
        self.vendor = vendor
        self.role = role
        self.carrier = carrier
        self.identifier = identifier
        self.quoteType = quoteType
        self.total = total
        self.deposit = deposit
        self.pickup = pickup
        self.delivery = delivery
        self.valuation = valuation
        self.cancellationOn = cancellationOn
        self.terms = terms
        self.written = written
        self.surveyed = surveyed
        self.cashOnly = cashOnly
        self.blankFields = blankFields
    }

    private enum CodingKeys: String, CodingKey {
        case vendor
        case role
        case carrier
        case identifier
        case quoteType
        case total
        case deposit
        case pickup
        case delivery
        case valuation
        case cancellationOn
        case terms
        case written
        case surveyed
        case cashOnly
        case blankFields
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.vendor = try container.decode(String.self, forKey: .vendor)
        self.role = try container.decode(VendorRole.self, forKey: .role)
        self.carrier = try container.decodeIfPresent(String.self, forKey: .carrier)
        self.identifier = try container.decodeIfPresent(String.self, forKey: .identifier)
        self.quoteType = try container.decode(QuoteType.self, forKey: .quoteType)
        self.total = try container.decodeIfPresent(Money.self, forKey: .total)
        self.deposit = try container.decodeIfPresent(Money.self, forKey: .deposit)
        self.pickup = try container.decodeIfPresent(DateWindow.self, forKey: .pickup)
        self.delivery = try container.decodeIfPresent(DateWindow.self, forKey: .delivery)
        self.valuation = try container.decode(ValuationType.self, forKey: .valuation)
        self.cancellationOn = try container.decodeIfPresent(CalendarDate.self, forKey: .cancellationOn)
        self.terms = try container.decodeIfPresent(String.self, forKey: .terms)
        self.written = try container.decode(Bool.self, forKey: .written)
        self.surveyed = try container.decode(Bool.self, forKey: .surveyed)
        self.cashOnly = try container.decode(Bool.self, forKey: .cashOnly)
        self.blankFields = try container.decode(Bool.self, forKey: .blankFields)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(vendor, forKey: .vendor)
        try container.encode(role, forKey: .role)
        try container.encode(carrier, forKey: .carrier)
        try container.encode(identifier, forKey: .identifier)
        try container.encode(quoteType, forKey: .quoteType)
        try container.encode(total, forKey: .total)
        try container.encode(deposit, forKey: .deposit)
        try container.encode(pickup, forKey: .pickup)
        try container.encode(delivery, forKey: .delivery)
        try container.encode(valuation, forKey: .valuation)
        try container.encode(cancellationOn, forKey: .cancellationOn)
        try container.encode(terms, forKey: .terms)
        try container.encode(written, forKey: .written)
        try container.encode(surveyed, forKey: .surveyed)
        try container.encode(cashOnly, forKey: .cashOnly)
        try container.encode(blankFields, forKey: .blankFields)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.vendor
            if v0.count < 1 {
                throw ValidationError(pointer: "/vendor", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/vendor", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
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
        if let v0 = self.carrier {
            if v0.count < 1 {
                throw ValidationError(pointer: "/carrier", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 160 {
                throw ValidationError(pointer: "/carrier", keyword: "maxLength", message: "expected at most 160 character(s), got \(v0.count)")
            }
        }
        if let v0 = self.identifier {
            if v0.count < 1 {
                throw ValidationError(pointer: "/identifier", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 64 {
                throw ValidationError(pointer: "/identifier", keyword: "maxLength", message: "expected at most 64 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.quoteType
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/quoteType")
            }
        }
        if let v0 = self.total {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/total")
            }
        }
        if let v0 = self.deposit {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/deposit")
            }
        }
        if let v0 = self.pickup {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/pickup")
            }
        }
        if let v0 = self.delivery {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/delivery")
            }
        }
        do {
            let v0 = self.valuation
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/valuation")
            }
        }
        if let v0 = self.terms {
            if v0.count < 1 {
                throw ValidationError(pointer: "/terms", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 600 {
                throw ValidationError(pointer: "/terms", keyword: "maxLength", message: "expected at most 600 character(s), got \(v0.count)")
            }
        }
    }
}
