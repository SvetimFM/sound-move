// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleGuide.schema.json

import Foundation

/// Portable guide version 2 encloses a complete, unchanged version 1 move. File identifiers never name household records.
public struct SeattleGuide: Codable, Hashable, Sendable {
    /// Open file version.
    public let format: String
    /// Core itinerary and ledger.
    public let move: SeattleBook
    /// Supplementary records.
    public let worksheets: SeattleWorksheets

    public init(format: String, move: SeattleBook, worksheets: SeattleWorksheets) {
        self.format = format
        self.move = move
        self.worksheets = worksheets
    }

    private enum CodingKeys: String, CodingKey {
        case format
        case move
        case worksheets
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.format = try container.decode(String.self, forKey: .format)
        self.move = try container.decode(SeattleBook.self, forKey: .move)
        self.worksheets = try container.decode(SeattleWorksheets.self, forKey: .worksheets)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(move, forKey: .move)
        try container.encode(worksheets, forKey: .worksheets)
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
            if v0.range(of: "^homer[.]seattle/2$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/format", keyword: "pattern", message: "does not match pattern " + "^homer[.]seattle/2$")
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
    }
}
