import HomerContracts

/// Fix round 1 item 15 ("dates on the quote card in human form, not ISO"): a pickup/delivery
/// window as a reader would actually write it, not `YYYY-MM-DD` (which is for data, not for
/// reading). Deliberately has no `Foundation`/`Calendar`/`TimeZone` dependency at all - plain
/// integer arithmetic on `CalendarDate`'s own `year`/`month`/`day`, so there is no possible
/// timezone round-trip to get wrong (unlike converting through `Date` and back).
public enum HumanDateFormatting {
    private static let monthAbbreviations = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ]

    private static func monthAbbreviation(_ month: Int) -> String {
        guard (1...12).contains(month) else { return "" }
        return monthAbbreviations[month - 1]
    }

    private static func monthDay(_ date: CalendarDate) -> String {
        "\(monthAbbreviation(date.month)) \(date.day)"
    }

    /// "Nov 3, 2026" for a single day; "Nov 3-5, 2026" within one month; "Nov 3 - Dec 5, 2026"
    /// across months in the same year; "Dec 30, 2026 - Jan 2, 2027" across years.
    public static func humanDateRange(from earliestOn: CalendarDate, to latestOn: CalendarDate) -> String {
        if earliestOn == latestOn {
            return "\(monthDay(earliestOn)), \(earliestOn.year)"
        }
        if earliestOn.year == latestOn.year {
            if earliestOn.month == latestOn.month {
                return "\(monthAbbreviation(earliestOn.month)) \(earliestOn.day)\u{2013}\(latestOn.day), \(earliestOn.year)"
            }
            return "\(monthDay(earliestOn)) \u{2013} \(monthDay(latestOn)), \(earliestOn.year)"
        }
        return "\(monthDay(earliestOn)), \(earliestOn.year) \u{2013} \(monthDay(latestOn)), \(latestOn.year)"
    }
}
