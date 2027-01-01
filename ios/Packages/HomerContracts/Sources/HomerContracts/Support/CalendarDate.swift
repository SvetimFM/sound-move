import Foundation

/// A calendar date with no time or timezone component, matching JSON Schema's `date` format
/// (`YYYY-MM-DD`). Used for fields that end in `On` (`earliestOn`, `latestOn`): a move's dates
/// are calendar days in the home's timezone, not instants, so this is a distinct type from
/// `Date` rather than a `Date` at midnight.
public struct CalendarDate: Codable, Hashable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let parsed = CalendarDate.parse(raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date: \(raw)")
        }
        self = parsed
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    private static func parse(_ raw: String) -> CalendarDate? {
        guard raw.count == 10 else { return nil }
        let parts = raw.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
            let year = Int(parts[0]), parts[0].count == 4,
            let month = Int(parts[1]), parts[1].count == 2, (1...12).contains(month),
            let day = Int(parts[2]), parts[2].count == 2,
            (1...daysInMonth(year: year, month: month)).contains(day)
        else {
            return nil
        }
        return CalendarDate(year: year, month: month, day: day)
    }

    /// Gregorian leap years: divisible by 4, except century years (divisible by 100) unless
    /// also divisible by 400 - so 2000 and 2028 are leap, but 1900 and 2026 are not.
    private static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    private static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        case 2: return isLeapYear(year) ? 29 : 28
        default: return 0
        }
    }
}
