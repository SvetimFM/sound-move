import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct CrewStorageTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    private func tap(_ minute: Int, _ activity: CrewStampActivity) throws -> CrewStamp {
        try .capture(activity, now: Date(timeIntervalSince1970: 1_790_000_000 + Double(minute * 60)), zone: .gmt)
    }
    private func save(_ action: CrewCommand, on board: MoveBoard, in store: HouseholdStore) throws {
        try store.saveMoveAction(
            .crew(action), moveID: board.move.id, householdID: board.move.householdId,
            context: context(), custody: context())
    }
    private func open(_ household: UUID) throws -> MoveOpening {
        try MoveOpening(
            household: household, origin: MoveAddress.locality(), destination: MoveAddress.locality(),
            date: nil, start: .crew(tap(0, .work)), context: context())
    }

    @Test func noSetupColdStartStaleSheetsAndIndependentRemoval() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("crew.sqlite").path
        let db = try HouseholdStore(path: path)
        let probe = try DatabaseQueue(path: path)
        let create = try Commands.createHousehold(context: context())
        let household = create[0].streamId
        try db.append(create)
        let start = try open(household)
        try probe.write {
            try $0.execute(
                sql: """
                    CREATE TRIGGER failLog BEFORE INSERT ON events WHEN NEW.type='move.shift_recorded'
                    BEGIN SELECT RAISE(ABORT,'No log'); END
                    """)
        }
        #expect(throws: DatabaseError.self) { try db.saveOpening(start) }
        #expect(try db.moves().isEmpty)
        try probe.write { try $0.execute(sql: "DROP TRIGGER failLog") }
        try db.saveOpening(start)
        let restarted = try HouseholdStore(path: path)
        func board() throws -> MoveBoard { try #require(try restarted.moveBoard(id: start.id)) }
        let first = try board()
        let original = try #require(first.crewLogs.first)
        #expect(original.open)
        #expect(first.charges.isEmpty && first.offers.isEmpty && first.bookings.isEmpty)
        #expect(first.entries.first?.custodyLink?.position == 1)
        let end = try tap(180, .end)
        try save(.edit(original, .mark(end)), on: first, in: restarted)
        let count = try restarted.eventCount()
        #expect(throws: CrewError.stale) { try save(.edit(original, .mark(tap(75, .drive))), on: first, in: restarted) }
        #expect(throws: CrewError.stale) { try save(.erase(original), on: first, in: restarted) }
        #expect(try restarted.eventCount() == count)
        let closed = try board()
        let log = try #require(closed.crewLogs.first)
        #expect(!log.open && log.versions.count == 2)
        #expect(closed.entries.last?.custodyLink?.position == 2)
        var entry = CrewBillInput()
        entry.recording = .minute
        entry.minimum = "60"
        entry.outside = "0"
        entry.basis = .crew
        entry.rate = "104.51"
        entry.chargedAmount = "316.45"
        try save(.edit(log, .details(.delivery, offer: nil, terms: entry.terms())), on: closed, in: restarted)
        let ready = try board()
        let reviewed = try #require(ready.crewLogs.first)
        let record = try #require(reviewed.current)
        #expect(try CrewReview(record.value.shift).price?.cents == 31353...31353)
        #expect(ready.charges.isEmpty)
        let removal = try restarted.reviewMoveRemoval(start.id, in: household)
        #expect(removal.crewLogs == 1)
        let late = try ready.record(.crew(.edit(reviewed, .remove(end))), context: context())
        try save(.start(tap(400, .drive), part: .delivery), on: ready, in: restarted)
        #expect(throws: MoveErasureError.changed) { try restarted.removeMove(removal, context: context()) }
        try save(.erase(reviewed), on: ready, in: restarted)
        let erased = try #require(try board().crewLogs.first)
        #expect(erased.id != reviewed.id && erased.open)
        #expect(throws: CrewError.stale) { try restarted.saveOpening(start) }
        let deletion = try ready.record(.crew(.erase(reviewed)), context: context())
        let remote = try HouseholdStore()
        try remote.append(create)
        try remote.append([deletion, late])
        let versions = ready.entries.filter { ready.crewID(for: $0.streamId) == reviewed.id }
        for replica in [restarted, remote] {
            try replica.append(Array(versions.reversed()) + start.events + [late, deletion])
            let next = try #require(try replica.moveBoard(id: start.id))
            #expect(!next.crewLogs.contains(where: { $0.id == reviewed.id }))
            let gone = Set(try replica.pendingEventDeletions().map(\.eventId))
            #expect(gone.contains(late.id))
            #expect(Set(versions.map(\.id)).isSubset(of: gone))
        }
        let after = try board()
        #expect(after.crewLogs.count == 1)
        let remaining = try probe.read { try Data.fetchAll($0, sql: "SELECT envelopeJSON FROM events") }
        #expect(!remaining.contains { String(decoding: $0, as: UTF8.self).contains("\"amountCents\":31645") })
        let last = try after.record(.crew(.edit(erased, .mark(tap(440, .work)))), context: context())
        try restarted.removeMove(restarted.reviewMoveRemoval(start.id, in: household), context: context())
        try restarted.append([last] + start.events)
        #expect(try restarted.moveBoard(id: start.id) == nil)
        #expect(
            try probe.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM events WHERE type='move.shift_recorded'") }
                == 0)
    }

    @Test func conflictingOfflineStopsAndLateRevision() throws {
        let db = try HouseholdStore()
        let create = try Commands.createHousehold(context: context())
        try db.append(create)
        let start = try open(create[0].streamId)
        try db.saveOpening(start)
        func board() throws -> MoveBoard { try #require(try db.moveBoard(id: start.id)) }
        let original = try board()
        let snapshot = try #require(original.crewLogs.first)
        let a = try original.record(.crew(.edit(snapshot, .mark(tap(120, .end)))), context: context())
        let b = try original.record(
            .crew(.edit(snapshot, .mark(tap(125, .end)))),
            context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        let c = try original.record(
            .crew(.edit(snapshot, .mark(tap(137, .end)))),
            context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        try db.append([b, a, b])
        let fork = try #require(try board().crewLogs.first)
        #expect(fork.current == nil && fork.conflict && fork.heads.count == 2)
        #expect(throws: CrewError.conflicting) { try save(.edit(fork, .mark(tap(128, .end))), on: original, in: db) }
        var firstReview = CrewResolution(fork, in: try board())
        #expect(firstReview.differences == ["Time marks"])
        firstReview.acknowledge(b.streamId, true)
        firstReview.acknowledge(UUID(), true)
        #expect(!firstReview.ready)
        #expect(throws: CrewError.conflicting) {
            try save(.choose(firstReview, version: a.streamId), on: original, in: db)
        }
        firstReview.acknowledge(a.streamId, true)
        #expect(firstReview.ready)
        try save(.choose(firstReview, version: a.streamId), on: original, in: db)
        let chosen = try #require(try board().crewLogs.first)
        #expect(try CrewReview(#require(chosen.current).value.shift).observed.work == 120)
        try db.append([c])
        #expect(throws: CrewError.stale) { try save(.erase(chosen), on: original, in: db) }
        let late = try #require(try board().crewLogs.first)
        #expect(late.conflict && late.heads.count == 2 && late.versions.count == 5)
        #expect(throws: CrewError.stale) { try save(.choose(firstReview, version: a.streamId), on: original, in: db) }
        var laterReview = CrewResolution(late, in: try board())
        #expect(laterReview.key != firstReview.key)
        #expect(laterReview.reviewed.isEmpty)
        for head in late.heads { laterReview.acknowledge(head.id, true) }
        try save(.choose(laterReview, version: c.streamId), on: original, in: db)
        #expect(try CrewReview(#require(try board().crewLogs.first?.current).value.shift).observed.work == 137)
    }
}
