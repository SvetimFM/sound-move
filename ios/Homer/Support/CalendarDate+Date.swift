import Foundation
import HomerContracts

extension CalendarDate {
    /// Builds a `CalendarDate` from the picked `Date`, using the device's current calendar.
    /// `docs/architecture/domain-model.md` calls for a home's own timezone eventually; Phase 1a
    /// has no timezone on a home yet; the device's calendar is a reasonable stand-in until it
    /// does.
    init(_ date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: components.year ?? 1970, month: components.month ?? 1, day: components.day ?? 1)
    }

    /// For display only (`DateFormatter`, etc). Midnight in the given calendar's time zone.
    func asDate(calendar: Calendar = .current) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components) ?? Date()
    }
}
