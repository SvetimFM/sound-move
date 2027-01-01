import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SeattleStreetTests {
    private let today = CalendarDate(year: 2027, month: 4, day: 2)

    private func save(_ h: SeattleTestMove, _ action: MoveAction) throws {
        try h.store.saveMoveAction(
            action, moveID: h.moveID, householdID: h.householdID,
            context: h.command(), custody: h.command())
    }

    private func task(_ board: MoveBoard, _ side: String = "pickup") throws -> MoveTask {
        try #require(board.schedule(today: today).first { $0.id == "post-" + side })
    }

    @Test func leavingAndReturningDoesNotRestoreOldPermission() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let destination = try #require(try h.board.destination)
        let site = try MoveAddress.locality(city: "Seattle", state: "WA")
        try h.store.append([Commands.setAddress(for: destination, address: site, context: h.command())])
        var choice = try MethodChoice(h.board, now: Date())
        choice.method = .container
        choice.answers.placement = true
        try save(h, .chooseMethod(choice))
        let original = try h.board
        let origin = try #require(original.origin)
        let before = try task(original)
        let other = try task(original, "delivery")
        try save(h, .task(before.completionKey, done: true))
        try save(h, .task(other.completionKey, done: true))
        try save(h, .task("supplies", done: true))
        #expect(try task(h.board).done)
        #expect(try !h.board.needsPlacementReview)

        // The street differs but both addresses are in Seattle. Sync may
        // deliver the two address changes together in reverse order.
        let away = try Commands.setAddress(for: origin, address: site, context: h.command())
        let back = try Commands.setAddress(for: origin, address: origin.address, context: h.command())
        try h.store.append([back, away])
        let now = try h.board
        #expect(now.origin == origin)
        #expect(now.needsPlacementReview)
        #expect(now.methodAnswers.placement == nil)
        #expect(try !task(now).done)
        #expect(try task(now, "delivery").done)
        #expect(try task(now, "delivery").completionKey == other.completionKey)
        #expect(now.done.contains("supplies"))
        #expect(now.entries.allSatisfy { $0.streamType == .moveEntry })
        let count = try h.store.eventCount()
        #expect(throws: MoveInputError.reference) { try save(h, .task(before.completionKey, done: true)) }
        #expect(try h.store.eventCount() == count)
        let after = try task(now)
        #expect(after.completionKey != before.completionKey)
        try save(h, .task(after.completionKey, done: true))
        let second = try HouseholdStore()
        try second.append(h.store.pendingEnvelopes().reversed())
        let reopened = try #require(try second.moveBoard(id: h.moveID))
        #expect(try task(reopened).done)
        #expect(try task(reopened).completionKey == after.completionKey)
        #expect(reopened.needsPlacementReview)
        var verify = MethodChoice(reopened, now: Date())
        verify.answers.placement = true
        try save(h, .chooseMethod(verify))
        #expect(try !h.board.needsPlacementReview)
    }

    @Test func reenteringTheOldStartAndResolvingAConflictNeedNewChecks() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let original = try h.board
        let day = try #require(original.pickup?.earliestOn)
        let before = try task(original)
        try save(h, .task(before.completionKey, done: true))
        for when in [day.shifted(-1), day] {
            try h.store.append(
                Commands.changeDateWindow(
                    householdId: h.householdID, moveId: h.moveID,
                    dateWindow: .init(earliestOn: when, latestOn: when, flexibility: .exact),
                    reason: nil, context: h.command()))
        }
        #expect(try task(h.board).due == before.due)
        #expect(try !task(h.board).done)
        let base = try h.board
        let first = try base.record(.book(.pickup, "Confirmed", day, day), context: h.command())
        let second = try base.record(
            .book(.pickup, "Alternate", day.shifted(3), day.shifted(3)),
            context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        try h.store.append([first])
        let agreed = try task(h.board)
        try save(h, .task(agreed.completionKey, done: true))
        try h.store.append([second])
        #expect(try task(h.board).due == nil)
        let group = try #require(try h.board.competingDates.first)
        try save(h, .chooseBooking(group, keeping: first.streamId))
        let kept = try task(h.board)
        #expect(kept.due == agreed.due && !kept.done)
        #expect(kept.completionKey != agreed.completionKey)
    }
}
