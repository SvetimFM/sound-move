import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuoteScheduleFormTests {
    var first: CalendarDate { .init(year: 2028, month: 2, day: 29) }
    var last: CalendarDate { .init(year: 2028, month: 3, day: 1) }
    func review() throws -> QuoteReview {
        let s = QuoteScheduleRehearsal()
        let date = try s.reading(s.pages)
        return try .init(document: s.state([date]), readings: [date], proposal: nil)
    }

    @Test func aDefaultCalendarCannotSaveAnUnchosenDate() throws {
        let original = try review()
        var form = QuoteScheduleForm()
        #expect(!form.hasChanges && form[.pickup].first == nil && form[.delivery].first == nil)
        #expect(throws: QuoteScheduleError.incomplete) { try form.preview(in: original) }
        form[.pickup].choose(.day)
        #expect(form.hasChanges && form[.pickup].first == nil)
        #expect(throws: QuoteScheduleError.incomplete) { try form.preview(in: original) }
        form[.pickup].choose(first, for: .first)
        #expect(throws: QuoteScheduleError.order) { try form.preview(in: original) }
        form[.delivery].choose(.omit)
        let preview = try form.preview(in: original)
        #expect(preview.pickup?.earliestOn == first && preview.pickup?.flexibility == .exact && preview.delivery == nil)
        form[.pickup].attach(4)
        #expect(try form.edit().pickup?.page == 4)
        form[.pickup].choose(.range)
        #expect(form[.pickup].page == nil && form[.pickup].first == first && form[.pickup].last == nil)
        #expect(throws: QuoteScheduleError.incomplete) { try form.preview(in: original) }
        form[.pickup].choose(first, for: .last)
        #expect(throws: QuoteScheduleError.single) { try form.preview(in: original) }
        form[.pickup].choose(last, for: .last)
        form[.pickup].attach(4)
        let proposed = try form.edit()
        #expect(try form.preview(in: original).pickup?.flexibility == .flexible)
        let saved = try original.event(.schedule(proposed), context: QuoteScheduleRehearsal().command(1))
        let actual = try #require(DocumentProjector.reduce(original.document, applying: saved))
        #expect(proposed.isRecorded(in: actual.quoteSchedule))
        #expect(MoveTerms.from(actual)?.pickup == proposed.pickup?.window)
        #expect(actual.quoteSchedule.pickup.chosenPages == [4])
        #expect(MoveTerms.from(actual)?.delivery == nil)
        form[.pickup].choose(last, for: .first)
        #expect(form[.pickup].page == nil)
        form[.pickup].choose(.day)
        #expect(form[.pickup].first == last && form[.pickup].last == nil)
        form[.pickup].choose(.keep)
        form[.delivery].choose(.keep)
        #expect(form == QuoteScheduleForm())
    }

    @Test func priorDateNeedsALiteralChoiceAndASeparatePageSelection() throws {
        let original = try review()
        let source = try #require(original.schedule.pickup.checked)
        var input = QuoteStopForm()
        input.attach(3)
        input.choose(first, for: .first)
        #expect(input == QuoteStopForm())
        input.use(source.value)
        #expect(input.mode == .range && input.first == source.value.earliestOn && input.last == source.value.latestOn)
        #expect(input.page == nil && source.span?.page == 2)
        input.attach(3)
        input.choose(first, for: .first)
        #expect(input.page == nil && input.last == source.value.latestOn)
        #expect(throws: QuoteScheduleError.dates) { try input.value() }
        input.choose(.omit)
        #expect(input.first == nil && input.last == nil && input.page == nil)
        #expect(try input.value() == .omit)
        input.choose(.day)
        #expect(input.first == nil)
    }

    @Test func writtenDaysDoNotMoveWhenDisplayedInDifferentZones() throws {
        let spring = CalendarDate(year: 2028, month: 3, day: 12)
        let autumn = CalendarDate(year: 2028, month: 11, day: 5)
        for name in ["America/Los_Angeles", "America/New_York", "Pacific/Kiritimati", "Europe/London", "UTC"] {
            let zone = try #require(TimeZone(identifier: name))
            for day in [first, last, spring, autumn] {
                let back = CalendarDate.civil(day.noon(zone: zone), zone: zone)
                #expect(back == day)
            }
        }
    }
}
