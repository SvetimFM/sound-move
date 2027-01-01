import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct RentalSessionTests {
    private let move = MoveProjection(
        id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
        captureIntent: nil)
    private let words = RentalWords()
    private func command() -> CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }
    private func enter(_ board: MoveBoard? = nil) throws -> RentalSession {
        var s = RentalSession(board: board)
        s.start(.leaving)
        s.draft.region = .seattle
        s.draft.checklist = .lost
        s.draft.keys = .waiting
        s.room()
        #expect(throws: RentalIssue.pickArea) { try s.prepare() }
        s.draft.room = .bedroom
        s.draft.number = 2
        s.edit(.floor)
        s.finding.choose(.concern)
        s.finding.detail = "Gray line near chair"
        s.finding.concerns = [.mark, .cleaning]
        s.finding.hasPhoto = true
        return s
    }
    @Test func publicSessionOnlyOffersAReviewedCopyWithoutDisclosureCarryover() throws {
        var s = try enter()
        let board = MoveBoard(move: move)
        #expect(s.pending && s.backWouldDiscard)
        let refused = s.back()
        #expect(!refused && s.step == .area)
        #expect(s.report(on: nil, words: words) == nil)
        try s.keep()
        s.edit(.windows)
        s.finding.choose(.blocked)
        try s.keep()
        try s.prepare()
        #expect(s.review == nil && s.step == .review)
        #expect(throws: RentalIssue.stale) { try s.saveCandidate(on: board) }
        s.preview()
        let report = try #require(s.report(on: nil, words: words))
        #expect(report.contains("Moving out · Bedroom 2"))
        #expect(!report.contains("Gray line") && !report.contains("Seattle"))
        #expect(s.report(on: board, words: words) == nil)
        s.includeDescriptions = true
        #expect(s.report(on: nil, words: RentalWords(spanish: true))?.contains("Gray line") == true)
        s.back()
        s.preview()
        #expect(s.report(on: nil, words: words) == report)
        s.back()
        s.back()
        s.edit(.windows)
        s.finding.detail = "Behind a bookshelf"
        s.back(discard: true)
        #expect(s.draft.areas.count == 2 && s.draft.areas.last?.detail == nil)
        s.edit(.windows)
        s.clearArea()
        s.back()
        #expect(s.step == .guide && s.draft.areas.count == 1)
        #expect(s.backWouldDiscard)
        s.start(.entering)
        #expect(s.draft.home == .leaving)
        s.back(discard: true)
        s.start(.entering)
        #expect(!s.pending && s.draft.home == .entering && s.draft.areas.isEmpty)
        #expect(s.draft.checklist == .unsure && s.draft.keys == .unsure && s.draft.region == .unsure)
    }

    @Test func anUnavailableVisitAfterStorageIsNeverAnotherSubmitOrShare() throws {
        let original = MoveBoard(move: move)
        var s = try enter(original)
        try s.keep()
        try s.prepare()
        s.includeDescriptions = true
        let committed = try s.saveCandidate(on: original)
        let event = try committed.event(on: original, context: command())
        let equal = try RentalReview(committed.walk, homes: committed.homes).event(on: original, context: command())
        let stored = MoveBoard(move: move, events: [event, equal])
        for (id, board) in [(event.streamId, nil as MoveBoard?), (event.streamId, original), (equal.streamId, stored)] {
            var broken = s
            let visible = broken.finishSaving(id, on: board)
            #expect(!visible && !broken.pending && !broken.includeDescriptions)
            #expect(broken.review == nil && broken.selected == nil && broken.snapshot == nil)
            #expect(broken.draft.areas.isEmpty && broken.step == .choose)
            #expect(throws: RentalIssue.stale) { try broken.saveCandidate(on: stored) }
            broken.preview()
            #expect(broken.report(on: stored, words: words) == nil)
        }
        let opened = s.finishSaving(event.streamId, on: stored)
        #expect(opened && s.step == .saved && s.selected?.id == event.streamId && !s.includeDescriptions)
        #expect(throws: RentalIssue.stale) { try s.saveCandidate(on: stored) }
        #expect(RentalSession.savedVisitNotice(spanish: true).contains("se guardó"))
        #expect(RentalSession.savedVisitNotice(spanish: false).contains("saved the visit"))
    }

    @Test func privacyFollowsHouseholdHomeAndSpecificVisitEvenWhenContentIsIdentical() throws {
        let start = MoveBoard(move: move)
        var s = try enter(start)
        try s.keep()
        try s.prepare()
        let candidate = try s.saveCandidate(on: start)
        let event = try candidate.event(on: start, context: command())
        let equal = try RentalReview(candidate.walk, homes: candidate.homes).event(on: start, context: command())
        let after = MoveBoard(move: move, events: [event, equal])
        #expect(after.rentalRecords.count == 2)
        #expect(throws: RentalIssue.stale) { try s.open(equal.streamId, on: after) }
        let other = MoveProjection(
            id: move.id, householdId: UUID(), originHomeId: move.originHomeId,
            destinationHomeId: move.destinationHomeId, dateWindow: nil, captureIntent: nil)
        #expect(throws: RentalIssue.stale) { try s.saveCandidate(on: MoveBoard(move: other)) }
        var redirected = s
        redirected.draft.number = 3
        #expect(throws: RentalIssue.stale) { try redirected.saveCandidate(on: start) }
        redirected.preview()
        #expect(redirected.report(on: start, words: words) == nil)
        let appeared = HomeProjection(
            id: move.originHomeId, householdId: move.householdId,
            address: try MoveAddress.locality(city: "Seattle, WA"), kind: nil)
        #expect(!s.current(on: MoveBoard(move: move, homes: [appeared])))
        try s.open(event.streamId, on: after)
        #expect(!s.pending && s.step == .saved && s.selected?.id == event.streamId)
        #expect(throws: RentalIssue.stale) { try s.saveCandidate(on: after) }
        s.preview()
        s.includeDescriptions = true
        #expect(s.report(on: after, words: words)?.contains("Gray line") == true)
        #expect(s.report(on: MoveBoard(move: move, events: [equal]), words: words) == nil)
        #expect(s.report(on: nil, words: words) == nil)
        s.back()
        s.another(sameRoom: true)
        #expect(s.draft.areas.isEmpty && s.draft.day == nil && s.draft.number == 2 && s.reused)
        #expect(!s.includeDescriptions && s.selected == nil && s.snapshot == nil)
    }
}
