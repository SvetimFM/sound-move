// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleDeliveryReports.schema.json

import Foundation

/// Release records in a later portable format.
public struct SeattleDeliveryReports: Codable, Hashable, Sendable {
    /// Resident's delivery reports, in entry order.
    public let reports: [SeattleRelease]
    /// Follow-ups for the delivery reports only.
    public let contacts: [SeattleReleaseContact]
    /// Status and requested remedies for the delivery reports only.
    public let outcomes: [SeattleOutcome]

    public init(reports: [SeattleRelease], contacts: [SeattleReleaseContact], outcomes: [SeattleOutcome]) {
        self.reports = reports
        self.contacts = contacts
        self.outcomes = outcomes
    }

    private enum CodingKeys: String, CodingKey {
        case reports
        case contacts
        case outcomes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.reports = try container.decode([SeattleRelease].self, forKey: .reports)
        self.contacts = try container.decode([SeattleReleaseContact].self, forKey: .contacts)
        self.outcomes = try container.decode([SeattleOutcome].self, forKey: .outcomes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(reports, forKey: .reports)
        try container.encode(contacts, forKey: .contacts)
        try container.encode(outcomes, forKey: .outcomes)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.reports
            if v0.count < 1 {
                throw ValidationError(pointer: "/reports", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/reports", keyword: "maxItems", message: "expected at most 100 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/reports" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.contacts
            if v0.count < 0 {
                throw ValidationError(pointer: "/contacts", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/contacts", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/contacts" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.outcomes
            if v0.count < 0 {
                throw ValidationError(pointer: "/outcomes", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 500 {
                throw ValidationError(pointer: "/outcomes", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/outcomes" + "/\(i1)")
                    }
                }
            }
        }
    }
}
