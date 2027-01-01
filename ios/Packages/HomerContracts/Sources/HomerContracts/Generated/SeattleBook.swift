// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleBook.schema.json

import Foundation

/// User-carried offline Seattle guide copy. Check all references and review with a person before importing into a new move.
public struct SeattleBook: Codable, Hashable, Sendable {
    /// Version for this open file format.
    public let format: String
    /// Fictional demonstration, excluded from household import.
    public let demo: Bool
    /// City and date choices.
    public let profile: SeattleProfile
    /// Current phase.
    public let stage: SeattleBookStage
    /// Chosen reference offer within the file.
    public let selected: UUID?
    /// Offers and revisions in entry order.
    public let offers: [SeattleOffer]
    /// Personal checks in entry order.
    public let checks: [SeattleCheck]
    /// Reservations and reminders in entry order.
    public let bookings: [SeattleBooking]
    /// Checked tasks. References are local to the file.
    public let done: [String]
    /// Tagged pieces, including excluded ones.
    public let items: [SeattlePiece]
    /// Timed notes from pickup and delivery.
    public let journal: [SeattleJournal]
    /// All ledger entries in entry order.
    public let entries: [SeattleCharge]
    /// Custody observations in entry order.
    public let conditions: [SeattleObservation]
    /// Reported outcomes in entry order.
    public let updates: [SeattleOutcome]

    public init(format: String, demo: Bool, profile: SeattleProfile, stage: SeattleBookStage, selected: UUID?, offers: [SeattleOffer], checks: [SeattleCheck], bookings: [SeattleBooking], done: [String], items: [SeattlePiece], journal: [SeattleJournal], entries: [SeattleCharge], conditions: [SeattleObservation], updates: [SeattleOutcome]) {
        self.format = format
        self.demo = demo
        self.profile = profile
        self.stage = stage
        self.selected = selected
        self.offers = offers
        self.checks = checks
        self.bookings = bookings
        self.done = done
        self.items = items
        self.journal = journal
        self.entries = entries
        self.conditions = conditions
        self.updates = updates
    }

    private enum CodingKeys: String, CodingKey {
        case format
        case demo
        case profile
        case stage
        case selected
        case offers
        case checks
        case bookings
        case done
        case items
        case journal
        case entries
        case conditions
        case updates
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.format = try container.decode(String.self, forKey: .format)
        self.demo = try container.decode(Bool.self, forKey: .demo)
        self.profile = try container.decode(SeattleProfile.self, forKey: .profile)
        self.stage = try container.decode(SeattleBookStage.self, forKey: .stage)
        if let selectedString = try container.decodeIfPresent(String.self, forKey: .selected) {
            guard let selectedValue = UUID(uuidString: selectedString) else {
                throw DecodingError.dataCorruptedError(forKey: .selected, in: container, debugDescription: "Invalid UUID string for selected")
            }
            self.selected = selectedValue
        } else {
            self.selected = nil
        }
        self.offers = try container.decode([SeattleOffer].self, forKey: .offers)
        self.checks = try container.decode([SeattleCheck].self, forKey: .checks)
        self.bookings = try container.decode([SeattleBooking].self, forKey: .bookings)
        self.done = try container.decode([String].self, forKey: .done)
        self.items = try container.decode([SeattlePiece].self, forKey: .items)
        self.journal = try container.decode([SeattleJournal].self, forKey: .journal)
        self.entries = try container.decode([SeattleCharge].self, forKey: .entries)
        self.conditions = try container.decode([SeattleObservation].self, forKey: .conditions)
        self.updates = try container.decode([SeattleOutcome].self, forKey: .updates)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(demo, forKey: .demo)
        try container.encode(profile, forKey: .profile)
        try container.encode(stage, forKey: .stage)
        try container.encode(selected?.uuidString.lowercased(), forKey: .selected)
        try container.encode(offers, forKey: .offers)
        try container.encode(checks, forKey: .checks)
        try container.encode(bookings, forKey: .bookings)
        try container.encode(done, forKey: .done)
        try container.encode(items, forKey: .items)
        try container.encode(journal, forKey: .journal)
        try container.encode(entries, forKey: .entries)
        try container.encode(conditions, forKey: .conditions)
        try container.encode(updates, forKey: .updates)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.format
            if v0.count < 15 {
                throw ValidationError(pointer: "/format", keyword: "minLength", message: "expected at least 15 character(s), got \(v0.count)")
            }
            if v0.count > 15 {
                throw ValidationError(pointer: "/format", keyword: "maxLength", message: "expected at most 15 character(s), got \(v0.count)")
            }
            if v0.range(of: "^homer[.]seattle/1$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/format", keyword: "pattern", message: "does not match pattern " + "^homer[.]seattle/1$")
            }
        }
        do {
            let v0 = self.profile
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/profile")
            }
        }
        do {
            let v0 = self.stage
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/stage")
            }
        }
        do {
            let v0 = self.offers
            if v0.count > 40 {
                throw ValidationError(pointer: "/offers", keyword: "maxItems", message: "expected at most 40 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/offers" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.checks
            if v0.count > 240 {
                throw ValidationError(pointer: "/checks", keyword: "maxItems", message: "expected at most 240 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/checks" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.bookings
            if v0.count > 300 {
                throw ValidationError(pointer: "/bookings", keyword: "maxItems", message: "expected at most 300 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/bookings" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.done
            if v0.count > 500 {
                throw ValidationError(pointer: "/done", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/done", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    if v1.count < 1 {
                        throw ValidationError(pointer: "/done" + "/\(i1)", keyword: "minLength", message: "expected at least 1 character(s), got \(v1.count)")
                    }
                    if v1.count > 90 {
                        throw ValidationError(pointer: "/done" + "/\(i1)", keyword: "maxLength", message: "expected at most 90 character(s), got \(v1.count)")
                    }
                    if v1.range(of: "^[a-z0-9_-]+$", options: .regularExpression) == nil {
                        throw ValidationError(pointer: "/done" + "/\(i1)", keyword: "pattern", message: "does not match pattern " + "^[a-z0-9_-]+$")
                    }
                }
            }
        }
        do {
            let v0 = self.items
            if v0.count > 1000 {
                throw ValidationError(pointer: "/items", keyword: "maxItems", message: "expected at most 1000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/items" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.journal
            if v0.count > 500 {
                throw ValidationError(pointer: "/journal", keyword: "maxItems", message: "expected at most 500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/journal" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.entries
            if v0.count > 1000 {
                throw ValidationError(pointer: "/entries", keyword: "maxItems", message: "expected at most 1000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/entries" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.conditions
            if v0.count > 3000 {
                throw ValidationError(pointer: "/conditions", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/conditions" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.updates
            if v0.count > 1500 {
                throw ValidationError(pointer: "/updates", keyword: "maxItems", message: "expected at most 1500 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/updates" + "/\(i1)")
                    }
                }
            }
        }
    }
}
