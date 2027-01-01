import Foundation
import Testing

@testable import HomerContracts

/// CalendarDate.parse must check real days-in-month, including Gregorian leap years, not just
/// the month-independent range 1...31.
private func decode(_ raw: String) throws -> CalendarDate {
    try HomerJSON.decoder.decode(CalendarDate.self, from: Data("\"\(raw)\"".utf8))
}

@Test func rejectsFebruary29InACommonYear() {
    #expect(throws: (any Error).self) { try decode("2026-02-29") }
}

@Test func rejectsFebruary30InAnyYear() {
    #expect(throws: (any Error).self) { try decode("2026-02-30") }
}

@Test func rejectsApril31() {
    #expect(throws: (any Error).self) { try decode("2026-04-31") }
}

@Test func rejectsFebruary29InACenturyYearNotDivisibleBy400() {
    #expect(throws: (any Error).self) { try decode("1900-02-29") }
}

@Test func acceptsFebruary29InAYearDivisibleBy4ButNot100() throws {
    let date = try decode("2028-02-29")
    #expect(date == CalendarDate(year: 2028, month: 2, day: 29))
}

@Test func acceptsFebruary29InAYearDivisibleBy400() throws {
    let date = try decode("2000-02-29")
    #expect(date == CalendarDate(year: 2000, month: 2, day: 29))
}
