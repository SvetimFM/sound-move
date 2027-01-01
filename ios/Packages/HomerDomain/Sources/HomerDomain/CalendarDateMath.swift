import Foundation
import HomerContracts

/// Calendar-day arithmetic for `CalendarDate` (a y/m/d civil date with no time or timezone
/// component - `HomerContracts`'s own doc comment). `CalendarDate` itself has no day-math of its
/// own, so this is the one place HomerDomain does it (`PackingTimelineBuilder`'s dated checklist),
/// built on `Foundation.Calendar` in a fixed UTC Gregorian configuration - never the device's own
/// calendar/timezone - so this is deterministic regardless of where or when it runs.
enum CalendarDateMath {
    private static var utcGregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private static func asDate(_ calendarDate: CalendarDate) -> Date? {
        utcGregorian.date(
            from: DateComponents(year: calendarDate.year, month: calendarDate.month, day: calendarDate.day),
        )
    }

    private static func asCalendarDate(_ date: Date) -> CalendarDate? {
        let components = utcGregorian.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, let month = components.month, let day = components.day else {
            return nil
        }
        return CalendarDate(year: year, month: month, day: day)
    }

    static func isReal(_ value: CalendarDate) -> Bool {
        guard (1...9999).contains(value.year), (1...12).contains(value.month), (1...31).contains(value.day),
              let date = asDate(value) else { return false }
        return asCalendarDate(date) == value
    }

    /// Clamp to the last real day in the target month. The base is the
    /// confirmed service day, not a guessed completion or a fixed duration.
    static func addingMonths(_ months: Int, to value: CalendarDate) throws -> CalendarDate {
        guard (1...120).contains(months), isReal(value), let start = asDate(value),
              let end = utcGregorian.date(byAdding: .month, value: months, to: start),
              let day = asCalendarDate(end), isReal(day) else { throw HomeRecordError.invalidDate }
        return day
    }

    /// The number of whole calendar days from `from` to `to` (negative when `to` is earlier).
    /// `0` on the rare case the underlying `Calendar` can't represent one of these dates (never
    /// true for a date that came from decoding real JSON, which already validated year/month/day -
    /// see `CalendarDate.parse`) - a safe, inert fallback rather than a crash.
    static func daysBetween(_ from: CalendarDate, _ to: CalendarDate) -> Int {
        guard let fromDate = asDate(from), let toDate = asDate(to) else { return 0 }
        return utcGregorian.dateComponents([.day], from: fromDate, to: toDate).day ?? 0
    }

    /// `date` plus `days` calendar days (negative to go backward). Returns `date` unchanged on
    /// the same never-expected-in-practice failure `daysBetween` guards against.
    static func addingDays(_ days: Int, to date: CalendarDate) -> CalendarDate {
        guard let base = asDate(date), let shifted = utcGregorian.date(byAdding: .day, value: days, to: base),
            let result = asCalendarDate(shifted)
        else {
            return date
        }
        return result
    }
}
