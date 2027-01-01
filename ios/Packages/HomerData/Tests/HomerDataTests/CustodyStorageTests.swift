import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

extension SeattleTestMove {
    fileprivate func saveEvidence(_ action: MoveAction) throws {
        try store.saveMoveAction(
            action, moveID: moveID, householdID: householdID, context: command(), custody: command())
    }
    fileprivate var evidence: CustodyTrail {
        get throws { try store.custodyTrail(move: moveID, household: householdID) }
    }
    fileprivate func log(_ note: String) throws -> EventEnvelope {
        try board.record(.journal(.note, note, capture: nil), context: command())
    }
    fileprivate func newBox() throws -> UUID {
        let (id, row) = try BoxCommands.addBox(
            householdId: householdID, homeId: board.move.originHomeId,
            roomId: roomID, number: 24, contentsSummary: "Kitchen", fragile: true,
            captureIds: [], itemIds: [], context: command())
        try store.appendNative([row])
        return id
    }
}

@Suite struct CustodyStorageTests {
    private let amount = Money(amountCents: 240000, currency: "USD")

    @Test func savedBeforeTheFirstSyncAndStableAfterServerConfirmation() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let path = base.appendingPathComponent("record.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        #expect(try h.evidence.reference == nil)
        let first = try h.log("Parked near dock")
        try h.store.appendNative([first, first])
        try h.saveEvidence(.stage(.pickup))
        try h.saveEvidence(.money(.extraRequested, amount, reason: "Long carry"))
        try h.store.appendNative([first])
        let pickup = try h.evidence
        #expect(pickup.matching == 3 && pickup.unconfirmed == 3 && pickup.unlinked == 0)
        let waiting = try h.store.pendingEnvelopes().filter { $0.custodySubject != nil }
        #expect(waiting.compactMap { $0.custodyLink?.position } == [1, 2, 3])
        #expect(waiting.first?.custodyLink?.previousSha256 == nil)
        #expect(waiting.last?.custodyLink?.previousSha256 == waiting[1].custodyLink?.sha256)
        let reference = try #require(pickup.reference)
        let disk = try HouseholdStore(path: path)
        #expect(try disk.custodyTrail(move: h.moveID, household: h.householdID) == pickup)
        let when = Date(timeIntervalSince1970: 1_900_000_999)
        // Acknowledgement may carry only the original command data. It
        // never replaces what was saved, even when retried with another date.
        try disk.append(waiting.reversed().map { $0.withoutCustodyLink.withRecordedAt(when) })
        try disk.append(waiting.map { $0.withRecordedAt(when.addingTimeInterval(1000)) })
        let confirmed = try h.evidence
        #expect(confirmed.entries.allSatisfy { $0.recordedAt == when })
        #expect(confirmed.compare(reference) == .same)
        try h.store.appendNative([h.log("Loading finished")])
        let next = try h.evidence
        #expect(next.entries.first?.position == 4 && next.matching == 4)
        #expect(next.compare(reference) == .different)
        let old = try disk.allEnvelopes(householdId: h.householdID)
        let restored = try HouseholdStore()
        try restored.append(Array(old.reversed()))
        try restored.append(old)
        #expect(try restored.custodyTrail(move: h.moveID, household: h.householdID) == next)
    }

    @Test func aSecondMoveAndASecondWriterHaveIndependentReferences() async throws {
        let left = try SeattleTestMove(HouseholdStore())
        try left.saveEvidence(.journal(.crew, "First office", capture: nil))
        let first = try left.evidence
        let opening = try MoveOpening(
            household: left.householdID, origin: MoveAddress.locality(city: "Seattle", state: "WA"),
            destination: MoveAddress.locality(city: "Tacoma", state: "WA"), date: nil,
            start: .extra(amount, reason: "Another move"), context: left.command())
        try left.store.saveOpening(opening)
        #expect(try left.evidence == first)
        let other = try left.store.custodyTrail(move: opening.id, household: left.householdID)
        #expect(other.matching == 1 && other.entries.first?.position == 1)
        #expect(other.reference != first.reference)
        #expect(throws: MoveInputError.reference) { try left.store.custodyTrail(move: opening.id, household: UUID()) }

        let cloud = InMemoryCloud()
        let right = try HouseholdStore()
        func sync(_ store: HouseholdStore) throws -> HouseholdSyncer {
            try HouseholdSyncer(
                store: store, transport: InMemorySyncTransport(cloud: cloud), keyStore: InMemoryHouseholdKeyStore(),
                blobStore: makeTestBlobStore(), documentBlobStore: makeTestDocumentBlobStore())
        }
        let a = try sync(left.store)
        let b = try sync(right)
        try await a.syncOnce()
        try await b.syncOnce()
        let board = try #require(try right.moveBoard(id: left.moveID))
        let ctx = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        let second = try board.record(.journal(.note, "Away from network", capture: nil), context: ctx)
        try right.appendNative([second])
        try left.saveEvidence(.stage(.pickup))
        let pendingRight = try right.custodyTrail(move: left.moveID, household: left.householdID)
        #expect(pendingRight.entries.compactMap(\.position).sorted() == [1, 1])
        try await b.syncOnce()
        try await a.syncOnce()
        try await b.syncOnce()
        let fromA = try left.evidence
        let fromB = try right.custodyTrail(move: left.moveID, household: left.householdID)
        #expect(fromA.writerCount == 2 && fromA.matching == 3)
        #expect(fromA.unconfirmed == 0 && fromB.unconfirmed == 0)
        #expect(fromA.reference == fromB.reference && fromA.reference != first.reference)
        #expect(fromA.entries.compactMap(\.position).sorted() == [1, 1, 2])
        #expect(try right.custodyTrail(move: opening.id, household: left.householdID).reference == other.reference)
    }

    @Test func boxAndLooseChecksAreIndependentEventsAndEraseWithTheirSubjects() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Lamp")
        let item = try #require(try h.board.items.first)
        let box = try h.newBox()
        let old = try h.store.recordBoxCustody(
            householdId: h.householdID, boxId: box, custodyPoint: .packed, who: .me,
            occurredAt: Date(), context: h.command())
        #expect(old.custodyLink?.position == 1)
        try h.saveEvidence(.stage(.pickup))
        try h.saveEvidence(.condition(box, .box, .loaded, detail: "Tape good", capture: nil))
        try h.saveEvidence(.condition(item.id, .item, .loaded, detail: nil, capture: nil))
        try h.saveEvidence(.stage(.delivery))
        try h.saveEvidence(.condition(item.id, .item, .missing, detail: "One lamp", capture: nil))
        try h.saveEvidence(.condition(item.id, .item, .received, detail: "Located", capture: nil))
        try h.saveEvidence(.journal(.note, "Keep", capture: nil))
        let before = try h.evidence
        #expect(before.matching >= 8 && before.concerns.isEmpty && before.unlinked == 0)
        #expect(before.entries.contains { $0.title == "Missing" })
        #expect(before.entries.contains { $0.title == "Received" })
        let reference = try #require(before.reference)
        let remove = try h.store.reviewRemoval(of: item)
        try h.store.removeItem(remove, including: [], context: h.command())
        let partial = try h.evidence
        #expect(partial.compare(reference) == .different)
        #expect(!partial.entries.contains { $0.title == "Missing" })
        #expect(partial.concerns.contains { $0.status == .missing })
        try h.store.append([BoxCommands.deleteBox(householdId: h.householdID, boxId: box, context: h.command())])
        try h.store.append([old])
        let gone = try h.evidence
        #expect(gone.files.isEmpty && !gone.entries.contains { $0.id == old.id })
        #expect(throws: BoxCommandError.boxNotFound) {
            try h.store.recordBoxCustody(
                householdId: h.householdID, boxId: box, custodyPoint: .delivered, who: .me,
                occurredAt: Date(), context: h.command())
        }
        try h.store.appendNative([h.log("Further correction")])
        #expect(try h.evidence.entries.count == gone.entries.count + 1)
    }

    @Test func aFailedSecondEntryCannotLeaveAnIndexOrMoveTheNextPosition() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }
        let path = base.appendingPathComponent("record.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let queue = try DatabaseQueue(path: path)
        try h.store.appendNative([h.log("First")])
        let before = try h.evidence
        let next = try h.log("Second")
        let last = try h.log("Third")
        let rows = [next, last]
        try queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER stop BEFORE UPDATE OF custodyPosition ON events
                    WHEN NEW.custodyPosition = 3 BEGIN SELECT RAISE(ABORT, 'test only'); END;
                    """)
        }
        #expect(throws: DatabaseError.self) { try h.store.appendNative(rows) }
        #expect(try h.evidence == before)
        try queue.write { try $0.execute(sql: "DROP TRIGGER stop") }
        try h.store.appendNative(rows)
        #expect(try h.evidence.matching == 3)
        let past = try h.store.allEnvelopes(householdId: h.householdID)
        let removal = try h.store.reviewMoveRemoval(h.moveID, in: h.householdID)
        try h.store.removeMove(removal, context: h.command())
        try h.store.append(past)
        #expect(throws: MoveInputError.reference) { try h.store.custodyTrail(move: h.moveID, household: h.householdID) }
        let remaining = try queue.read {
            try Int.fetchOne(
                $0, sql: "SELECT COUNT(*) FROM events WHERE custodyMoveId IS NOT NULL OR custodyPosition IS NOT NULL")
        }
        #expect(remaining == 0)
        let retired = try h.store.allEnvelopes(householdId: h.householdID)
        #expect(retired.allSatisfy { $0.custodyLink == nil })
        let copy = try HouseholdStore()
        try copy.append(retired)
        try copy.append(past)
        #expect(try copy.allEnvelopes(householdId: h.householdID).allSatisfy { $0.custodyLink == nil })
    }

    @Test func aPortableHistoryIsNeverRetrofittedWithNativeChecks() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let url = root.appendingPathComponent(
            "HomerContracts/Tests/HomerContractsTests/Fixtures/SeattleGuide/example.json")
        let file = try SeattleFile(data: Data(contentsOf: url))
        let h = try SeattleTestMove(HouseholdStore())
        let batch = try file.prepare(in: h.householdID, context: h.command())
        try h.store.saveSeattleImport(batch)
        let older = try h.store.custodyTrail(move: batch.moveID, household: h.householdID)
        #expect(!older.entries.isEmpty && older.unlinked == older.entries.count)
        #expect(older.reference != nil && older.matching == 0)
        let b = try #require(try h.store.moveBoard(id: batch.moveID))
        let note = try b.record(.journal(.note, "At the door", capture: nil), context: h.command())
        try h.store.appendNative([note])
        let current = try h.store.custodyTrail(move: batch.moveID, household: h.householdID)
        #expect(current.matching == 1 && current.unlinked == older.unlinked)
        #expect(current.reference != older.reference)
        try h.store.wipeLocalHouseholdCompletely(
            householdId: h.householdID, captureBlobStore: makeTestBlobStore(),
            documentBlobStore: makeTestDocumentBlobStore(), keyStore: InMemoryHouseholdKeyStore())
        try h.store.append(batch.events + [note])
        #expect(try h.store.allEnvelopes(householdId: h.householdID).isEmpty)
    }

    #if DEBUG
    @Test func largeMoveCanBeCheckedWithNoFilesOrNetwork() throws {
        let device = UUID()
        let clock = HLCGenerator()
        func cmd() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let store = try HouseholdStore()
        let household = try Commands.createHousehold(context: cmd())
        try store.append(household)
        let id = try SeattleDemo.seed(.large, store: store, today: .init(year: 2027, month: 2, day: 14), context: cmd)
        let result = try store.custodyTrail(move: id, household: household[0].streamId)
        #expect(result.entries.count >= 247)
        #expect(result.matching == result.entries.count && result.unlinked == 0)
        let check = try #require(result.reference)
        #expect(check.count == 67)
        let copy = try HouseholdStore()
        let existing = try store.pendingEnvelopes()
        try copy.append(Array(existing.reversed()))
        #expect(try copy.custodyTrail(move: id, household: household[0].streamId).compare(check) == .same)
    }
    #endif
}
