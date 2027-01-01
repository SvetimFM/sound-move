// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleDecisionFile.schema.json

import Foundation

/// Portable version 4, adding reviewed method preferences. Earlier file formats remain readable.
public struct SeattleDecisionFile: Codable, Hashable, Sendable {
    /// Portable guide version.
    public let format: String
    /// Unchanged version 1 move.
    public let move: SeattleBook
    /// Version 2 worksheets.
    public let worksheets: SeattleWorksheets
    /// Options, group counts and follow-up.
    public let planning: SeattlePlanning
    /// Answers confirmed on the method comparison.
    public let choices: SeattleChoices

    public init(format: String, move: SeattleBook, worksheets: SeattleWorksheets, planning: SeattlePlanning, choices: SeattleChoices) {
        self.format = format
        self.move = move
        self.worksheets = worksheets
        self.planning = planning
        self.choices = choices
    }

    private enum CodingKeys: String, CodingKey {
        case format
        case move
        case worksheets
        case planning
        case choices
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.format = try container.decode(String.self, forKey: .format)
        self.move = try container.decode(SeattleBook.self, forKey: .move)
        self.worksheets = try container.decode(SeattleWorksheets.self, forKey: .worksheets)
        self.planning = try container.decode(SeattlePlanning.self, forKey: .planning)
        self.choices = try container.decode(SeattleChoices.self, forKey: .choices)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(move, forKey: .move)
        try container.encode(worksheets, forKey: .worksheets)
        try container.encode(planning, forKey: .planning)
        try container.encode(choices, forKey: .choices)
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
            if v0.range(of: "^homer[.]seattle/4$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/format", keyword: "pattern", message: "does not match pattern " + "^homer[.]seattle/4$")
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
        do {
            let v0 = self.worksheets
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/worksheets")
            }
        }
        do {
            let v0 = self.planning
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/planning")
            }
        }
        do {
            let v0 = self.choices
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/choices")
            }
        }
    }
}
