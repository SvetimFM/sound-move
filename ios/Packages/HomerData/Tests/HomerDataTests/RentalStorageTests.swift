import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct RentalStorageTests {
    private func bytes(_ name: String = "fixtures/SeattleRentalFile/apartment") throws -> Data {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { url.deleteLastPathComponent() }
        return try Data(contentsOf: url.appendingPathComponent("schemas/\(name).json"))
    }

    private func visit(_ h: SeattleTestMove, index: Int = 0) throws -> RentalReview {
        let w = try SeattleFile(data: bytes()).walks[index].walk
        return try RentalReview(w, homes: RentalHomes(h.board))
    }

    @Test func aVisitCommitsBeforeTheScreenCanOpenTheSavedReport() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let review = try visit(h)
        var visible = try h.board
        let result = try MoveSaveStatus().recording(.rental, write: {
            try h.store.saveRental(review, context: h.command())
        }, refresh: { throw MoveInputError.reference })
        #expect(result.status.pending == .rental && visible.rentalRecords.isEmpty)
        let status = result.status.reload { visible = try h.board }
        #expect(status.pending == nil && visible.rentalRecords.map(\.id) == [result.value])
        var reopened = RentalSession(board: visible)
        try reopened.open(result.value, on: visible)
        #expect(reopened.snapshot == review.walk && !reopened.includeDescriptions)
    }

    @Test func twoWalksAndARepeatKeepTheirOwnIdentitiesAcrossRestart() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appendingPathComponent("rental.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let first = try visit(h)
        let second = try visit(h, index: 1)
        let later = try visit(h)
        let before = try h.board
        let count = try h.store.eventCount()
        let evidence = try h.store.custodyTrail(move: h.moveID, household: h.householdID)
        let one = try h.store.saveRental(first, context: h.command())
        let disk = try HouseholdStore(path: path)
        #expect(try disk.saveRental(first, context: h.command()) == one)
        #expect(try disk.eventCount() == count + 1)
        let two = try disk.saveRental(second, context: h.command())
        let again = try h.store.saveRental(later, context: h.command())
        let after = try h.board
        #expect(Set(after.rentalRecords.map(\.id)) == [one, two, again])
        #expect(Set([one, two, again]).count == 3)
        #expect(after.rentalRecords.filter { $0.value.walk == first.walk }.count == 2)
        #expect(after.rentalRecords.allSatisfy { !$0.fromGuide && $0.recordedAt == nil })
        #expect(after.stage == before.stage && after.done == before.done && after.bookings == before.bookings)
        #expect(after.journal.isEmpty && after.observations.isEmpty && after.charges.isEmpty)
        #expect(after.checks.isEmpty && after.captures.isEmpty && after.items.isEmpty)
        #expect(after.activity.filter { $0.title == "Rental walkthrough" }.count == 3)
        #expect(after.activity.allSatisfy { $0.detail?.contains("Gray") != true && $0.captureID == nil })
        #expect(try h.store.custodyTrail(move: h.moveID, household: h.householdID) == evidence)
        let today = CalendarDate(year: 2026, month: 12, day: 26)
        let instant = Date()
        func schedule(_ b: MoveBoard) -> Data {
            MoveCalendar(board: b, today: today, includeLabels: true, includeEarlier: true).export(now: instant)
        }
        #expect(schedule(after) == schedule(before))
        let event = try #require(after.entries.first { $0.streamId == one })
        #expect(event.custodySubject == nil && event.custodyLink == nil)
        try disk.saveMoveAction(
            .delete(one), moveID: h.moveID, householdID: h.householdID, context: h.command(), custody: h.command())
        #expect(throws: MoveInputError.reference) { try disk.saveRental(first, context: h.command()) }
        try h.store.append([event.withRecordedAt(Date())])
        let remaining = try #require(try HouseholdStore(path: path).moveBoard(id: h.moveID))
        #expect(Set(remaining.rentalRecords.map(\.id)) == [two, again])
        #expect(try disk.pendingEventDeletions().contains { $0.eventId == event.id && $0.subjectId == one })
        #expect(try !disk.pendingEnvelopes().contains { $0.id == event.id })
    }

    @Test func addressRevisionAndErasureBlockOldReviewsInTheWrite() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let pending = try visit(h)
        let home = try #require(try h.board.origin)
        let changed = try MoveAddress.locality(city: "Renton, WA")
        for address in [changed, home.address] {
            try h.store.append([Commands.setAddress(for: home, address: address, context: h.command())])
            #expect(throws: RentalIssue.stale) { try h.store.saveRental(pending, context: h.command()) }
        }
        let next = try visit(h)
        let late = try next.event(on: h.board, context: h.command())
        let keep = try h.store.saveRental(visit(h, index: 1), context: h.command())
        let row = try #require(try h.board.entries.first { $0.streamId == keep })
        let old = try h.store.reviewMoveRemoval(h.moveID, in: h.householdID)
        try h.store.removeMove(old, context: h.command())
        #expect(throws: MoveInputError.reference) { try h.store.saveRental(next, context: h.command()) }
        try h.store.append([row, late])
        #expect(try h.store.moveBoard(id: h.moveID) == nil)
        #expect(try h.store.pendingEnvelopes().allSatisfy { $0.id != row.id && $0.id != late.id })
        let removals = try h.store.pendingEventDeletions().map(\.eventId)
        #expect(removals.contains(row.id) && removals.contains(late.id))
    }

    @Test func twoPhonesPreserveIndependentVisitsEvenIfDeletionArrivedFirst() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let remote = try HouseholdStore()
        let seed = try h.store.pendingEnvelopes()
        try remote.append(seed)
        let context = CommandContext(deviceId: UUID(), hlcGenerator: HLCGenerator())
        let left = try visit(h)
        let right = try visit(h)
        let a = try h.store.saveRental(left, context: h.command())
        let b = try remote.saveRental(right, context: context)
        let remoteBoard = try #require(try remote.moveBoard(id: h.moveID))
        let second = try #require(remoteBoard.entries.first { $0.streamId == b })
        let first = try #require(try h.board.entries.first { $0.streamId == a })
        try h.store.append([second])
        #expect(Set(try h.board.rentalRecords.map(\.id)) == [a, b])
        let delete = try h.board.batch(.delete(a), context: h.command(), custody: h.command())
        try h.store.appendNative(delete)
        try remote.append(delete + [first])
        let after = try #require(try remote.moveBoard(id: h.moveID))
        #expect(after.rentalRecords.map(\.id) == [b])
        #expect(try remote.pendingEventDeletions().contains { $0.eventId == first.id })
    }

    @Test func aWrongTargetOrUnsafeLateObservationCannotEnterTheStore() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let r = try visit(h)
        let row = try r.event(on: h.board, context: h.command())
        let raw = String(decoding: try HomerJSON.encoder.encode(row), as: UTF8.self)
        let detail = try #require(r.walk.areas.first?.detail)
        let unsafe = raw.replacingOccurrences(of: detail, with: "gate code 321")
        let alternate = raw.replacingOccurrences(of: row.streamType.rawValue, with: StreamType.box.rawValue)
        #expect(unsafe != raw && alternate != raw)
        let before = try h.store.eventCount()
        for bad in [unsafe, alternate] {
            let event = try HomerJSON.decoder.decode(EventEnvelope.self, from: Data(bad.utf8))
            try h.store.append([event])
        }
        #expect(try h.store.eventCount() == before)
        let link = CustodyLink(
            version: 1, moveId: h.moveID, position: 1, previousSha256: nil, sha256: String(repeating: "a", count: 64))
        var obj = try #require(try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
        obj["custodyLink"] = try JSONSerialization.jsonObject(with: HomerJSON.encoder.encode(link))
        let tampered = try HomerJSON.decoder.decode(
            EventEnvelope.self, from: JSONSerialization.data(withJSONObject: obj))
        #expect(tampered.custodyLink == link)
        try h.store.append([tampered])
        let saved = try #require(try h.board.entries.first { $0.id == row.id })
        #expect(saved.custodyLink == nil && saved.custodySubject == nil)
    }

    @Test func portableReportsAreReviewedAndImportedAsUnlinkedObservations() throws {
        let secret = "Practice only 🌲 · Mudanza del café"
        let reader = try SeattleCopyReader(data: bytes("vectors/seattle-rental-locked"))
        let file = try reader.unlock(secret)
        #expect(file.version == "8" && file.walks.count == 2)
        let plain = try SeattleFile(data: bytes())
        #expect(file.walks == plain.walks && file.book == plain.book)
        let h = try SeattleTestMove(HouseholdStore())
        let pending = try visit(h)
        let count = try h.store.eventCount()
        let plan = try file.prepare(in: h.householdID, context: h.command())
        let next = try file.prepare(in: h.householdID, context: h.command())
        #expect(try h.store.eventCount() == count)
        try h.store.saveSeattleImport(plan)
        let added = try h.store.eventCount()
        try h.store.saveSeattleImport(plan)
        #expect(try h.store.eventCount() == added)
        try h.store.saveSeattleImport(next)
        let one = try #require(try h.store.moveBoard(id: plan.moveID))
        let two = try #require(try h.store.moveBoard(id: next.moveID))
        #expect(Set(one.rentalRecords.map(\.id)).isDisjoint(with: two.rentalRecords.map(\.id)))
        #expect(Set(one.rentalRecords.map(\.id)).isDisjoint(with: file.walks.map(\.id)))
        #expect(one.rentalRecords.map(\.fromGuide) == [true, true])
        #expect(Set(one.rentalRecords.map(\.value.walk)) == Set(file.walks.map(\.walk)))
        #expect(Set(one.rentalRecords.map(\.occurredAt)) == Set(file.walks.map(\.occurredAt)))
        #expect(one.done.contains(UtilityStop(one, home: .new).completion))
        #expect(!one.done.contains(UtilityStop(one, home: .old).completion))
        #expect(throws: RentalIssue.stale) { try pending.event(on: one, context: h.command()) }
        let old = try h.store.reviewMoveRemoval(plan.moveID, in: h.householdID)
        try h.store.removeMove(old, context: h.command())
        #expect(throws: SeattleFileError.account) { try h.store.saveSeattleImport(plan) }
        #expect(try h.store.moveBoard(id: next.moveID)?.rentalRecords == two.rentalRecords)
        #expect(try h.board.rentalRecords.isEmpty)
    }
}
