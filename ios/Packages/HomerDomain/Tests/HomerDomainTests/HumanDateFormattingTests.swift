import Testing

import HomerContracts
@testable import HomerDomain

// MARK: - Fix round 1 item 15: dates on the quote card in human form, not ISO

@Test func humanDateRangeRendersASingleDay() {
    let date = CalendarDate(year: 2026, month: 11, day: 3)
    #expect(HumanDateFormatting.humanDateRange(from: date, to: date) == "Nov 3, 2026")
}

@Test func humanDateRangeRendersAWithinMonthRangeWithTheExampleFromTheBrief() {
    let earliest = CalendarDate(year: 2026, month: 11, day: 3)
    let latest = CalendarDate(year: 2026, month: 11, day: 5)
    #expect(HumanDateFormatting.humanDateRange(from: earliest, to: latest) == "Nov 3\u{2013}5, 2026")
}

@Test func humanDateRangeRendersACrossMonthRangeInTheSameYear() {
    let earliest = CalendarDate(year: 2026, month: 11, day: 28)
    let latest = CalendarDate(year: 2026, month: 12, day: 2)
    #expect(HumanDateFormatting.humanDateRange(from: earliest, to: latest) == "Nov 28 \u{2013} Dec 2, 2026")
}

@Test func humanDateRangeRendersACrossYearRange() {
    let earliest = CalendarDate(year: 2026, month: 12, day: 30)
    let latest = CalendarDate(year: 2027, month: 1, day: 2)
    #expect(HumanDateFormatting.humanDateRange(from: earliest, to: latest) == "Dec 30, 2026 \u{2013} Jan 2, 2027")
}

@Test func humanDateRangeNeverProducesAnIsoDateString() {
    let earliest = CalendarDate(year: 2026, month: 11, day: 3)
    let latest = CalendarDate(year: 2026, month: 11, day: 5)
    let rendered = HumanDateFormatting.humanDateRange(from: earliest, to: latest)
    #expect(!rendered.contains("2026-11"))
}
