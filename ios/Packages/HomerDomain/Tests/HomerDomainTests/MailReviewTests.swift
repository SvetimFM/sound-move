import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

let mailDay = CalendarDate(year: 2027, month: 1, day: 8)

struct AddressVectors: Decodable {
    let groups: [MailReviewStep]
    let households, stays, licenses: [String: String]
    let timing: [String: Int?]
    let edits: [String: Bool]
    let progress: [[MailReviewStep]]
    static func read() throws -> Self {
        try VectorFixtures.decode(Self.self, fromVector: "address-change.json")
    }
}

extension OvernightTrip {
    mutating func setupMail(explicit: Bool = true) throws {
        try prepared()
        try setHomes(pickup: "Seattle", delivery: "Bellevue")
        if explicit {
            try book(.pickup, mailDay)
            try book(.delivery, mailDay.shifted(1))
        }
    }

    func addressTask() throws -> MoveTask {
        try #require(board.schedule(today: mailDay).first { $0.id == "address" })
    }

    var mail: MailReminder { MailReminder(board) }

    func mailReview(_ steps: [MailReviewStep]) -> MailReview {
        var s = MailReview(board)
        for section in MailSection.allCases {
            s.visit(section)
            s.mark(section, steps.contains(section.step))
        }
        return s
    }

    func review(_ steps: [MailReviewStep]) throws -> MoveAction {
        .mailReview(try mailReview(steps).request())
    }

    func visibleCalendar() -> String {
        let cal = MoveCalendar(board: board, today: mailDay, includeEarlier: true)
        return String(decoding: cal.export(now: Date(timeIntervalSince1970: 1_800_000_000)), as: UTF8.self)
    }

    mutating func remove(_ value: UUID) throws {
        let rows = try board.batch(.delete(value), context: context(), custody: context())
        records.append(contentsOf: rows)
    }

    func manual(id: UUID = UUID(), event: HomerEvent) throws -> EventEnvelope {
        let c = context()
        let (a, p) = EventEnvelopeBuilder.userActionProvenance(context: c)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: move.householdId, streamType: .moveEntry, streamId: id,
            event: event, actor: a, provenance: p, proposalId: nil, context: c)
    }
}

@Suite struct MailReviewTests {
    @Test func sharedAdviceWithoutAccountsOrInference() throws {
        let v = try AddressVectors.read()
        #expect(v.groups == MailReminder.all)
        for es in [false, true] {
            var s = MailReview(spanish: es)
            #expect(!s.editable && s.mode == .temporaryOnly)
            for (question, options) in [
                (MailQuestion.household, v.households), (.duration, v.stays), (.licensing, v.licenses),
            ] {
                s.visit(question.section)
                #expect(s.answers[question] == nil)
                #expect(Set(question.answers.map(\.rawValue)) == Set(options.keys))
                for answer in question.answers {
                    s.answer(question, answer)
                    #expect(s.answers[question] == answer)
                    let hint = try #require(question.advice(answer))
                    #expect(hint.rawValue == options[answer.rawValue])
                    #expect(s.words(hint).count > 25)
                    if question == .licensing {
                        if let days = v.timing[answer.rawValue] ?? nil {
                            #expect(s.words(hint).contains(String(days)))
                            #expect(s.stateLinks.last == .carSite)
                            #expect(s.stateLinks.first == (days == 10 ? .licenseSite : .arrivingSite))
                        } else {
                            #expect(s.stateLinks.isEmpty)
                            #expect(!s.words(hint).contains("10") && !s.words(hint).contains("30"))
                        }
                    }
                    s.answer(question, .chargeHelp)
                    #expect(s.answers[question] == answer)
                }
                s.answer(question, nil)
                #expect(s.answers[question] == nil)
            }
            s.visit(.senders)
            for word in MailWords.senders { s.tick(word, true) }
            s.tick(.safePhone, true)
            #expect(s.checked.count == 8 && s.marked.isEmpty)
            s.tick(.money, false)
            s.mark(.records, true)
            #expect(s.marked.isEmpty && !s.changed)
            s.mark(.senders, true)
            s.showHelp(.concern)
            s.mark(.senders, false)
            s.tick(.publicMail, false)
            s.visit(.post)
            #expect(s.help == .concern && s.section == .senders)
            #expect(s.words(.report).contains("1-877-876-2455"))
            #expect(s.words(.uncertain).contains("1-800-275-8777"))
            s.showHelp(.safety)
            #expect(s.words(.safePhone).contains("1-800-822-1065"))
            #expect(s.words(.safeForward).contains("PMB"))
            s.spanish.toggle()
            s.showHelp(nil)
            #expect(s.checked.count == 7 && s.marked == [.senders])
            #expect(!s.canSave)
            #expect(throws: MailError.stale) { try s.request() }
        }
    }

    @Test func allProgressTransitionsOnlyAffectOneTask() throws {
        let v = try AddressVectors.read()
        #expect(v.progress.count == 8)
        for start in v.progress {
            var original = OvernightTrip()
            try original.setupMail()
            if !start.isEmpty { try original.add(original.review(start)) }
            let bag = try original.task()
            let first = MailReview(original.board)
            #expect(first.marked.count == start.count && !first.changed)
            #expect(first.section == (MailSection.allCases.first(where: { !start.contains($0.step) }) ?? .post))
            for end in v.progress {
                var t = original
                var s = t.mailReview(end)
                s.visit(.post)
                s.answer(.household, .stay)
                s.visit(.senders)
                s.tick(.coverage, true)
                s.visit(.records)
                s.answer(.licensing, .current)
                s.showHelp(.concern)
                #expect(!s.canSave)
                s.showHelp(nil)
                s.spanish = true
                if start == end {
                    #expect(!s.changed)
                    #expect(throws: MailError.stale) { try s.request() }
                    continue
                }
                let previousCount = t.board.entries.count
                let request = try s.request()
                let id = try t.add(.mailReview(request))
                let row = try #require(t.board.entries.first { $0.streamId == id })
                guard case .moveMailReviewed(let value) = row.event else {
                    Issue.record("Missing review event")
                    continue
                }
                let serialized = String(decoding: try HomerJSON.encoder.encode(row.event), as: UTF8.self)
                for text in [
                    "Seattle", "Bellevue", "2027-", "coverage", "concern", "licensing", "money", "private", "Spanish",
                ] {
                    #expect(!serialized.contains(text))
                }
                #expect(!row.provenance.isEmpty && row.custodyLink == nil)
                #expect(value.steps == end && !value.whole)
                #expect(value.previousIds == original.mail.versions.map(\.id))
                #expect(t.board.entries.count == previousCount + 1)
                #expect(t.mail.steps == end)
                #expect(t.board.done.contains("supplies"))
                #expect(try t.task() == bag)
                #expect(try t.addressTask().done == (end.count == 3))
                #expect(t.board.done.contains(MailReminder.task) == (end.count == 3))
                let exported = t.visibleCalendar()
                #expect(exported.contains("Update mailing address") == (end.count != 3))
                #expect(!exported.contains("reviewed") && !exported.contains(t.mail.completion))
                let again = MailReview(t.board)
                #expect(again.checked.isEmpty && again.answers.isEmpty && again.help == nil)
                #expect(again.marked.count == end.count)
                #expect(throws: MailError.stale) { try t.add(.mailReview(request)) }
            }
        }
    }

    @Test func sameMailDatesAreIndependentOfCarrierAndMethod() throws {
        let v = try AddressVectors.read()
        #expect(v.edits.count == 17)
        for (name, keep) in v.edits {
            for marks in [[MailReviewStep.post], MailReminder.all] {
                var t = OvernightTrip()
                try t.setupMail(explicit: name != "selectedWindow")
                try t.add(t.review(marks))
                let prior = t.mail.contextKey
                let old = t.board
                var after: MoveBoard?
                switch name {
                case "same": break
                case "alterPickup": try t.book(.pickup, mailDay.shifted(-1))
                case "alterDelivery": try t.book(.delivery, mailDay.shifted(2))
                case "slip":
                    try t.book(.pickup, mailDay.shifted(15))
                    try t.book(.delivery, mailDay.shifted(16))
                    #expect(try t.addressTask().due == mailDay.shifted(1))
                case "origin": try t.setHomes(pickup: "Renton", delivery: "Bellevue")
                case "destination": try t.setHomes(pickup: "Seattle", delivery: "Tacoma")
                case "sameCity":
                    let c = t.context()
                    let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: c)
                    let a = HomeAddressSet(
                        type: "home.address_set", homeId: t.move.destinationHomeId, address: t.homes[1].address)
                    let event = try EventEnvelopeBuilder.makeEnvelope(
                        index: 1, householdId: t.move.householdId, streamType: .household,
                        streamId: t.move.householdId, event: .homeAddressSet(a), actor: actor, provenance: provenance,
                        proposalId: nil, context: c)
                    let revision = RouteRevision([event], for: t.move)
                    after = MoveBoard(move: t.move, homes: t.homes, events: t.records, routeRevision: revision)
                case "method": try t.add(.plan(.rental, .household, .timing, offer: nil))
                case "sameWindow": try t.select("Another mover")
                case "appointment": try t.book(.elevatorOrigin, mailDay)
                case "payment": try t.add(.money(.payment, .init(amountCents: 100, currency: "USD"), reason: "Office"))
                case "article": t.name = "Floor lamp"
                case "unusedQuote":
                    let terms = try #require(t.board.selected?.value.terms)
                    try t.add(.offer(terms, kind: .agreed, baseline: nil, document: nil))
                case "reopenPickup":
                    let id = try #require(old.bookings.first { $0.value.kind == .pickup }?.id)
                    try t.remove(id)
                case "selectedWindow": try t.select("Later delivery", until: mailDay.shifted(12))
                case "clock": t.records = t.records.map { $0.withRecordedAt(Date(timeIntervalSince1970: 1000)) }
                case "stage": try t.add(.stage(.transit))
                default: Issue.record("Unexpected shared edit \(name)")
                }
                let board = after ?? t.board
                let now = MailReminder(board)
                #expect((now.contextKey == prior) == keep, "\(name)")
                #expect(now.steps == (keep ? marks : []), "\(name)")
                #expect(now.done == (keep && marks.count == 3), "\(name)")
                #expect(board.done.contains("supplies"))
            }
        }
    }

    @Test func oldTimelineCheckStaysGeneralAndMayBeUndone() throws {
        var t = OvernightTrip()
        try t.setupMail()
        let old = MoveTaskChanged(type: "move.task_changed", moveId: t.move.id, key: "address", done: true)
        let event = try t.manual(event: .moveTaskChanged(old))
        t.records.append(event)
        #expect(t.mail.done && t.mail.manual && t.mail.steps.isEmpty)
        #expect(MailReview(t.board).mode == .manual)
        let initial = t.mail.completion
        #expect(throws: MailError.stale) { try t.add(.task("address", done: false)) }
        let swipe = try t.add(.task(initial, done: false))
        #expect(!t.mail.done && t.mail.steps.isEmpty)
        #expect(!t.board.done.contains(MailReminder.task))
        let newKey = t.mail.completion
        #expect(initial != newKey)
        try t.add(.task(newKey, done: true))
        #expect(t.mail.manual && t.mail.done)
        #expect(t.board.done.contains(MailReminder.task))
        #expect(throws: MailError.stale) { try t.add(.task(initial, done: false)) }
        try t.remove(swipe)
        #expect(!t.mail.done && t.mail.steps.isEmpty)
        #expect(!t.mail.incomplete)
        try t.add(t.review([.senders]))
        #expect(!t.mail.done && t.mail.steps == [.senders])
        try t.add(.stage(.closed))
        let closed = MailReview(t.board)
        #expect(closed.mode == .closed && !closed.canSave && !closed.canMark)
        #expect(throws: MailError.stale) { try t.add(.task(t.mail.completion, done: true)) }
    }
}
