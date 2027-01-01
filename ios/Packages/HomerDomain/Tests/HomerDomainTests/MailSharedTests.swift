import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct MailSharedTests {
    private func entry(_ trip: OvernightTrip, _ marks: [MailReviewStep]) throws -> EventEnvelope {
        let action = try trip.review(marks)
        return try trip.board.record(action, context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
    }

    @Test func twoOfflineResidentsCannotCompleteTheTaskByAccident() throws {
        var trip = OvernightTrip()
        try trip.setupMail()
        let first = try entry(trip, [.post])
        let second = try entry(trip, [.senders, .records])
        let third = try entry(trip, MailReminder.all)
        var original = trip
        trip.records.append(contentsOf: [second, first, second])
        let conflict = trip.mail
        #expect(conflict.issue == .competing && conflict.steps.isEmpty && !conflict.done)
        #expect(conflict.versions.count == 2 && !conflict.incomplete)
        #expect(try !trip.addressTask().done)
        #expect(!trip.board.done.contains(MailReminder.task))
        #expect(trip.mail.title == "Review competing mail records")
        #expect(trip.visibleCalendar().contains("Update mailing address"))
        #expect(throws: MailError.competing) { try trip.add(.task(conflict.completion, done: true)) }
        var review = MailReview(trip.board, spanish: true)
        #expect(review.resolving && review.marked.isEmpty && !review.canSave)
        for version in conflict.versions {
            let summary = review.description(version)
            #expect(!summary.contains(version.id.uuidString))
            #expect(summary.contains("Remitentes") || summary == "Correo")
        }
        review.resolveWithNoSteps(true)
        #expect(review.canSave)
        let clearing = try review.request()
        review.mark(review.section, true)
        #expect(!review.keepEmpty)
        let decision = try review.request()
        var reordered = original
        reordered.records += [
            first.withRecordedAt(Date(timeIntervalSince1970: 9000)),
            second.withRecordedAt(Date(timeIntervalSince1970: 1)),
        ]
        #expect(reordered.mail == conflict)
        try reordered.add(.mailReview(clearing))
        #expect(!reordered.mail.competing && reordered.mail.steps.isEmpty && !reordered.mail.done)
        try reordered.add(reordered.review([.records]))
        #expect(reordered.mail.steps == [.records])
        let id = try trip.add(.mailReview(decision))
        let row = try #require(trip.records.first { $0.streamId == id })
        guard case .moveMailReviewed(let applied) = row.event else {
            Issue.record("Missing resolution")
            return
        }
        #expect(Set(applied.previousIds) == Set([first.streamId, second.streamId]))
        #expect(trip.mail.steps == [.post] && trip.mail.issue == nil && !trip.mail.done)
        #expect(trip.board.activity.first(where: { $0.id == id })?.detail == "1 of 3 steps reviewed")
        original.records += [third, first, second]
        #expect(throws: MailError.stale) { try original.add(.mailReview(decision)) }
        trip.records.append(third)
        #expect(!trip.mail.done && trip.mail.competing && trip.mail.versions.count == 2)
        try trip.add(trip.review(MailReminder.all))
        #expect(trip.mail.done && !trip.mail.competing)
        trip.records.append(contentsOf: [first, second, third])
        #expect(trip.mail.done && !trip.mail.competing)
        #expect(!trip.visibleCalendar().contains("Update mailing address"))
    }

    @Test func anInterruptedDownloadOrCycleCannotSilentlyCompleteTheTask() throws {
        var trip = OvernightTrip()
        try trip.setupMail()
        let parent = try entry(trip, [.post])
        var updated = trip
        updated.records.append(parent)
        let child = try entry(updated, MailReminder.all)
        var incomplete = trip
        incomplete.records.append(child)
        #expect(incomplete.mail.incomplete && !incomplete.mail.done && incomplete.mail.steps.isEmpty)
        #expect(MailReview(incomplete.board).mode == .incomplete)
        #expect(incomplete.mail.title == "Check sync for missing mail decisions")
        #expect(throws: MailError.incomplete) { try incomplete.add(.task(incomplete.mail.completion, done: true)) }
        incomplete.records.append(parent)
        #expect(incomplete.mail.done && !incomplete.mail.incomplete)
        let a = UUID()
        let b = UUID()
        func malformed(_ id: UUID, _ prior: [UUID], whole: Bool = false) throws -> EventEnvelope {
            let record = MoveMailReviewed(
                type: "move.mail_reviewed", moveId: trip.move.id, contextKey: trip.mail.contextKey, whole: whole,
                steps: MailReminder.all, previousIds: prior)
            return try trip.manual(id: id, event: .moveMailReviewed(record))
        }
        for entries in [
            try [malformed(a, [a])], try [malformed(a, [b]), malformed(b, [a])], try [malformed(a, [], whole: true)],
        ] {
            var invalid = incomplete
            invalid.records.append(contentsOf: entries)
            #expect(invalid.mail.incomplete && !invalid.mail.done)
            #expect(try !invalid.addressTask().done)
        }
        for invalid in [[MailReviewStep.records, .post], [.post, .post], [.unrecognized("contact")]] {
            #expect(throws: MailError.stale) { try trip.mail.record(whole: false, steps: invalid) }
        }
        #expect(throws: MailError.stale) { try trip.mail.record(whole: true, steps: [.senders]) }
    }

    @Test func changingBackRemovingADayAndDeletingAReviewDoNotRestoreAnOlderCheck() throws {
        var t = OvernightTrip()
        try t.setupMail()
        try t.add(t.review(MailReminder.all))
        let reopened = try t.add(t.review([.records]))
        let open = try t.review(MailReminder.all)
        try t.remove(reopened)
        #expect(t.mail.steps.isEmpty && !t.mail.done && !t.mail.incomplete)
        #expect(throws: MailError.stale) { try t.add(open) }
        try t.add(t.review(MailReminder.all))
        let previous = t.mail.contextKey
        let day = try t.book(.delivery, mailDay.shifted(9))
        #expect(!t.mail.done)
        try t.remove(day)
        #expect(t.board.delivery?.latestOn == mailDay.shifted(1))
        #expect(!t.mail.done && t.mail.contextKey != previous)
        #expect(t.visibleCalendar().contains("Update mailing address"))
        #expect(t.board.done.contains("supplies"))
        let reset = try #require(t.records.last)
        guard case .moveTaskChanged(let marker) = reset.event else {
            Issue.record("Expected a mail reset")
            return
        }
        #expect(marker.key == "address" && !marker.done)
        let body = String(decoding: try HomerJSON.encoder.encode(marker), as: UTF8.self)
        #expect(!body.contains(day.uuidString.lowercased()) && !body.contains("2027-") && !body.contains("Bellevue"))
        try t.add(t.review([.post]))
        let appointment = try t.book(.reminder, mailDay.shifted(-1))
        let before = t.mail
        try t.remove(appointment)
        #expect(t.mail == before)
    }

    @Test func aWholeReminderCannotBypassAStaleVersionOrCrossMoves() throws {
        var a = OvernightTrip()
        try a.setupMail()
        let choice = try a.review([.post])
        let task = a.mail.completion
        var b = OvernightTrip()
        try b.setupMail()
        #expect(throws: MailError.stale) { try b.add(choice) }
        #expect(throws: MailError.stale) { try b.add(.task(task, done: true)) }
        for change in 0..<6 {
            var next = a
            switch change {
            case 0: try next.add(.stage(.closed))
            case 1: try next.add(.stage(.pickup))
            case 2: try next.add(next.review([.senders]))
            case 3: try next.book(.delivery, mailDay.shifted(2))
            case 4: try next.setHomes(pickup: "Seattle", delivery: "Tacoma")
            default:
                try next.add(.task(task, done: true))
                try next.add(.task(next.mail.completion, done: false))
            }
            #expect(throws: MailError.stale) { try next.add(choice) }
            #expect(throws: MailError.stale) { try next.add(.task(task, done: true)) }
        }
        try a.add(.task(task, done: true))
        #expect(a.mail.done && a.mail.manual && a.mail.steps.isEmpty)
    }
}
