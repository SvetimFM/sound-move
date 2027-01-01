// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleMailFile.schema.json

import Foundation

/// Portable version 10 preserves explicitly reviewed mail steps alongside the itinerary. It contains no individual sender or forwarding answers.
public struct SeattleMailFile: Codable, Hashable, Sendable {
    /// Portable guide version.
    public let format: String
    /// Version 1 itinerary, optionally including the utility dates and checks introduced in version 7.
    public let move: SeattleBook
    /// Version 2 worksheets, when present.
    public let worksheets: SeattleWorksheets?
    /// Version 3 planning, when present.
    public let planning: SeattlePlanning?
    /// Version 4 method choices, when present.
    public let choices: SeattleChoices?
    /// Delivery reports from version 5, when present.
    public let deliveryReports: SeattleDeliveryReports?
    /// Version 6 crew logs, if any.
    public let shifts: [SeattleShift]
    /// Room checks for either home. Each has an independent identity.
    public let walks: [SeattleRental]
    /// Reviewed decisions linked to off-load pickup records.
    public let separate: [SeattleSeparate]
    /// Reviewed steps in post, senders, records order. All three correspond to the whole address reminder.
    public let mail: [MailReviewStep]

    public init(format: String, move: SeattleBook, worksheets: SeattleWorksheets?, planning: SeattlePlanning?, choices: SeattleChoices?, deliveryReports: SeattleDeliveryReports?, shifts: [SeattleShift], walks: [SeattleRental], separate: [SeattleSeparate], mail: [MailReviewStep]) {
        self.format = format
        self.move = move
        self.worksheets = worksheets
        self.planning = planning
        self.choices = choices
        self.deliveryReports = deliveryReports
        self.shifts = shifts
        self.walks = walks
        self.separate = separate
        self.mail = mail
    }

    private enum CodingKeys: String, CodingKey {
        case format
        case move
        case worksheets
        case planning
        case choices
        case deliveryReports
        case shifts
        case walks
        case separate
        case mail
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.format = try container.decode(String.self, forKey: .format)
        self.move = try container.decode(SeattleBook.self, forKey: .move)
        self.worksheets = try container.decodeIfPresent(SeattleWorksheets.self, forKey: .worksheets)
        self.planning = try container.decodeIfPresent(SeattlePlanning.self, forKey: .planning)
        self.choices = try container.decodeIfPresent(SeattleChoices.self, forKey: .choices)
        self.deliveryReports = try container.decodeIfPresent(SeattleDeliveryReports.self, forKey: .deliveryReports)
        self.shifts = try container.decode([SeattleShift].self, forKey: .shifts)
        self.walks = try container.decode([SeattleRental].self, forKey: .walks)
        self.separate = try container.decode([SeattleSeparate].self, forKey: .separate)
        self.mail = try container.decode([MailReviewStep].self, forKey: .mail)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(move, forKey: .move)
        try container.encode(worksheets, forKey: .worksheets)
        try container.encode(planning, forKey: .planning)
        try container.encode(choices, forKey: .choices)
        try container.encode(deliveryReports, forKey: .deliveryReports)
        try container.encode(shifts, forKey: .shifts)
        try container.encode(walks, forKey: .walks)
        try container.encode(separate, forKey: .separate)
        try container.encode(mail, forKey: .mail)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.format
            if v0.count < 16 {
                throw ValidationError(pointer: "/format", keyword: "minLength", message: "expected at least 16 character(s), got \(v0.count)")
            }
            if v0.count > 16 {
                throw ValidationError(pointer: "/format", keyword: "maxLength", message: "expected at most 16 character(s), got \(v0.count)")
            }
            if v0.range(of: "^homer[.]seattle/10$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/format", keyword: "pattern", message: "does not match pattern " + "^homer[.]seattle/10$")
            }
        }
        do {
            let v0 = self.move
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/move")
            }
        }
        if let v0 = self.worksheets {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/worksheets")
            }
        }
        if let v0 = self.planning {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/planning")
            }
        }
        if let v0 = self.choices {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/choices")
            }
        }
        if let v0 = self.deliveryReports {
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/deliveryReports")
            }
        }
        do {
            let v0 = self.shifts
            if v0.count < 0 {
                throw ValidationError(pointer: "/shifts", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 30 {
                throw ValidationError(pointer: "/shifts", keyword: "maxItems", message: "expected at most 30 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/shifts" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.walks
            if v0.count < 0 {
                throw ValidationError(pointer: "/walks", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 100 {
                throw ValidationError(pointer: "/walks", keyword: "maxItems", message: "expected at most 100 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/walks" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.separate
            if v0.count < 0 {
                throw ValidationError(pointer: "/separate", keyword: "minItems", message: "expected at least 0 item(s), got \(v0.count)")
            }
            if v0.count > 3000 {
                throw ValidationError(pointer: "/separate", keyword: "maxItems", message: "expected at most 3000 item(s), got \(v0.count)")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/separate" + "/\(i1)")
                    }
                }
            }
        }
        do {
            let v0 = self.mail
            if v0.count < 1 {
                throw ValidationError(pointer: "/mail", keyword: "minItems", message: "expected at least 1 item(s), got \(v0.count)")
            }
            if v0.count > 3 {
                throw ValidationError(pointer: "/mail", keyword: "maxItems", message: "expected at most 3 item(s), got \(v0.count)")
            }
            if Set(v0).count != v0.count {
                throw ValidationError(pointer: "/mail", keyword: "uniqueItems", message: "items must be unique")
            }
            for (i1, e1) in v0.enumerated() {
                do {
                    let v1 = e1
                    do {
                        try v1.validate()
                    } catch let error as ValidationError {
                        throw error.prefixed(with: "/mail" + "/\(i1)")
                    }
                }
            }
        }
    }
}
