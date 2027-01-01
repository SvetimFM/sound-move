import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct HouseholdCleanoutTests {
    typealias Check = HouseholdCleanout
    typealias Directory = CleanoutDirectory

    private struct Examples: Decodable {
        struct Day: Decodable {
            let day: CalendarDate
            let sites: [[String]]
        }
        let checked, reviewBy: CalendarDate
        let phones: [String: String]
        let products: [[String]]
        let days: [Day]
    }

    @Test func everyPostedDayAndNextTripMatchesTheGuide() throws {
        let data = try VectorFixtures.decode(Examples.self, fromVector: "king-county-cleanout.json")
        #expect(data.checked == Directory.checked)
        #expect(data.reviewBy == Directory.reviewBy)
        #expect(data.days.count == 91)
        for (key, number) in Directory.phones { #expect(data.phones[key.rawValue] == number) }
        #expect(Directory.phones.count == 4)
        #expect(Directory.products.map { [$0.id.rawValue, $0.path.rawValue] } == data.products)
        var state = Check(today: data.checked)
        state.toggle(.oil)
        state.review()
        for (index, example) in data.days.enumerated() {
            let noon = try #require(Check.noon(example.day))
            #expect(Check.seattleDay(noon) == example.day)
            #expect(example.day == CalendarDateMath.addingDays(index, to: data.checked))
            state.choose(example.day)
            guard case .posted(let day, let visits) = state.schedule(today: data.checked) else {
                Issue.record("No directory result for \(example.day)")
                continue
            }
            #expect(day == example.day)
            let actual = visits.map { row -> [String] in
                [row.id, row.hours.rawValue, row.next?.day.description ?? "", row.next?.hours.rawValue ?? ""]
            }
            #expect(actual == example.sites, "Seattle date \(day)")
            #expect(visits.count == 4)
            for row in visits {
                #expect((state.alternative(row) != nil) == (row.hours == .holiday || row.hours == .closed))
                if let next = row.next {
                    let distance = CalendarDateMath.daysBetween(day, next.day)
                    #expect((1...7).contains(distance))
                    #expect(Check.current(next.day))
                }
            }
        }
    }

    @Test func localClockCalendarHolidaysAndRangeEnds() throws {
        let parser = ISO8601DateFormatter()
        for (utc, day) in [
            ("2026-12-28T07:59:59Z", "2026-12-27"), ("2026-12-28T08:00:00Z", "2026-12-28"),
            ("2027-03-14T07:59:59Z", "2027-03-13"), ("2027-03-14T08:00:00Z", "2027-03-14"),
            ("2027-03-15T06:59:59Z", "2027-03-14"), ("2027-03-15T07:00:00Z", "2027-03-15"),
            ("2027-11-08T07:59:59Z", "2027-11-07"), ("2027-11-08T08:00:00Z", "2027-11-08"),
        ] {
            let time = try #require(parser.date(from: utc))
            #expect(Check.seattleDay(time)?.description == day)
        }
        #expect(Check.seattleDay(Date(timeIntervalSince1970: Double.nan)) == nil)
        #expect(Check.seattleDay(Date(timeIntervalSince1970: Double.infinity)) == nil)
        let holidays = [(2027, 1, 1), (2026, 12, 25), (2027, 11, 25), (2028, 11, 23), (2029, 11, 22), (2030, 11, 28)]
        for site in Directory.sites {
            for (year, month, day) in holidays {
                #expect(Check.posted(site, .init(year: year, month: month, day: day)) == .holiday)
            }
            #expect(
                (Check.posted(site, .init(year: 2027, month: 7, day: 4)) == .holiday)
                    == (["north", "south"].contains(site.id)))
            #expect(Check.posted(site, .init(year: 2027, month: 11, day: 24)) != .holiday)
            #expect(Check.posted(site, .init(year: 2028, month: 2, day: 29)) != .invalid)
            #expect(Check.posted(site, .init(year: 2027, month: 2, day: 29)) == .invalid)
        }
        var state = Check(today: Directory.checked)
        #expect(state.shifted(-1, today: Directory.checked) == nil)
        #expect(state.shifted(1, today: Directory.checked)?.description == "2026-12-29")
        #expect(state.shifted(2, today: Directory.checked) == nil)
        state.choose(Directory.reviewBy)
        #expect(state.shifted(1, today: Directory.checked) == nil)
        #expect(state.shifted(-1, today: Directory.reviewBy) == nil)
        #expect(state.shifted(-1, today: Directory.checked)?.description == "2027-03-27")
        #expect(state.shifted(-1, today: nil) == nil)
    }

    @Test func onlyTheSelectedProductsReachTheReviewedCopy() throws {
        for es in [false, true] {
            let text = Directory(spanish: es)
            let opposite = Directory(spanish: !es)
            for item in Directory.products {
                var state = Check(spanish: es, today: Directory.checked)
                state.review()
                #expect(!state.reviewing)
                #expect(state.report(today: Directory.checked) == nil)
                state.toggle(item.id)
                state.toggle(item.id)
                #expect(state.selected.isEmpty)
                state.toggle(item.id)
                #expect(state.schedule(today: Directory.checked) == nil)
                state.review()
                state.toggle(item.id)
                #expect(state.selected == [item.id])
                let copy = try #require(state.report(today: Directory.checked))
                #expect(copy.contains(text[item.label]) && copy.contains(text[item.guidance]))
                #expect(!copy.contains(opposite[item.guidance]))
                for other in Directory.products where other.id != item.id {
                    #expect(!copy.contains(text[other.guidance]))
                }
                for key: Directory.Key in [.urgent, .script, .hours, .instructions, .checked] {
                    #expect(copy.contains(text[key]))
                }
                #expect(copy.contains("206-296-4692"))
                if let number = Directory.phones[item.path] { #expect(copy.contains(number)) }
                #expect((state.schedule(today: Directory.checked) != nil) == (item.path == .county))
                #expect(copy.contains("35101 W Valley Hwy S") == (item.path == .county))
                #expect(!copy.contains("1101 Outlet") && !copy.contains("35105"))
                #expect(!state.mixed)
                state.changeLanguage()
                let translated = try #require(state.report(today: Directory.checked))
                #expect(translated.contains(opposite[item.guidance]))
                state.edit()
                #expect(state.selected.count == 1)
                #expect(state.report(today: Directory.checked) == nil)
                state.clear(today: nil)
                #expect(state.selected.isEmpty && state.day == nil && state.spanish != es)
            }
        }
    }

    @Test func anExpiredTabAndImpossibleDateKeepThePhoneButDropOldTrips() throws {
        var state = Check(spanish: true, today: Directory.checked)
        for choice in Directory.ProductID.allCases { state.toggle(choice) }
        state.review()
        #expect(state.mixed)
        #expect(state.products(.ask).map(\.id) == [.vehicle, .unclear])
        #expect(state.products(.other).map(\.id) == [.latex, .meds, .needles])
        #expect(state.products(.county).count == 8)
        let prior = CalendarDateMath.addingDays(-1, to: Directory.checked)
        let late = CalendarDateMath.addingDays(1, to: Directory.reviewBy)
        let invalid = CalendarDate(year: Int.max, month: 2, day: Int.min)
        let cases: [(CalendarDate?, CalendarDate?, Directory.Key)] = [
            (nil, Directory.checked, .invalid), (invalid, Directory.checked, .invalid),
            (prior, Directory.checked, .past), (late, Directory.checked, .expired),
            (Directory.checked, late, .expired), (Directory.checked, nil, .expired),
            (Directory.checked, prior, .expired), (Directory.checked, invalid, .expired),
        ]
        for (day, today, reason) in cases {
            state.choose(day)
            guard case .unavailable(let key) = state.schedule(today: today) else {
                Issue.record("An unavailable date still has a trip")
                continue
            }
            #expect(key == reason)
            let copy = try #require(state.report(today: today))
            #expect(copy.contains(state.words[reason]))
            #expect(copy.contains(state.words[.alt]))
            #expect(copy.contains("206-296-4692") && copy.contains("kingcounty.gov"))
            #expect(!copy.contains("35101") && !copy.contains("12550") && !copy.contains("13800"))
        }
    }
}
