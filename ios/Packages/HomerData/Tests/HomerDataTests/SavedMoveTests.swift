import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SavedMoveTests {
    private enum DisplayFailure: Error { case interrupted }

    private func record(
        _ action: MoveAction, _ h: SeattleTestMove, size: ShipmentReading? = nil,
        household: UUID? = nil
    ) throws -> UUID {
        try h.store.saveMoveAction(
            action, moveID: h.moveID, householdID: household ?? h.householdID,
            context: h.command(), custody: h.command(), measurement: size)
    }

    private func payment(_ offer: UUID, receipt: String, cents: Int = 29405) -> MoveAction {
        .money(.payment, .init(amountCents: cents, currency: "USD"), reason: receipt, link: .specified(offer))
    }

    @Test func interruptedPaymentReopensOnceAndAGenuineSecondReceiptSurvivesReplay() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("Store.sqlite").path
        let firstID: UUID
        let secondID: UUID
        let move: UUID
        let offer: UUID
        do {
            let h = try SeattleTestMove(HouseholdStore(path: path))
            move = h.moveID
            offer = try h.estimate()
            let previous = try h.board
            let entry = payment(offer, receipt: "Receipt A")
            var writes = 0
            var reads = 0
            let result = try MoveSaveStatus().recording(
                .init(entry),
                write: {
                    writes += 1
                    return try record(entry, h)
                },
                refresh: {
                    reads += 1
                    throw DisplayFailure.interrupted
                })
            firstID = result.value
            #expect(previous.charges.isEmpty && result.status.pending == .payment)
            let committed = try h.store.pendingEnvelopes()
            var status = result.status
            for _ in 1...2 {
                let pending = status
                #expect(throws: MoveSaveStatus.Waiting.self) {
                    try pending.recording(
                        .payment,
                        write: {
                            writes += 1
                            return try record(entry, h)
                        }, refresh: { reads += 1 })
                }
                status = pending.reload {
                    reads += 1
                    throw DisplayFailure.interrupted
                }
                #expect(status.pending == .payment && status.triedAgain)
            }
            var updated = previous
            status = status.reload {
                reads += 1
                updated = try #require(try h.store.helperBoard(id: move, household: h.householdID))
            }
            #expect(status == MoveSaveStatus() && reads == 4 && writes == 1)
            #expect(try h.store.pendingEnvelopes() == committed)
            #expect(updated.charges.map(\.id) == [firstID])
            #expect(updated.charges.first?.value.offerId == offer)
            #expect(MoveBalance(updated).linkedPaidCents == 29405)
            let later = payment(offer, receipt: "Receipt B")
            let other = try status.recording(
                .init(later),
                write: {
                    writes += 1
                    return try record(later, h)
                }, refresh: { updated = try h.board })
            secondID = other.value
            #expect(firstID != secondID && other.status.pending == nil && writes == 2)
            #expect(MoveBalance(updated).paidCents == 58810)
        }
        let reopened = try HouseholdStore(path: path)
        let cold = try #require(try reopened.moveBoard(id: move))
        #expect(cold.charges.map(\.id) == [firstID, secondID])
        #expect(cold.charges.map(\.value.reason) == ["Receipt A", "Receipt B"])
        #expect(cold.charges.allSatisfy { $0.value.offerId == offer })
        let other = try HouseholdStore()
        let events = try reopened.pendingEnvelopes()
        try other.append(events.reversed())
        try other.append(events)
        let remote = try #require(try other.moveBoard(id: move))
        #expect(remote.charges == cold.charges)
        #expect(MoveBalance(remote).paidCents == 58810 && MoveBalance(remote).requestedCents == 0)
    }

    @Test func rejectedSubmissionsCannotAcquireASuccessNotice() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.estimate()
        let before = try h.store.pendingEnvelopes()
        var read = false
        for (entry, target) in [
            (payment(id, receipt: "Empty", cents: 0), h.householdID),
            (payment(UUID(), receipt: "Stale"), h.householdID),
            (payment(id, receipt: "Wrong household"), UUID()),
        ] {
            #expect(throws: MoveInputError.self) {
                try MoveSaveStatus().recording(
                    .init(entry),
                    write: {
                        try record(entry, h, household: target)
                    }, refresh: { read = true })
            }
        }
        #expect(!read)
        #expect(try h.board.charges.isEmpty)
        #expect(try h.store.pendingEnvelopes() == before)
    }

    @Test func aRequestAndSizeAreOneSaveEvenIfTheHouseholdChangesBeforeTheScreenRefreshes() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let offer = try h.estimate()
        let entry = MoveAction.money(
            .extraRequested, .init(amountCents: 240000, currency: "USD"),
            reason: "Added volume", link: .specified(offer))
        let size = try ShipmentReading.parse(volume: "1,700", weight: "6500")
        var visible = try h.board
        func show(_ household: UUID) throws {
            guard let value = try h.store.helperBoard(id: h.moveID, household: household) else {
                throw MoveInputError.reference
            }
            visible = value
        }
        let result = try MoveSaveStatus().recording(
            .init(entry),
            write: {
                try record(entry, h, size: size)
            }, refresh: { try show(UUID()) })
        #expect(result.status.pending == .request && visible.charges.isEmpty)
        let again = result.status.reload { try show(UUID()) }
        #expect(again.pending == .request && visible.charges.isEmpty)
        let done = again.reload { try show(h.householdID) }
        #expect(done.pending == nil && visible.charges.map(\.id) == [result.value])
        #expect(visible.openIncidents.count == 1 && visible.measurements.count == 2)
        #expect(visible.measurements[result.value]?.value.volumeCuFt == 1700)
        #expect(MoveBalance(visible).requestedCents == 240000 && MoveBalance(visible).paidCents == 0)
    }

    @Test func aLaterRemovalWinsOverTheOutdatedReceipt() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.estimate()
        let result = try MoveSaveStatus().recording(
            .payment,
            write: {
                try record(payment(id, receipt: "Wrong amount"), h)
            }, refresh: { throw DisplayFailure.interrupted })
        #expect(try h.board.charges.count == 1)
        _ = try record(.delete(result.value), h)
        var visible: MoveBoard?
        let done = result.status.reload { visible = try h.board }
        #expect(done.pending == nil && visible?.charges.isEmpty == true)
        #expect(try MoveBalance(h.board).paidCents == 0)
    }

    @Test func interruptedIssueAndHomeWritesDoNotBecomeAnotherPaymentOrShipmentLine() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let request = try h.demand()
        let current = try h.board
        let issue = try #require(current.openIncidents.first)
        var answer = IssueRevision(issue, in: current)
        answer.remedy = "Check the additional volume"
        let edit = try MoveSaveStatus().recording(.issue, write: {
            try h.store.saveIssue(answer, context: h.command())
        }, refresh: { throw DisplayFailure.interrupted })
        #expect(edit.status.pending == .issue)
        var visible = current
        let ready = edit.status.reload { visible = try h.board }
        #expect(visible.issues.count == 1)
        #expect(visible.issues[request]?.value.remedy == "Check the additional volume")
        #expect(MoveBalance(visible).paidCents == 0 && MoveBalance(visible).requestedCents == 240000)

        try h.act(.stage(.closed))
        var order = try HomeAcquisition(h.board)
        order.line = .init("Washer")
        order.fields.room = "Laundry"
        order.fields.price = "749.50"
        order.confirmed = true
        let result = try ready.recording(.home, write: {
            try h.store.saveHomeChange(.acquire(order), context: h.command())
        }, refresh: { throw DisplayFailure.interrupted })
        #expect(result.status.pending == .home)
        let state = result.status.reload { visible = try h.board }
        #expect(state.pending == nil && visible.additions.count == 1 && visible.items.isEmpty)
        #expect(visible.settledRooms(matching: "Laundry").flatMap(\.items).count == 1)
        #expect(visible.charges.map(\.id) == [request] && visible.issues.count == 1)
        #expect(MoveBalance(visible).paidCents == 0 && MoveBalance(visible).requestedCents == 240000)
    }

    @Test func theCrewStartReturnedByTheStoreCanBeUsedAfterReload() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let mark = try CrewMoment(local: "2025-04-02 09:00", zone: "seattle").mark(.work, source: .entered)
        let action = MoveAction.crew(.start(mark, part: .wholeMove))
        let result = try MoveSaveStatus().recording(
            .init(action),
            write: {
                try record(action, h)
            }, refresh: { throw DisplayFailure.interrupted })
        #expect(result.status.pending == .crew)
        var actual: MoveBoard?
        let done = result.status.reload { actual = try h.board }
        let visible = try #require(actual)
        #expect(done.pending == nil && visible.crewLogs.map(\.id) == [result.value])
        let starting = try #require(visible.crewLogs.first)
        #expect(starting.current?.value.shift.marks == [mark])
        let drive = try CrewMoment(local: "2025-04-02 10:30", zone: "seattle").mark(.drive, source: .entered)
        _ = try record(.crew(.edit(starting, .mark(drive))), h)
        let after = try h.board
        #expect(after.crewLogs.count == 1)
        #expect(after.crewLogs.first?.current?.value.shift.marks == [mark, drive])
        #expect(after.charges.isEmpty)
    }
}
