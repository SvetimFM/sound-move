import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SharedQuoteScheduleTests {
    typealias Sample = QuoteFigureStorageTests.Example
    private func replica(_ events: [EventEnvelope]) throws -> HouseholdStore {
        let db = try HouseholdStore()
        try db.append(events)
        return db
    }
    private func day(_ n: Int) -> DateWindow {
        let d = CalendarDate(year: 2028, month: 4, day: n)
        return .init(earliestOn: d, latestOn: d, flexibility: .exact)
    }
    private func on(_ n: Int) -> QuoteStopChange { .record(day(n), page: 1) }
    private func write(_ db: HouseholdStore, _ id: UUID, _ first: QuoteStopChange?, _ last: QuoteStopChange? = nil)
        throws -> EventEnvelope
    {
        let open = try db.quoteReview(id)
        let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        try db.saveQuoteReview(open, edit: .schedule(.init(pickup: first, delivery: last)), context: context)
        let log = try db.envelopes(streamId: id)
        return try #require(log.first { $0.deviceId == context.deviceId })
    }

    @Test func twoOfflinePeopleCanReconcileTheSameQuoteOnSeparateCopies() throws {
        let s = try Sample(HouseholdStore())
        let reading = try s.write(complete: true)
        let seed = try s.events
        let a = try replica(seed)
        let b = try replica(seed)
        let c = try replica(seed)
        let p = try write(a, s.id, on(3))
        let q = try write(b, s.id, on(4), on(6))
        let r = try write(c, s.id, on(5))
        guard case .quoteScheduleReviewed(let both) = q.event else {
            Issue.record("Expected a pair of dates")
            return
        }
        #expect(both.readingId == reading.id && both.pickup?.window == day(4) && both.delivery?.window == day(6))
        try a.append([q])
        try b.append([p])
        let merged = try a.quoteReview(s.id)
        #expect(try b.quoteReview(s.id) == merged)
        #expect(merged.schedule.pickup.state == .conflict && merged.schedule.pickup.alternatives.count == 2)
        #expect(merged.schedule.delivery.checked?.value == day(6))
        #expect(merged.proposal == nil)
        let current = try s.current(a)
        #expect(
            current.effective.extraction.pickupWindow == nil
                && current.effective.extraction.deliveryWindow?.value == day(6))
        #expect(current.analysis.costRange?.low.amountCents == 485000)
        #expect(current.effective.extraction.lineItems.map(\.amount.amountCents) == [500000, -30000, 15000])
        let resolved = try write(a, s.id, on(5))
        let partial = try replica(seed + [resolved])
        let waiting = try partial.quoteReview(s.id)
        #expect(waiting.schedule.pickup.state == .waiting)
        #expect(throws: QuoteScheduleError.waiting) { try write(partial, s.id, on(4)) }
        try partial.append([q, p])
        #expect(try partial.quoteReview(s.id).schedule.pickup.checked?.value == day(5))
        try b.append([resolved, r])
        try a.append([r])
        #expect(try b.quoteReview(s.id).schedule.pickup.state == .recorded)
        #expect(try a.quoteReview(s.id) == b.quoteReview(s.id))
        let omit = try write(c, s.id, .omit)
        try b.append([omit, omit])
        let reopened = try b.quoteReview(s.id)
        #expect(reopened.schedule.pickup.state == .conflict)
        #expect(reopened.schedule.pickup.alternatives.contains { $0.window == nil })
        let final = try write(b, s.id, on(3))
        let all = [p, q, r, resolved, omit, final]
        for order in [all, Array(all.reversed()), [r, final, omit, p, resolved, q, final]] {
            let copy = try replica(seed + order)
            let check = try copy.quoteReview(s.id)
            #expect(try check == b.quoteReview(s.id))
            #expect(check.schedule.pickup.checked?.value == day(3))
            #expect(check.schedule.delivery.checked?.value == day(6))
            #expect(try copy.onlineSettings().documents.isEmpty)
        }
    }

    @Test func draftsExpireButASavedBidAndCalendarRemainIndependent() throws {
        let s = try Sample(HouseholdStore())
        _ = try s.write(complete: true)
        _ = try write(s.store, s.id, on(1), on(3))
        let initial = try s.review
        let source = QuoteDraftSource(initial.document)
        let terms = try #require(MoveTerms.from(initial.document))
        let offer = try s.move.act(.offer(terms, kind: .estimate, baseline: nil, document: s.id))
        try s.move.act(.plan(.professional, .household, .timing, offer: offer))
        try s.move.act(.book(.delivery, "Delivery agreed separately", day(4).earliestOn, day(4).latestOn))
        let before = try s.move.board
        #expect(source.matches(before) && before.pickup == day(1) && before.delivery == day(4))
        let pending = MoveAction.offer(terms, kind: .proposed, baseline: offer, document: s.id)
        let review = try TermsReview(pending, on: before)
        let letter = try s.store.quoteLetter(s.id)
        func commit() throws {
            try s.store.saveMoveAction(
                pending, moveID: s.move.moveID, householdID: s.move.householdID,
                context: s.move.command(), custody: s.move.command(), review: review)
        }
        _ = try write(s.store, s.id, on(2))
        let after = try s.move.board
        #expect(!source.matches(after))
        #expect(throws: MoveInputError.reference) { try commit() }
        #expect(throws: MoveInputError.reference) {
            try s.store.saveQuoteLetter(
                letter, keeping: [], text: "Can you confirm the dates?", context: s.move.command())
        }
        #expect(try s.review.document.messages.isEmpty)
        #expect(after.selected?.value == before.selected?.value && after.offers.count == 1)
        #expect(after.pickup == day(1) && after.delivery == day(4))
        #expect(after.selected?.value.terms.delivery == day(3))
        #expect(try MoveTerms.from(s.review.document)?.pickup == day(2))
        #expect(try MoveTerms.from(s.review.document)?.delivery == day(3))
        // Returning to the same visible values still needs review.
        _ = try write(s.store, s.id, on(1))
        #expect(try MoveTerms.from(s.review.document) == terms)
        #expect(throws: MoveInputError.reference) { try commit() }
        let ready = try s.review
        let latest = QuoteDraftSource(ready.document)
        let checked = try TermsReview(pending, on: s.move.board)
        _ = try s.store.saveQuoteLetter(
            s.store.quoteLetter(s.id), keeping: [], text: "Please clarify.",
            context: s.move.command())
        #expect(try latest.matches(s.move.board))
        try checked.verify(pending, on: s.move.board)
        _ = try s.write(complete: true)
        #expect(try !latest.matches(s.move.board))
        #expect(throws: MoveInputError.reference) { try checked.verify(pending, on: s.move.board) }
        #expect(try s.move.board.pickup == day(1))
        #expect(try s.move.board.delivery == day(4))
        #expect(try s.move.board.offers.count == 1)
        #expect(try s.review.document.messages.count == 1)
    }

    @Test func reopeningOnDiskPreservesTheOriginalAndDeletionCoversDates() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("household.sqlite").path
        let s = try Sample(HouseholdStore(path: path))
        let reading = try s.write(complete: true)
        let before = try s.review
        let stale = s.move.command()
        let first = try write(s.store, s.id, on(5), on(7))
        #expect(throws: MoveInputError.reference) {
            try s.store.saveQuoteReview(before, edit: .schedule(.init(pickup: on(6))), context: stale)
        }
        let log = try s.store.envelopes(streamId: s.id)
        #expect(throws: QuoteScheduleError.order) { try write(s.store, s.id, on(8), on(7)) }
        #expect(throws: QuoteScheduleError.page) { try write(s.store, s.id, on(6), .record(day(8), page: 2)) }
        #expect(try s.store.envelopes(streamId: s.id) == log)
        let reopened = try HouseholdStore(path: path)
        let loaded = try reopened.quoteReview(s.id)
        #expect(loaded.document.quoteExtraction == before.document.quoteExtraction)
        #expect(loaded.schedule.pickup.checked?.value == day(5) && loaded.schedule.delivery.checked?.value == day(7))
        #expect(try s.current(reopened).effective.extraction.pickupWindow?.value == day(5))
        #expect(try reopened.onlineSettings().documents.isEmpty)
        let copy = try replica(s.events)
        let late = try write(copy, s.id, on(4))
        let tombstone = try DocumentCommands.deleteDocument(
            householdId: s.move.householdID, documentId: s.id, context: s.move.command())
        for db in [s.store, copy] {
            try db.append([tombstone])
            try db.append([reading, first, late])
            #expect(try db.document(id: s.id) == nil)
            #expect(try db.envelopes(streamId: s.id).map(\.id) == [tombstone.id])
            #expect(throws: MoveInputError.reference) {
                try db.saveQuoteReview(loaded, edit: .schedule(.init(pickup: .omit)), context: s.move.command())
            }
        }
    }

    @Test func olderTextDecisionCanBeReviewedAfterAnUpgradeWithoutAnOnlineGrant() throws {
        let s = try Sample(HouseholdStore())
        let source = try s.write(complete: true)
        let context = s.move.command()
        let (human, action) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let old = try EventEnvelopeBuilder.makeEnvelope(
            index: 0, householdId: s.move.householdID,
            streamType: .document, streamId: s.id,
            event: .quoteFactCorrected(
                .init(
                    type: "quote.fact_corrected", documentId: s.id, factPath: "pickupWindow", value: "Earlier Friday",
                    previousValue: nil)),
            actor: human, provenance: action, proposalId: nil, context: context)
        let events = try s.events + [old]
        let db = try DatabaseQueue()
        let migrate = Migrations.migrator()
        try migrate.migrate(db, upTo: "v29_reviewedPrices")
        try db.write { conn in
            for item in events { try HouseholdStore.appendOne(item, db: conn) }
            var row = try #require(try DocumentRow.fetchOne(conn, key: s.id.uuidString))
            row.confirmedFactsJSON = try HomerJSON.encoder.encode(["pickupWindow": "Earlier Friday"])
            try row.update(conn)
        }
        let count = try db.read { conn in try EventRow.fetchCount(conn) }
        try migrate.migrate(db)
        try migrate.migrate(db)
        try db.read { conn in
            let doc = try #require(try DocumentRow.fetchOne(conn, key: s.id.uuidString)?.toProjection())
            #expect(doc.figureHistory.reading == source.id && doc.quoteSchedule.pickup.state == .earlierEdit)
            #expect(doc.confirmedFacts["pickupWindow"] == "Earlier Friday" && MoveTerms.from(doc)?.pickup == nil)
            let review = try QuoteReview(document: doc, readings: events.filter { $0.streamId == s.id }, proposal: nil)
            let saved = try review.event(.schedule(.init(pickup: on(4))), context: s.move.command())
            guard case .quoteScheduleReviewed(let event) = saved.event else {
                Issue.record("Expected a date decision")
                return
            }
            #expect(event.pickup?.basisIds == [old.id])
            let current = try #require(DocumentProjector.reduce(doc, applying: saved))
            #expect(MoveTerms.from(current)?.pickup == day(4))
            #expect(MoveTerms.from(current)?.total?.amountCents == 485000)
            #expect(try EventRow.fetchCount(conn) == count)
            #expect(try Int.fetchOne(conn, sql: "SELECT COUNT(*) FROM documentNetworkPermission") == 0)
        }
    }

    @Test func aSecondReadingAndALateOfflineUpdateBothNeedARecheck() throws {
        let s = try Sample(HouseholdStore())
        _ = try s.write(complete: true)
        let other = try replica(s.events)
        let earlier = try write(s.store, s.id, on(2))
        let before = try s.review
        _ = try s.write(complete: true)
        #expect(throws: MoveInputError.reference) {
            try s.store.saveQuoteReview(before, edit: .schedule(.init(pickup: on(5))), context: s.move.command())
        }
        #expect(try s.review.schedule.pickup.state == .earlierEdit)
        let confirmed = try write(s.store, s.id, on(5))
        let late = try write(other, s.id, on(7))
        try s.store.append([late])
        #expect(try s.review.schedule.pickup.state == .earlierEdit)
        #expect(try MoveTerms.from(s.review.document)?.pickup == nil)
        #expect(try s.review.schedule.pickup.alternatives.compactMap(\.window) == [day(5), day(7)])
        let saved = try write(s.store, s.id, on(7))
        guard case .quoteScheduleReviewed(let decision) = saved.event else {
            Issue.record("Expected a date decision")
            return
        }
        #expect(Set(decision.pickup?.basisIds ?? []) == [confirmed.id, late.id])
        #expect(decision.pickup?.basisIds.contains(earlier.id) == false)
        #expect(try MoveTerms.from(s.review.document)?.pickup == day(7))
    }
}
