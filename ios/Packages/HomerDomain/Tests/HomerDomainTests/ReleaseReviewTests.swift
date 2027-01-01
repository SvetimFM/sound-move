import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct ReleaseReviewTests {
    private struct Cases: Decodable {
        struct Row: Decodable {
            let kind, company, basis, demand, offered, paid, note: String
            let cents: [Int?]?
        }
        let cases: [Row]
    }

    @Test func commonInputsIncludeExplicitZeroAndNeverTurnAnInvalidPriceIntoMissing() throws {
        let cases = try VectorFixtures.decode(Cases.self, fromVector: "release-reports.json").cases
        #expect(cases.count == 81)
        #expect(throws: ReleaseProblem.choose) { try ReleaseInput().report() }
        for (index, row) in cases.enumerated() {
            var input = ReleaseInput()
            input.kind = .init(rawValue: row.kind)
            input.company = row.company
            input.basis = .init(rawValue: row.basis)
            input.demand = row.demand
            input.offered = row.offered
            input.paid = row.paid
            input.note = row.note
            if let expected = row.cents {
                let value = try input.report()
                #expect(
                    [value.demanded?.amountCents, value.offered?.amountCents, value.paid?.amountCents] == expected,
                    "row \(index)")
                #expect(value.kind.rawValue == row.kind && value.basis.rawValue == row.basis)
                #expect(value.company == (row.company.isEmpty ? nil : row.company))
            } else {
                #expect(throws: (any Error).self, "row \(index)") { try input.report() }
            }
        }
    }

    private static func usd(_ cents: Int) -> Money { .init(amountCents: cents, currency: "USD") }
    private static func report(_ kind: ReleaseReportKind = .bothRefused) -> ReleaseReport {
        .init(
            kind: kind, company: "Sample Transit", basis: .dueNow, demanded: usd(725000), offered: usd(533500),
            paid: usd(20000), note: "Private statement")
    }
    private struct TestMove {
        let device = UUID()
        let clock = HLCGenerator()
        let move = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
            dateWindow: nil, captureIntent: nil)
        var to = "OR"
        var history: [EventEnvelope] = []
        var box: BoxProjection {
            .init(
                id: device, householdId: move.householdId, homeId: move.originHomeId, roomId: move.id,
                number: 33, contentsSummary: "Private diary", fragile: false, captureIds: [], itemIds: [],
                custodyByPoint: [:])
        }
        var board: MoveBoard {
            let homes = [move.originHomeId, move.destinationHomeId].map { id in
                let a = Address(
                    line1: "881 Secret Avenue", line2: nil, city: "Seattle",
                    region: id == move.originHomeId ? "WA" : to,
                    postalCode: "", country: "US", latitude: nil, longitude: nil)
                return HomeProjection(id: id, householdId: move.householdId, address: a, kind: nil)
            }
            return MoveBoard(move: move, homes: homes, boxes: [box], events: history)
        }
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        @discardableResult mutating func act(_ command: MoveAction) throws -> UUID {
            let rows = try board.batch(command, context: context(), custody: context())
            history += rows
            return rows[0].streamId
        }
        mutating func offer(_ name: String, kind: MoveOfferRecordedKind = .estimate, baseline: UUID? = nil) throws
            -> UUID
        {
            let price = MoveTerms(
                vendor: name, role: .broker, carrier: "Named Transport", identifier: "USDOT 8888",
                quoteType: .nonbinding,
                total: ReleaseReviewTests.usd(485000), deposit: nil, pickup: nil, delivery: nil, valuation: .unknown,
                cancellationOn: nil,
                terms: "Unselected terms", written: true, surveyed: false, cashOnly: false, blankFields: false)
            return try act(.offer(price, kind: kind, baseline: baseline, document: nil))
        }
        func current() throws -> ReleaseReview {
            ReleaseReview(try #require(board.pendingRelease), in: board)
        }
        @discardableResult mutating func contact(_ kind: ReleaseContactKind, _ detail: String) throws -> UUID {
            let revision = try current().revision
            return try act(.releaseContact(revision, .init(kind: kind, detail: detail)))
        }
    }

    @Test func quickStartNeedsOnlyAnObservationAndSurvivesEveryPhase() throws {
        let r = ReleaseReport(
            kind: .noReply, company: nil, basis: .unknown, demanded: nil, offered: nil, paid: nil, note: nil)
        let address = try MoveAddress.locality()
        let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        let empty = try MoveOpening(
            household: UUID(), origin: address, destination: address, date: nil, start: .release(r), context: context)
        #expect(empty.events.count == 4)
        guard case .moveReleaseRecorded(let v) = empty.events.last?.event else {
            Issue.record("Missing report")
            return
        }
        #expect(v.moveId == empty.id && v.report == r && v.offerId == nil)
        var trip = TestMove()
        try trip.act(.money(.extraRequested, Self.usd(240000), reason: "Other charge"))
        let report = try trip.act(.release(r))
        let now = Date()
        for stage in MoveStageChangedStage.allKnown {
            try trip.act(.stage(stage))
            let board = trip.board
            #expect(board.pendingRelease?.id == report)
            #expect(board.firstRequest == nil)
            let focus = board.nextStep(today: .civil(now))
            let prompts = board.prompts(now: now)
            #expect(prompts.count <= 3)
            if stage == .closed {
                #expect(focus.destination == .household && prompts.first?.title == r.kind.label)
            } else {
                #expect(focus.title == r.kind.label && focus.destination == .issues)
                #expect(!prompts.contains { $0.id == focus.id })
            }
            if stage == .pickup || stage == .delivery { #expect(prompts.first?.destination == .truck) }
        }
    }

    @Test func moneyIsNotPostedAndApprovalIsNeverInferred() throws {
        var trip = TestMove()
        let baseline = try trip.offer("First Broker")
        try trip.act(.plan(.professional, .household, .cost, offer: baseline))
        try trip.act(.money(.extraRequested, Self.usd(240000), reason: "Unrelated"))
        try trip.act(.money(.payment, Self.usd(11566), reason: "Other payment"))
        let balance = MoveBalance(trip.board)
        let id = try trip.act(.release(Self.report(), offerID: baseline))
        #expect(MoveBalance(trip.board) == balance)
        #expect(balance.requestedCents == 240000 && balance.linkedPaidCents == 11566)
        let updated = try trip.offer("Different Broker", kind: .agreed, baseline: baseline)
        try trip.act(.plan(.professional, .household, .timing, offer: updated))
        let next = try trip.offer("Proposal", kind: .proposed, baseline: updated)
        #expect(throws: MoveInputError.reference) { try trip.act(.release(Self.report(), offerID: next)) }
        #expect(throws: MoveInputError.reference) { try trip.act(.release(Self.report(), offerID: UUID())) }
        #expect(try trip.current().offer?.id == baseline)
        let contact = try trip.contact(.office, "Private call")
        let review = try ClaimReview(board: trip.board, incidentID: id)
        var selection = ClaimSelection()
        let copy = try review.selected(selection)
        for expected in [
            "First Broker", "Named Transport", "$7,250.00", "location", "supervisor", "request for information",
        ] {
            #expect(copy.text.localizedCaseInsensitiveContains(expected), "\(expected)")
        }
        for hidden in [
            "Private", "Secret Avenue", "Different Broker", "Unselected terms", "$115.66", "$5,335.00", "$200.00",
            "$2,400.00", "110%",
        ] {
            #expect(!copy.text.contains(hidden), "\(hidden)")
        }
        selection.includeReleaseAmounts = true
        selection.records.insert(contact)
        let more = try review.selected(selection)
        #expect(more.text.contains("$5,335.00") && more.text.contains("$200.00") && more.text.contains("may overlap"))
        #expect(more.text.contains("Private call") && !more.text.contains("Private statement"))
        selection.records.insert(id)
        #expect(try review.selected(selection).text.contains("Private statement"))
        try trip.act(.delete(baseline))
        let detached = try ClaimReview(board: trip.board, incidentID: id)
        #expect(detached.release?.offer == nil)
        #expect(!detached.draft.text.contains("Different Broker") && !detached.draft.text.contains("First Broker"))
    }

    @Test func datesAndCarrierReportsCannotCheckCartonsOrResolveDisputes() throws {
        var trip = TestMove()
        let first = try trip.act(.release(Self.report(.late)))
        let last = try trip.act(.release(Self.report(.locationRefused)))
        let initial = try trip.current()
        #expect(initial.entry.id == last)
        let read = try ClaimReview(board: trip.board, incidentID: last).selected(ClaimSelection())
        let revision = IssueRevision(.release(initial.entry), in: trip.board)
        try trip.contact(.office, "Reached the office")
        let refreshed = try ClaimReview(board: trip.board, incidentID: last).selected(ClaimSelection())
        #expect(read.text == refreshed.text && read != refreshed)
        #expect(throws: ReleaseProblem.stale) {
            try trip.act(.releaseContact(initial.revision, .init(kind: .agency, detail: "Out of date")))
        }
        #expect(throws: IssueEditError.stale) { try revision.changes(in: trip.board, context: trip.context()) }
        try trip.act(.issue(last, .submitted, remedy: nil, amount: nil))
        #expect(trip.board.pendingRelease?.id == last)
        for kind in [ReleaseContactKind.agency, .partial, .released] {
            try trip.contact(kind, "Recorded a response")
            #expect(trip.board.pendingRelease?.id == last)
            #expect(Reconciliation(trip.board).unchecked == 1)
            #expect(trip.board.charges.isEmpty && trip.board.observations.isEmpty)
        }
        try trip.act(.issue(last, .resolved, remedy: "Released", amount: nil))
        #expect(trip.board.pendingRelease?.id == first)
        #expect(throws: ClaimReviewError.stale) { try ClaimReview(board: trip.board, incidentID: last) }
        try trip.act(.issue(last, .open, remedy: nil, amount: nil))
        try trip.contact(.correction, "Initial amount disputed")
        let corrected = try ClaimReview(board: trip.board, incidentID: last)
        #expect(!corrected.draft.text.contains("$7,250.00") && corrected.draft.text.contains("correction"))
        var selection = ClaimSelection()
        selection.includeReleaseAmounts = true
        #expect(throws: ReleaseProblem.correction) { try corrected.selected(selection) }
        #expect(trip.board.followups(for: first).isEmpty)
    }

    @Test func receiptChecksAreSeparateFromBillingAndDependOnTheWholeRoute() throws {
        for kind in ReleaseReportKind.allKnown {
            var trip = TestMove()
            try trip.act(.release(Self.report(kind)))
            let interstate = try trip.current()
            #expect((interstate.source == CarrierHelp.federalRefusal) == kind.refusal)
            try trip.contact(.refusal, "Company refused the location")
            let refusal = try trip.current()
            #expect(refusal.evidence.count == 5 && refusal.source == CarrierHelp.federalRefusal)
            #expect(refusal.evidence.contains { $0.contains("after payment") })
            trip.to = "WA"
            #expect(try trip.current().source == MoveRoute.washington.complaint)
            trip.to = ""
            #expect(try trip.current().source == nil)
            trip.to = "OR"
            try trip.act(.plan(.rental, .household, .cost, offer: nil))
            #expect(try trip.current().source == nil)
        }
    }

    @Test func invalidAndStaleDetailsStayOutOfTheRecord() throws {
        var trip = TestMove()
        for value in [Self.usd(-1), Self.usd(1_000_000_000), Money(amountCents: 10, currency: "CAD")] {
            let report = ReleaseReport(
                kind: .late, company: nil, basis: .unknown, demanded: nil, offered: value, paid: nil, note: nil)
            #expect(throws: MoveInputError.price) { try trip.act(.release(report)) }
        }
        try trip.act(.release(Self.report()))
        #expect(throws: ReleaseProblem.contact) { try trip.contact(.office, "  ") }
        #expect(throws: MoveInputError.access) { try trip.contact(.office, "Gate code 2468") }
        #expect(throws: MoveInputError.invalid) { try trip.contact(.unrecognized("action"), "x") }
        let owner = try trip.current()
        let other = TestMove()
        #expect(throws: ReleaseProblem.stale) {
            try other.board.record(
                .releaseContact(owner.revision, .init(kind: .agency, detail: "Wrong move")), context: other.context())
        }
    }

    @Test func removingOneFollowupRequiresTheCurrentRecordAndSameParent() throws {
        var trip = TestMove()
        let first = try trip.act(.release(Self.report(.late)))
        let old = try trip.contact(.agency, "First case contacted")
        let other = try trip.act(.release(Self.report()))
        let previous = try trip.current()
        #expect(trip.board.reportsForReview.first?.id == other)
        let child = try trip.contact(.correction, "First description was mistaken.")
        #expect(throws: ReleaseProblem.stale) { try trip.act(.removeRelease(previous.revision)) }
        let fresh = try trip.current()
        #expect(throws: ReleaseProblem.stale) { try trip.act(.removeRelease(fresh.revision, followupID: old)) }
        try trip.act(.removeRelease(fresh.revision, followupID: child))
        #expect(try trip.current().contacts.isEmpty)
        try trip.act(.issue(other, .resolved, remedy: "Confirmed", amount: nil))
        let row = try #require(trip.board.releases.last)
        let resolved = ReleaseReview(row, in: trip.board)
        #expect(resolved.outcomes.map(\.value.state) == [.resolved])
        try trip.act(.releaseContact(resolved.revision, .init(kind: .office, detail: "Last letter received")))
        #expect(trip.board.reportsForReview.first?.id == first)
        #expect(trip.board.issues[other]?.value.state == .resolved)
        #expect(trip.board.followups(for: other).count == 1)
    }

    @Test func replayAndDeletionCannotRevivePrivateContacts() throws {
        var trip = TestMove()
        let report = try trip.act(.release(Self.report()))
        let contact = try trip.contact(.office, "Private response")
        try trip.act(.issue(report, .open, remedy: "Private request", amount: nil))
        let second = try trip.act(.release(Self.report(.late)))
        try trip.contact(.promise, "Delivery on Tuesday")
        let before = trip.history
        trip.history = Array((before + before).reversed())
        #expect(trip.board.releases.count == 2 && trip.board.releaseContacts.count == 2)
        #expect(trip.board.followups(for: report).map(\.id) == [contact])
        #expect(trip.board.activity.contains { $0.detail == "Private response" })
        try trip.act(.delete(report))
        trip.history = Array(trip.history.reversed()) + before
        #expect(trip.board.releases.map(\.id) == [second])
        #expect(trip.board.releaseContacts.count == 1)
        #expect(trip.board.issues[report] == nil)
        #expect(!trip.board.activity.contains { $0.detail == "Private response" || $0.detail == "Private request" })
        #expect(trip.board.releaseContacts.first?.value.contact.detail == "Delivery on Tuesday")
    }
}

extension ReleaseReviewTests {
    @Test func oneConversationPerReportAndOnlyAtTheCurrentRevision() throws {
        var trip = TestMove()
        let broker = try trip.offer("Private Name")
        let first = try trip.act(.release(Self.report(), offerID: broker))
        let second = try trip.act(.release(Self.report(.noReply)))
        #expect(trip.board.deliveryReportLabel(first) == "Report 1")
        #expect(trip.board.deliveryReportLabel(second) == "Report 2")
        #expect(trip.board.reportsForReview.first?.id == second)
        #expect(trip.board.deliveryReportLabel(broker) == nil)
        let prior = try #require(AgencyCallSession(first, in: trip.board))
        let last = try #require(AgencyCallSession(second, in: trip.board))
        #expect(prior.call.parties == .broker && prior.call.notes == [.noBoth])
        #expect(last.call.parties == .desk && last.call.notes == [.noReply])
        #expect(prior.call.checked.isEmpty && !prior.call.disclosed)
        var detached = trip
        try detached.act(.delete(broker))
        #expect(!prior.isCurrent(on: detached.board))
        let missing = try #require(AgencyCallSession(first, in: detached.board))
        #expect(missing.call.parties == .desk && missing.call.notes == [.noBoth])
        #expect(AgencyCallSession(second, in: detached.board)?.call.notes == [.noReply])
        let original = trip.history
        var scratch = prior
        scratch.call.mark(.bill, true)
        scratch.call.showAmounts(true)
        #expect(scratch.call.figures.map(\.cents) == [725000, 533500, 20000])
        #expect(trip.history == original && prior.call.figures.isEmpty)
        #expect(AgencyCallSession(UUID(), in: trip.board) == nil)
        try trip.contact(.correction, "Private office correction")
        #expect(prior.isCurrent(on: trip.board) && !last.isCurrent(on: trip.board))
        let corrected = try #require(AgencyCallSession(second, in: trip.board))
        #expect(corrected.call.notes == [.reviewChanges] && !corrected.call.hasAmounts)
        try trip.act(.issue(first, .resolved, remedy: "Private result", amount: nil))
        #expect(!prior.isCurrent(on: trip.board) && corrected.isCurrent(on: trip.board))
        let closed = try #require(AgencyCallSession(first, in: trip.board))
        #expect(closed.call.notes == [.checkClosed] && !closed.call.hasAmounts)
        try trip.act(.issue(first, .open, remedy: "Waiting", amount: nil))
        let reopened = try #require(AgencyCallSession(first, in: trip.board))
        #expect(!closed.isCurrent(on: trip.board) && !prior.isCurrent(on: trip.board))
        #expect(reopened.call.notes == [.noBoth] && reopened.call.checked.isEmpty && !reopened.call.disclosed)
        trip.to = "WA"
        #expect(!reopened.isCurrent(on: trip.board))
        let local = try #require(AgencyCallSession(first, in: trip.board))
        #expect(local.call.route == .utcRoute && !local.call.refusalQuestions)
        try trip.act(.plan(.rental, .household, .cost, offer: nil))
        #expect(!local.isCurrent(on: trip.board))
        let rental = try #require(AgencyCallSession(first, in: trip.board))
        #expect(rental.call.route == .confirmRoute)
        #expect(!String(reflecting: rental).contains("Private") && !String(reflecting: rental).contains("Secret"))
        let entry = try #require(trip.board.releases.first { $0.id == first })
        let snapshot = ReleaseRevision(entry, in: trip.board)
        #expect(ReleaseReview(entry, in: trip.board).reportLabel == "Report 1")
        try trip.act(.removeRelease(snapshot))
        #expect(trip.board.deliveryReportLabel(first) == nil)
        #expect(trip.board.deliveryReportLabel(second) == "Report 1")
        #expect(!rental.isCurrent(on: trip.board) && AgencyCallSession(first, in: trip.board) == nil)
        #expect(AgencyCallSession(second, in: trip.board)?.call.notes == [.reviewChanges])
    }
}

extension ReleaseReviewTests {
    private struct DeliveryExample: Decodable {
        let kind, state, focus: String
        let updates: [String]
        let arrived, refusal: Bool
    }

    @Test func aDeliveryReminderUsesTheWholeHistoryOfOneReport() throws {
        let rows = try VectorFixtures.decode([DeliveryExample].self, fromVector: "delivery-updates.json")
        #expect(rows.count == 37)
        for row in rows {
            var trip = TestMove()
            let kind = ReleaseReportKind(rawValue: row.kind)
            let id = try trip.act(.release(Self.report(kind)))
            for update in row.updates {
                try trip.contact(.init(rawValue: update), "Private call \(update)")
            }
            if row.state != "open" {
                try trip.act(.issue(id, .init(rawValue: row.state), remedy: nil, amount: nil))
            }
            let board = trip.board
            let entry = try #require(board.releases.first)
            let review = ReleaseReview(entry, in: board)
            let notice = board.deliveryNotice(entry)
            #expect(review.notice == notice)
            #expect(notice.focus.rawValue == row.focus, "\(row)")
            #expect(notice.refusal == row.refusal)
            #expect(notice.releaseReported == row.arrived)
            #expect((review.source == CarrierHelp.federalRefusal) == row.refusal)
            #expect(AgencyCallSession(id, in: board)?.call.refusalQuestions == row.refusal)
            let title = try #require(
                [
                    "original": kind.label, "update": "Review delivery updates",
                    "submitted": "Follow up on delivery", "correction": "Review the delivery correction",
                    "arrival": "Review a reported delivery", "closed": "Resolved delivery report",
                ][row.focus])
            #expect(notice.title == title)
            let status = IssueRevision(.release(entry), in: board)
            #expect(status.title == title)
            #expect(status.deliveryRecord == review.recordedLine)
            #expect(review.recordedLine.hasPrefix("Report 1 · Recorded "))
            #expect(review.entry.value.report.kind == kind && review.contacts.count == row.updates.count)
            #expect(board.charges.isEmpty && Reconciliation(board).unchecked == 1)
            if row.state == "resolved" {
                #expect(board.pendingRelease == nil)
                continue
            }
            let prompt = board.nextStep(today: .civil(Date()))
            #expect(prompt.title == title && prompt.detail == notice.detail && prompt.destination == .issues)
            if row.arrived { #expect(prompt.detail.contains("each piece")) }
            if row.focus == "correction" {
                let draft = try ClaimReview(board: board, incidentID: id).draft.text
                #expect(prompt.detail.contains("correction"))
                #expect(!draft.contains(kind.label) && !draft.contains("Private") && !draft.contains("$7,250.00"))
                #expect(!review.evidence.contains { $0.contains("after payment") })
            }
        }
    }

    @Test func secondaryReminderAndReopeningKeepAVisibleCorrection() throws {
        var trip = TestMove()
        let id = try trip.act(.release(Self.report(.bothRefused)))
        try trip.contact(.correction, "First statement incorrect.")
        try trip.contact(.office, "An office called.")
        let next = try trip.act(.release(Self.report(.late)))
        let now = Date()
        let title = "Review the delivery correction"
        for stage in MoveStageChangedStage.allKnown {
            try trip.act(.stage(stage))
            let board = trip.board
            let prompts = board.prompts(now: now)
            #expect(prompts.count <= 3)
            #expect(board.pendingRelease?.id == next && board.reportsForReview.first?.id == next)
            #expect(
                prompts.contains {
                    $0.title == title && $0.detail.contains("correction") && $0.id == "release-" + id.uuidString
                })
            #expect(!prompts.contains { $0.title == ReleaseReportKind.bothRefused.label })
            let first = stage == .closed ? try #require(prompts.first) : board.nextStep(today: .civil(now))
            #expect(first.title == ReleaseReportKind.late.label)
            if stage == .pickup || stage == .delivery { #expect(prompts.first?.destination == .truck) }
            try trip.act(.issue(next, .resolved, remedy: nil, amount: nil))
            let current = trip.board
            #expect(current.pendingRelease?.id == id)
            let currentTitle =
                stage == .closed ? current.prompts(now: now).first?.title : current.nextStep(today: .civil(now)).title
            #expect(currentTitle == title)
            try trip.act(.issue(next, .open, remedy: nil, amount: nil))
            #expect(trip.board.pendingRelease?.id == next)
        }
        try trip.act(.issue(next, .resolved, remedy: nil, amount: nil))
        try trip.act(.issue(id, .resolved, remedy: nil, amount: nil))
        try trip.act(.issue(id, .open, remedy: nil, amount: nil))
        #expect(try trip.current().notice.title == title)
    }

    @Test func onlyRemovingTheLastCorrectionRestoresAnOriginalDraft() throws {
        var trip = TestMove()
        let id = try trip.act(.release(Self.report()))
        let a = try trip.contact(.correction, "Location known.")
        let office = try trip.contact(.office, "Spoke on Tuesday.")
        let stale = try trip.current()
        let b = try trip.contact(.correction, "No refusal.")
        #expect(throws: ReleaseProblem.stale) { try trip.act(.removeRelease(stale.revision, followupID: a)) }
        let both = try trip.current()
        #expect(both.removalWarning(for: a)?.contains("Another correction remains") == true)
        #expect(both.removalWarning(for: office) == nil && both.removalWarning(for: id) == nil)
        #expect(both.followupLabel(for: a) == "Follow-up 1")
        #expect(both.followupLabel(for: b) == "Follow-up 3")
        try trip.act(.removeRelease(both.revision, followupID: a))
        let one = try trip.current()
        try trip.act(.removeRelease(one.revision, followupID: office))
        let last = try trip.current()
        #expect(last.followupLabel(for: b) == "Follow-up 1" && last.followupLabel(for: a) == nil)
        #expect(
            one.hasCorrection && last.hasCorrection && last.removalWarning(for: b)?.contains("last correction") == true)
        let corrected = try ClaimReview(board: trip.board, incidentID: id)
        #expect(corrected.releaseAmounts.isEmpty && !corrected.draft.text.contains("$7,250.00"))
        try trip.act(.removeRelease(last.revision, followupID: b))
        let restored = try ClaimReview(board: trip.board, incidentID: id)
        #expect(restored.release?.notice.focus == .original)
        #expect(
            restored.draft.text.contains("$7,250.00")
                && restored.draft.text.contains(ReleaseReportKind.bothRefused.label))
        #expect(trip.board.charges.isEmpty && trip.board.pendingRelease?.id == id)
    }
}

extension ReleaseReviewTests {
    @Test func twoLikeNamedReportsOpenSeparatelyAndRemainDistinctAfterClosure() throws {
        var trip = TestMove()
        let a = try trip.act(.release(Self.report()))
        let b = try trip.act(.release(Self.report()))
        let now = Date()
        let snapshot = trip.board
        let main = snapshot.nextStep(today: .civil(now))
        let primary = try #require(main.incident)
        let older = try #require(snapshot.prompts(now: now, primary: main).compactMap(\.incident).first)
        #expect(primary.entryID == b && primary.deliveryLabel(on: snapshot) == "Report 2")
        #expect(older.entryID == a && older.deliveryLabel(on: snapshot) == "Report 1")
        #expect(snapshot.reports(focusing: primary).map(\.id) == [b])
        #expect(snapshot.reports(focusing: older).map(\.id) == [a])
        #expect(snapshot.reports(focusing: nil).map(\.id) == [b, a])
        let selected = try #require(snapshot.releases.first { $0.id == older.entryID })
        let revision = ReleaseRevision(selected, in: snapshot)
        try trip.act(.releaseContact(revision, .init(kind: .correction, detail: "First report only")))
        #expect(trip.board.followups(for: b).isEmpty && trip.board.followups(for: a).count == 1)
        #expect(trip.board.deliveryNotice(selected).hasCorrection)
        for state in [MoveIssueUpdatedState.submitted, .resolved, .open] {
            try trip.act(.issue(a, state, remedy: "Trace", amount: nil))
            #expect(trip.board.reports(focusing: older).map(\.id) == [a])
            #expect(trip.board.pendingRelease?.id == b)
        }
        try trip.act(.stage(.closed))
        let links = trip.board.prompts(now: now).compactMap(\.incident)
        #expect(links == [primary, older])
        let left = trip.board
        let earlier = ReleaseRevision(selected, in: left)
        try trip.act(.removeRelease(earlier))
        #expect(trip.board.reports(focusing: older).isEmpty)
        #expect(trip.board.reports(focusing: nil).map(\.id) == [b])
        #expect(primary.deliveryLabel(on: trip.board) == "Report 1")
        #expect(trip.board.reports(focusing: primary).map(\.id) == [b])
        for (move, household) in [(UUID(), trip.move.householdId), (trip.move.id, UUID())] {
            let other = MoveProjection(
                id: move, householdId: household, originHomeId: trip.move.originHomeId,
                destinationHomeId: trip.move.destinationHomeId, dateWindow: nil, captureIntent: nil)
            let foreign = IncidentTarget(b, on: MoveBoard(move: other, events: []))
            #expect(!foreign.belongs(to: trip.board) && foreign.deliveryLabel(on: trip.board) == nil)
            #expect(trip.board.reports(focusing: foreign).isEmpty)
        }
    }

    @Test func chargeAndItemRemindersKeepTheirOwnRecordsUntilReplaced() throws {
        let now = Date()
        var money = TestMove()
        let charge = try money.act(.money(.extraRequested, Self.usd(10500), reason: "Waiting time"))
        try money.act(.release(Self.report()))
        let payment = try #require(money.board.prompts(now: now).compactMap(\.incident).first)
        #expect(payment.entryID == charge && payment.deliveryLabel(on: money.board) == nil)
        #expect(money.board.reports(focusing: payment).map(\.id) == [charge])
        var trip = TestMove()
        let item = trip.box.id
        let missing = try trip.act(.condition(item, .box, .missing, detail: "Left behind", capture: nil))
        try trip.act(.release(Self.report(.late)))
        let report = try #require(trip.board.prompts(now: now).compactMap(\.incident).first)
        #expect(report.entryID == missing)
        #expect(trip.board.reports(focusing: report).map(\.id) == [missing])
        try trip.act(.condition(item, .box, .received, detail: "Arrived later", capture: nil))
        #expect(trip.board.reports(focusing: report).isEmpty)
        #expect(trip.board.pendingRelease != nil)
    }
}

extension ReleaseReviewTests {
    @Test func aFifthReportCanSurviveAnInterruptedReadAtTheDirectoryBoundary() throws {
        var trip = TestMove()
        let action = MoveAction.release(Self.report())
        let change = MoveSaveStatus.Change(action)
        #expect(change.title == "Delivery report saved")
        var initial = [UUID]()
        for _ in 0..<4 { initial.append(try trip.act(action)) }
        let before = trip.board
        #expect(before.targetForNewReport(initial[3], after: MoveSaveStatus()) == nil)
        let saved = try MoveSaveStatus().recording(change, write: { try trip.act(action) }) {
            throw MoveInputError.reference
        }
        #expect(saved.status.pending == .delivery)
        let target = try #require(before.targetForNewReport(saved.value, after: saved.status))
        #expect(before.reports(focusing: target).isEmpty)
        let again = saved.status.reload { throw MoveInputError.reference }
        #expect(again.pending == .delivery && again.triedAgain)
        let ready = again.reload {}
        #expect(ready.pending == nil)
        let refreshed = trip.board
        #expect(refreshed.targetForNewReport(saved.value, after: ready) == target)
        #expect(refreshed.reports(focusing: target).map(\.id) == [saved.value])
        #expect(refreshed.deliveryReportLabel(saved.value) == "Report 5")
        let revision = try trip.current().revision
        let call = MoveAction.releaseContact(revision, .init(kind: .office, detail: "Private"))
        #expect(MoveSaveStatus.Change(call) == .issue)
        let removal = MoveAction.removeRelease(revision)
        #expect(MoveSaveStatus.Change(removal) == .removal)
        try trip.act(removal)
        #expect(trip.board.reports(focusing: target).isEmpty)
        #expect(trip.board.releases.map(\.id) == initial)
    }

    @Test func theDirectoryAndWindowKeepAnOlderCorrectionActive() throws {
        var trip = TestMove()
        let charge = try trip.act(.money(.extraRequested, Self.usd(1050), reason: "Private charge reason"))
        try trip.act(.condition(trip.box.id, .box, .missing, detail: "Private condition", capture: nil))
        var reports = [UUID]()
        for _ in 0..<16 { reports.append(try trip.act(.release(Self.report()))) }
        let active = try #require(reports.last)
        let correction = try trip.contact(.correction, "Private contact correcting the request")
        for _ in 0..<17 { try trip.contact(.office, "Spoke with a supervisor") }
        try trip.act(.issue(reports[1], .submitted, remedy: "Private outcome", amount: nil))
        try trip.act(.issue(reports[4], .resolved, remedy: "Case closed", amount: nil))
        let board = trip.board
        let list = IncidentDirectory(board: board, reports: board.reportsForReview)
        #expect(list.rows.first?.id == active && list.rows.last?.id == reports[4])
        #expect(list.rows.count == 18)
        #expect(list.rows.first?.title == "Review the delivery correction")
        #expect(!String(reflecting: list.rows).contains("Private"))
        #expect(!String(reflecting: list.rows).contains("Sample Transit"))
        #expect(list.results(.init(query: "Report 16")).rows.map(\.id) == [active])
        #expect(list.results(.init(query: "Charge 1")).rows.map(\.id) == [charge])
        #expect(board.chargeReportLabel(charge) == "Charge 1")
        #expect(board.chargeReportLabel(active) == nil)
        let report = try #require(board.deliveryHistoryTarget(active))
        #expect(report == board.deliveryHistoryTarget(correction))
        #expect(report.label(on: board) == "Report 16")
        #expect(board.deliveryHistoryTarget(charge) == nil)
        #expect(IncidentTarget(charge, on: board).label(on: board) == "Charge 1")
        #expect(board.deliveryHistoryTarget(reports[4])?.entryID == reports[4])
        #expect(list.results(.init(query: "extra charge")).rows.map(\.id) == [charge])
        #expect(list.results(.init(query: "10.50")).rows.isEmpty)
        #expect(!String(reflecting: list.rows).contains("10.50"))
        #expect(board.reports(focusing: IncidentTarget(charge, on: board)).first?.title.contains("10.50") == true)
        #expect(list.results(.init(query: "Box 33")).count == 1)
        #expect(list.results(.init(kind: .release, state: .submitted)).rows.map(\.id) == [reports[1]])
        let view = try trip.current()
        #expect(view.latestCorrectionPage == 2 && view.contacts.first?.id == correction)
        #expect(view.removalWarning(for: correction) != nil)
        let review = try ClaimReview(board: board, incidentID: active)
        #expect(!review.draft.text.contains("Private") && review.releaseAmounts.isEmpty)
        var selected = ClaimSelection()
        selected.records.insert(correction)
        #expect(try review.selected(selected).text.contains("Private contact correcting"))
        try trip.act(.removeRelease(view.revision, followupID: correction))
        let updated = try trip.current()
        #expect(updated.latestCorrectionPage == nil && !updated.hasCorrection)
        #expect(trip.board.deliveryHistoryTarget(correction) == nil)
        #expect(updated.contacts.count == 17 && trip.board.charges.count == 1)
    }
}
