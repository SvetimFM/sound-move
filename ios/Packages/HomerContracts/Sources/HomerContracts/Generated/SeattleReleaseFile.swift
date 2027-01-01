// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleReleaseFile.schema.json

import Foundation

/// Portable version 5 adds release reports and their own contacts and outcomes. Only the sections previously used are carried over.
public struct SeattleReleaseFile: Codable, Hashable, Sendable {
    /// Portable guide version.
    public let format: String
    /// Unchanged version 1 records.
    public let move: SeattleBook
    /// Version 2 worksheets, when present.
    public let worksheets: SeattleWorksheets?
    /// Version 3 planning, when present.
    public let planning: SeattlePlanning?
    /// Version 4 method choices, when present.
    public let choices: SeattleChoices?
    /// Resident's delivery reports, in entry order.
    public let reports: [SeattleRelease]
    /// Follow-ups for the delivery reports only.
    public let contacts: [SeattleReleaseContact]
    /// Status and requested remedies for the delivery reports only.
    public let outcomes: [SeattleOutcome]

    public init(format: String, move: SeattleBook, worksheets: SeattleWorksheets?, planning: SeattlePlanning?, choices: SeattleChoices?, reports: [SeattleRelease], contacts: [SeattleReleaseContact], outcomes: [SeattleOutcome]) {
        self.format = format
        self.move = move
        self.worksheets = worksheets
        self.planning = planning
        self.choices = choices
        self.reports = reports
        self.contacts = contacts
        self.outcomes = outcomes
    }

    private enum CodingKeys: String, CodingKey {
        case format
        case move
        case worksheets
        case planning
        case choices
        case reports
        case contacts
        case outcomes
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.format = try container.decode(String.self, forKey: .format)
        self.move = try container.decode(SeattleBook.self, forKey: .move)
        self.worksheets = try container.decodeIfPresent(SeattleWorksheets.self, forKey: .worksheets)
        self.planning = try container.decodeIfPresent(SeattlePlanning.self, forKey: .planning)
        self.choices = try container.decodeIfPresent(SeattleChoices.self, forKey: .choices)
        self.reports = try container.decode([SeattleRelease].self, forKey: .reports)
        self.contacts = try container.decode([SeattleReleaseContact].self, forKey: .contacts)
        self.outcomes = try container.decode([SeattleOutcome].self, forKey: .outcomes)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(move, forKey: .move)
        try container.encode(worksheets, forKey: .worksheets)
        try container.encode(planning, forKey: .planning)
        try container.encode(choices, forKey: .choices)
        try container.encode(reports, forKey: .reports)
        try container.encode(contacts, forKey: .contacts)
        try container.encode(outcomes, forKey: .outcomes)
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
            if v0.range(of: "^homer[.]seattle/5$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/format", keyword: "pattern", message: "does not match pattern " + "^homer[.]seattle/5$")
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
