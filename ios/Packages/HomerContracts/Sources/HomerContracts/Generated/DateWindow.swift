// GENERATED FILE - do not edit.
// Source: schemas/common/DateWindow.schema.json

import Foundation

/// A range of calendar dates a move might happen in, with how firm that range is. Used wherever a date is estimated rather than fixed.
public struct DateWindow: Codable, Hashable, Sendable {
    /// The earliest date the window allows, in the home's local timezone.
    public let earliestOn: CalendarDate
    /// The latest date the window allows, in the home's local timezone. Equal to `earliestOn` when the date is fixed.
    public let latestOn: CalendarDate
    /// How firm the window is. `exact` means the date cannot move, `flexible` means it can shift within or beyond the window, and `unknown` means flexibility has not been recorded yet.
    public let flexibility: DateWindowFlexibility

    public init(earliestOn: CalendarDate, latestOn: CalendarDate, flexibility: DateWindowFlexibility) {
        self.earliestOn = earliestOn
        self.latestOn = latestOn
        self.flexibility = flexibility
    }

    private enum CodingKeys: String, CodingKey {
        case earliestOn
        case latestOn
        case flexibility
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.earliestOn = try container.decode(CalendarDate.self, forKey: .earliestOn)
        self.latestOn = try container.decode(CalendarDate.self, forKey: .latestOn)
        self.flexibility = try container.decode(DateWindowFlexibility.self, forKey: .flexibility)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(earliestOn, forKey: .earliestOn)
        try container.encode(latestOn, forKey: .latestOn)
        try container.encode(flexibility, forKey: .flexibility)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.flexibility
            do {
                try v0.validate()
            } catch let error as ValidationError {
                throw error.prefixed(with: "/flexibility")
            }
        }
    }
}
