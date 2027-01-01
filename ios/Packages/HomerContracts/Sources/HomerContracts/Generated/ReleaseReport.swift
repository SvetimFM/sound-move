// GENERATED FILE - do not edit.
// Source: schemas/common/ReleaseReport.schema.json

import Foundation

/// A resident's account of a delivery problem. All amounts are recollections at this point in time and are excluded from the ledger.
public struct ReleaseReport: Codable, Hashable, Sendable {
    /// What the resident observed. A delay or no reply is distinct from an explicit refusal.
    public let kind: ReleaseReportKind
    /// Optional public company name as reported.
    public let company: String?
    /// What the mover said the demand represents. Leave unknown if unclear or no amount is known.
    public let basis: ReleaseReportBasis
    /// Amount requested by the company, when known.
    public let demanded: Money?
    /// Amount the resident offered, possibly overlapping with payments.
    public let offered: Money?
    /// Amount the resident reports paying. Never added to payments.
    public let paid: Money?
    /// Private note. Leave out account details and access information.
    public let note: String?

    public init(kind: ReleaseReportKind, company: String?, basis: ReleaseReportBasis, demanded: Money?, offered: Money?, paid: Money?, note: String?) {
        self.kind = kind
        self.company = company
        self.basis = basis
        self.demanded = demanded
        self.offered = offered
        self.paid = paid
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case company
        case basis
        case demanded
        case offered
        case paid
        case note
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try container.decode(ReleaseReportKind.self, forKey: .kind)
        self.company = try container.decodeIfPresent(String.self, forKey: .company)
        self.basis = try container.decode(ReleaseReportBasis.self, forKey: .basis)
        self.demanded = try container.decodeIfPresent(Money.self, forKey: .demanded)
        self.offered = try container.decodeIfPresent(Money.self, forKey: .offered)
        self.paid = try container.decodeIfPresent(Money.self, forKey: .paid)
        self.note = try container.decodeIfPresent(String.self, forKey: .note)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(company, forKey: .company)
        try container.encode(basis, forKey: .basis)
        try container.encode(demanded, forKey: .demanded)
        try container.encode(offered, forKey: .offered)
        try container.encode(paid, forKey: .paid)
        try container.encode(note, forKey: .note)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.kind
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/kind")
            }
        }
        if let v0 = self.company {
            if v0.count < 1 {
                throw ValidationError(pointer: "/company", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 120 {
                throw ValidationError(pointer: "/company", keyword: "maxLength", message: "expected at most 120 character(s), got \(v0.count)")
            }
        }
        do {
            let v0 = self.basis
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/basis")
            }
        }
        if let v0 = self.demanded {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/demanded")
            }
        }
        if let v0 = self.offered {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/offered")
            }
        }
        if let v0 = self.paid {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/paid")
            }
        }
        if let v0 = self.note {
            if v0.count < 1 {
                throw ValidationError(pointer: "/note", keyword: "minLength", message: "expected at least 1 character(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/note", keyword: "maxLength", message: "expected at most 500 character(s), got \(v0.count)")
            }
        }
    }
}
