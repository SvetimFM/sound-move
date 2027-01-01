// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePlanning.schema.json

import Foundation

/// Additional household working records. Keep only the current option, group membership and sticker assignment.
public struct SeattlePlanning: Codable, Hashable, Sendable {
    /// Current working option. Linked amounts belong to the records that describe them, never to a new payment.
    public let costs: [SeattleCost]
    /// A loose inventory line with more than one piece. Its recorded volume and weight are totals for the whole group.
    public let groups: [SeattleGroup]
    /// Exact custody counts for a grouped line at pickup or delivery.
    public let counts: [SeattleCount]
    /// Canonical printed sticker numbers, separate from contact details and warehouse access credentials.
    public let stickers: [SeattleStickers]
    /// Business details only. This is a prospective provider and does not carry operating authority or identity verification.
    public let leads: [SeattleLead]
    /// Manual follow-up log. No sent message, receipt, phone number, request text or authority claim.
    public let contacts: [SeattleContact]

    public init(costs: [SeattleCost], groups: [SeattleGroup], counts: [SeattleCount], stickers: [SeattleStickers], leads: [SeattleLead], contacts: [SeattleContact]) {
        self.costs = costs
        self.groups = groups
        self.counts = counts
        self.stickers = stickers
        self.leads = leads
        self.contacts = contacts
    }

    private enum CodingKeys: String, CodingKey {
        case costs
        case groups
        case counts
        case stickers
        case leads
        case contacts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.costs = try container.decode([SeattleCost].self, forKey: .costs)
        self.groups = try container.decode([SeattleGroup].self, forKey: .groups)
        self.counts = try container.decode([SeattleCount].self, forKey: .counts)
        self.stickers = try container.decode([SeattleStickers].self, forKey: .stickers)
        self.leads = try container.decode([SeattleLead].self, forKey: .leads)
        self.contacts = try container.decode([SeattleContact].self, forKey: .contacts)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(costs, forKey: .costs)
        try container.encode(groups, forKey: .groups)
        try container.encode(counts, forKey: .counts)
        try container.encode(stickers, forKey: .stickers)
        try container.encode(leads, forKey: .leads)
        try container.encode(contacts, forKey: .contacts)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.costs
            if v0.count > 24 {
                throw ValidationError(pointer: "/costs", keyword: "maxItems", message: "expected at most 24 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/costs" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.groups
            if v0.count > 1000 {
                throw ValidationError(pointer: "/groups", keyword: "maxItems", message: "expected at most 1000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/groups" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.counts
            if v0.count > 3000 {
                throw ValidationError(pointer: "/counts", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/counts" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.stickers
            if v0.count > 1000 {
                throw ValidationError(pointer: "/stickers", keyword: "maxItems", message: "expected at most 1000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/stickers" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.leads
            if v0.count > 100 {
                throw ValidationError(pointer: "/leads", keyword: "maxItems", message: "expected at most 100 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/leads" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.contacts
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
    }
}
