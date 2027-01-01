import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct QuoteScheduleEditTests {
    let sample = QuoteScheduleRehearsal()
    private func day(_ n: Int, month: Int = 11, year: Int = 2026) -> CalendarDate {
        .init(year: year, month: month, day: n)
    }
    private func window(_ first: Int, _ last: Int? = nil) -> DateWindow {
        .init(
            earliestOn: day(first), latestOn: day(last ?? first),
            flexibility: (last ?? first) == first ? .exact : .flexible)
    }
    private func answer(_ first: Int, _ end: Int? = nil, page: Int? = nil) -> QuoteStopChange {
        .record(window(first, end), page: page)
    }
    private func review(_ events: [EventEnvelope]) throws -> QuoteReview {
        try .init(document: sample.state(events), readings: events, proposal: nil)
    }
    private func save(
        _ events: [EventEnvelope], _ start: QuoteStopChange? = nil, _ end: QuoteStopChange? = nil, time: Int = 1
    ) throws -> EventEnvelope {
        let record = try review(events).event(
            .schedule(.init(pickup: start, delivery: end)), context: sample.command(time))
        try record.validate()
        return record
    }

    @Test func aChangeCarriesAnExplicitPageButNeverAdoptsTheOriginalPassage() throws {
        let s = sample
        let initial = try sample.reading(sample.pages)
        let old = try review([initial])
        #expect(old.schedule.pickup.source?.page == 2)
        let edited = try save([initial], answer(6, 7, page: 4))
        let checked = try review([initial, edited])
        let start = checked.schedule.pickup
        #expect(start.state == .recorded && start.source == old.schedule.pickup.source)
        #expect(start.chosenPages == [4] && start.checked?.value == window(6, 7) && start.checked?.span == nil)
        #expect(checked.schedule.delivery == old.schedule.delivery)
        #expect(checked.document.reviewedExtraction?.extraction.pickupWindow == start.checked)
        #expect(checked.document.reviewedExtraction?.verifiedFactPaths.contains("pickupWindow") == true)
        let draft = try #require(MoveTerms.from(checked.document))
        #expect(draft.pickup == window(6, 7) && draft.delivery == old.schedule.delivery.checked?.value)
        #expect(draft.total?.amountCents == 245000 && draft.deposit?.amountCents == 50000)
        #expect(InventoryEvidence(checked.document) == InventoryEvidence(old.document))
        #expect(checked.figures.fields == old.figures.fields)
        #expect(edited.proposalId == nil && edited.actor.kind == .user)
        #expect(edited.provenance.count == 2 && edited.provenance.allSatisfy { $0.extractor.kind == .human })
        let encoded = try HomerJSON.encoder.encode(edited)
        let body = String(decoding: encoded, as: UTF8.self)
        for oldText in ["Nov 3", "2026-11-03", "Smith", "245000", "2026-11-08", "pickupWindow"] {
            #expect(!body.contains(oldText))
        }
        let received = try HomerJSON.decoder.decode(EventEnvelope.self, from: encoded)
        #expect(try s.state([received, initial]).quoteSchedule == checked.schedule)
        #expect(throws: QuoteScheduleError.unchanged) { try save([initial, edited], answer(6, 7, page: 4)) }
        let again = try save([initial, edited], answer(6), time: 2)
        let schedule = try s.state([again, edited, initial]).quoteSchedule
        #expect(schedule.pickup.checked?.value == window(6) && schedule.pickup.chosenPages.isEmpty)
    }

    @Test func twoChangesAreOneWriteAndNoImpossibleIntermediateCanEnterADraft() throws {
        let e = try sample.reading(sample.pages)
        #expect(throws: QuoteScheduleError.order) { try save([e], answer(17)) }
        #expect(throws: QuoteScheduleError.order) { try save([e], answer(10, 12), answer(11, 17)) }
        #expect(throws: QuoteScheduleError.incomplete) { try save([e]) }
        let both = try save([e], answer(17, 18), answer(18, 21))
        let doc = try sample.state([both, e])
        let terms = try #require(MoveTerms.from(doc))
        #expect(terms.pickup == window(17, 18) && terms.delivery == window(18, 21))
        let omission = try save([e, both], answer(24), .omit, time: 2)
        let changed = try review([e, both, omission])
        #expect(changed.schedule.delivery.state == .omitted && !changed.schedule.delivery.needsReview)
        #expect(MoveTerms.from(changed.document)?.pickup == window(24))
        #expect(MoveTerms.from(changed.document)?.delivery == nil)
        #expect(changed.document.reviewedExtraction?.verifiedFactPaths.contains("deliveryWindow") == false)
        let later = try save([e, both, omission], nil, answer(24), time: 3)
        let same = try review([e, both, omission, later])
        #expect(
            same.schedule.pickup.checked?.value == window(24) && same.schedule.delivery.checked?.value == window(24))
        #expect(throws: QuoteScheduleError.unchanged) { try save([e, both, omission], nil, .omit, time: 3) }
    }

    @Test func repeatingOneAnswerWhileChangingTheOtherCreatesJustOneDecision() throws {
        let original = try sample.reading(sample.pages)
        let first = try save([original], answer(6, page: 2), .omit)
        let pair = [original, first]
        let edit = QuoteScheduleEdit(pickup: answer(6, page: 2), delivery: answer(7))
        let preview = try edit.preview(review(pair).schedule, pageCount: 4)
        #expect(!preview.changes(.pickup) && preview.changes(.delivery))
        #expect(preview.pickup == window(6) && preview.delivery == window(7))
        let saved = try save(pair, edit.pickup, edit.delivery, time: 2)
        guard case .quoteScheduleReviewed(let event) = saved.event else {
            Issue.record("Expected just the new delivery")
            return
        }
        #expect(event.pickup == nil && event.delivery?.basisIds == [first.id])
        let next = try review(pair + [saved])
        #expect(next.schedule.pickup.basis == [first.id] && next.schedule.delivery.basis == [saved.id])
        let other = try save(pair, answer(8), .omit, time: 3)
        let merged = try review(pair + [other, saved])
        #expect(merged.schedule.pickup.outOfOrder && merged.schedule.delivery.outOfOrder)
        #expect(merged.schedule.pickup.state == .recorded && merged.schedule.delivery.state == .recorded)
        #expect(merged.schedule.pickup.checked == nil && merged.schedule.delivery.checked == nil)
        #expect(throws: QuoteScheduleError.unchanged) { try save(pair, answer(6, page: 2), .omit) }
        #expect(throws: QuoteScheduleError.order) { try save(pair, answer(6, page: 2), answer(5)) }
    }

    @Test func calendarDaysAndPrecisionAreValidatedBeforeSaving() throws {
        let e = try sample.reading(nil)
        let leap = day(29, month: 2, year: 2028)
        func fixed(_ d: CalendarDate) -> DateWindow { .init(earliestOn: d, latestOn: d, flexibility: .exact) }
        let christmas = day(31, month: 12)
        let newYear = day(2, month: 1, year: 2027)
        let overNewYear = DateWindow(earliestOn: christmas, latestOn: newYear, flexibility: .flexible)
        let both = try save([e], .record(overNewYear, page: 4), .record(fixed(leap), page: 1))
        let after = try review([e, both])
        #expect(after.schedule.pickup.label == "2026-12-31 – 2027-01-02")
        #expect(after.schedule.delivery.label == "2028-02-29")
        var invalid = [
            day(29, month: 2), day(31, month: 4), day(0), day(20, month: 15), day(1, year: 1899), day(2, year: 2200),
            day(1, year: Int.max),
        ].map(fixed)
        invalid += [
            window(5, 1), .init(earliestOn: day(5), latestOn: day(5), flexibility: .flexible),
            .init(earliestOn: day(5), latestOn: day(6), flexibility: .exact),
            .init(earliestOn: day(5), latestOn: day(5), flexibility: .unknown),
            .init(earliestOn: day(5), latestOn: day(5), flexibility: .unrecognized("maybe")),
        ]
        for row in invalid {
            #expect(throws: QuoteScheduleError.dates) { try save([e], .record(row, page: nil)) }
        }
        for page in [-1, 0, 5, 1001, Int.max] {
            #expect(throws: QuoteScheduleError.page) { try save([e], answer(1), answer(3, page: page)) }
        }
    }

    @Test func validIndependentUpdatesCanConflictOnlyAfterMerging() throws {
        let e = try sample.reading(sample.pages)
        // Both choices fit the original Nov 3–5 and Nov 8–12 offer.
        let first = try save([e], answer(7))
        let second = try save([e], nil, answer(5))
        let both = try review([e, first, second])
        #expect(both.schedule.rows.allSatisfy { $0.outOfOrder && $0.needsReview && $0.checked == nil })
        #expect(both.schedule.pickup.label == "2026-11-07" && both.schedule.delivery.label == "2026-11-05")
        #expect(MoveTerms.from(both.document)?.pickup == nil && MoveTerms.from(both.document)?.delivery == nil)
        let fixed = try save([e, first, second], nil, answer(8), time: 2)
        let corrected = try review([e, first, second, fixed])
        #expect(corrected.schedule.pickup.checked?.value == window(7))
        #expect(corrected.schedule.delivery.checked?.value == window(8))
    }

    @Test func anUnseenChangeIsNeverOverwrittenByAResolution() throws {
        let e = try sample.reading(sample.pages)
        let a = try save([e], answer(3, page: 1))
        let b = try save([e], answer(4, 5, page: 2))
        let c = try save([e], .omit)
        let d = try save([e], nil, answer(12))
        let old = [e, a, b, d]
        let conflict = try review(old)
        #expect(conflict.schedule.pickup.state == .conflict)
        #expect(conflict.schedule.pickup.alternatives.map(\.window) == [window(3), window(4, 5)])
        #expect(conflict.schedule.delivery.checked?.value == window(12))
        let fixed = try save(old, answer(6, page: 3), time: 2)
        guard case .quoteScheduleReviewed(let record) = fixed.event else {
            Issue.record("Expected a date decision")
            return
        }
        #expect(record.pickup?.basisIds == QuoteFigureHistory.sorted([a.id, b.id]) && record.delivery == nil)
        let beforeC = try review(old + [fixed])
        #expect(beforeC.schedule.pickup.checked?.value == window(6))
        let withC = try review(old + [fixed, c])
        #expect(withC.schedule.pickup.state == .conflict && withC.schedule.pickup.checked == nil)
        #expect(withC.schedule.pickup.alternatives.count == 2)
        let correction = try save(old + [fixed, c], answer(4), time: 3)
        let incomplete = try review([e, fixed, correction, c, b, d])
        #expect(incomplete.schedule.pickup.state == .waiting && !incomplete.schedule.pickup.canEdit)
        #expect(incomplete.schedule.delivery.checked?.value == window(12))
        #expect(throws: QuoteScheduleError.waiting) { try save([e, fixed, correction, c, b, d], answer(3), time: 4) }
        let all = old + [fixed, c, correction]
        let first = try review(all)
        #expect(first.schedule.pickup.checked?.value == window(4))
        #expect(first.schedule.pickup.basis == [correction.id])
        for changes in [all, Array(all.reversed()), all + all, [correction, e, a, b, fixed, d, c, c]] {
            let result = try sample.state(changes)
            #expect(result.quoteSchedule == first.schedule)
            #expect(result.reviewedExtraction == first.document.reviewedExtraction)
        }
    }

    @Test func twoMatchingDaysKeepBothPageReferencesAndDoNotNeedATieBreaker() throws {
        let e = try sample.reading(sample.pages)
        let left = try save([e], answer(4, page: 4))
        let right = try save([e], answer(4, page: 2))
        let row = try review([e, left, right]).schedule.pickup
        #expect(row.state == .recorded && row.chosenPages == [2, 4] && row.checked?.value == window(4))
        let next = try sample.reading(sample.pages, 2)
        let repeated = try review([e, left, right, next])
        #expect(repeated.schedule.pickup.state == .earlierEdit && repeated.schedule.pickup.checked == nil)
        #expect(repeated.schedule.pickup.alternatives.first?.window == window(4))
        #expect(repeated.schedule.delivery.state == .supported)
        let again = try save([e, left, right, next], answer(4, page: 4), time: 3)
        let final = try review([e, left, right, next, again])
        #expect(final.schedule.pickup.checked?.value == window(4) && final.schedule.pickup.chosenPages == [4])
    }
}
