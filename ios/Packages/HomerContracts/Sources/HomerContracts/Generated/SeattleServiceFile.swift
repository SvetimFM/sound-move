// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleServiceFile.schema.json

import Foundation

/// Portable version 7 adds old and new utility date kinds and checks. Use only for copies with those records.
public struct SeattleServiceFile: Codable, Hashable, Sendable {
    /// Portable guide version.
    public let format: String
    /// Version 1 itinerary with side-specific utility date kinds and task keys.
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

    public init(format: String, move: SeattleBook, worksheets: SeattleWorksheets?, planning: SeattlePlanning?, choices: SeattleChoices?, deliveryReports: SeattleDeliveryReports?, shifts: [SeattleShift]) {
        self.format = format
        self.move = move
        self.worksheets = worksheets
        self.planning = planning
        self.choices = choices
        self.deliveryReports = deliveryReports
        self.shifts = shifts
    }

    private enum CodingKeys: String, CodingKey {
        case format
        case move
        case worksheets
        case planning
        case choices
        case deliveryReports
        case shifts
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
            if v0.range(of: "^homer[.]seattle/7$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/format", keyword: "pattern", message: "does not match pattern " + "^homer[.]seattle/7$")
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
    }
}
