import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct PhoneListStorageTests {
    private let sample = "Práctica · six chairs & café"

    private var root: URL {
        var parent = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { parent.deleteLastPathComponent() }
        return parent.appendingPathComponent("schemas")
    }
    private var fixture: URL { root.appendingPathComponent("fixtures/SeattleProtectedList/known.json") }

    private func inventory(_ h: SeattleTestMove) throws -> PhoneList {
        let rows = try RoomList.parse(
            #"""
            Item,Quantity,Room,Type,Plan,Fragile
            Chair,6,Comedor,item,move,no
            "Table, ""Maple""",1,Comedor,item,move,yes
            Bookcase,2,Studio,item,donate,no
            Café,1,Cocina,box,move,yes
            """#)
        var selection = try RoomListReview(rows, on: h.board)
        selection.confirmCounts(true)
        try h.store.saveRoomList(selection, context: h.command())
        var list = try PhoneList(h.board)
        list.names(rooms: true, items: true)
        list.selectVisible(true)
        list.confirm(true)
        return list
    }

    @Test func interoperableListUsesExistingReviewAndSavesOnlyAcceptedRows() throws {
        let file = try ProtectedRoomList(ProtectedRoomList.bytes(fixture))
        let rows = try file.open(sample.decomposedStringWithCanonicalMapping)
        let expected = try PhoneListFile.read(Data(contentsOf: root.appendingPathComponent("vectors/phone-list.csv")))
        #expect(rows == expected)
        let h = try SeattleTestMove(HouseholdStore())
        try h.act(.money(.extraRequested, .init(amountCents: 145000, currency: "USD"), reason: "Old charge"))
        let before = try h.board
        var review = try RoomListReview(rows, on: before)
        #expect(!review.checked && !review.ready)
        #expect(review.summary.boxes == 1 && review.summary.pieces == 7 && review.summary.excluded == 2)
        #expect(throws: RoomListError(.approval)) { try h.store.saveRoomList(review, context: h.command()) }
        try review.include(4, false)
        review.confirmCounts(true)
        let command = h.command()
        try h.store.saveRoomList(review, context: command)
        let board = try h.board
        #expect(board.charges == before.charges && board.observations.isEmpty)
        let box = try #require(board.boxes.first)
        #expect(
            board.boxes.count == 1 && box.number == 1 && box.fragile && box.itemIds.isEmpty
                && box.custodyByPoint.isEmpty)
        #expect(box.contentsSummary == "Phone carton 7 · Café")
        #expect(board.items.count == 2 && board.items.first { $0.label == "Chair" }?.quantity == 6)
        let again = try RoomListReview(rows, on: board)
        #expect(again.summary.alreadyListed == [2, 3, 5] && !again.ready)
        let log = String(decoding: try HomerJSON.encoder.encode(h.store.pendingEnvelopes()), as: UTF8.self)
        for value in [sample, PhoneListFile.format, "Room,Item,Quantity", "known.json", "Bookcase", "Room B"] {
            #expect(!log.contains(value))
        }
        #expect(throws: RoomListError(.stale)) { try h.store.saveRoomList(review, context: command) }
    }

    @Test func twoRealSavesOneApprovedListAndNoOtherRecords() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let list = try inventory(h)
        let before = try h.store.eventCount()
        let one = try ProtectedRoomList.prepare(list, sample, sample.decomposedStringWithCanonicalMapping)
        let two = try ProtectedRoomList.prepare(list, sample, sample)
        let a = try ProtectedRoomList(one)
        let b = try ProtectedRoomList(two)
        #expect(a.salt != b.salt && a.nonce != b.nonce && a.sealed != b.sealed)
        let text = String(decoding: one, as: UTF8.self)
        for word in ["Café", "Chair", "Seattle", "Studio", sample, "Comedor", "password", h.householdID.uuidString] {
            #expect(!text.contains(word))
        }
        let delivered = try a.open(sample)
        #expect(delivered == list.summary.selected.map(\.value))
        #expect(try b.open(sample) == delivered)
        #expect(try h.store.eventCount() == before)
        #expect(throws: PhoneListError.listFile) { try SeattleCopyReader(data: one) }
        #expect(throws: PhoneListError.unlock) { try b.open(sample + " ") }
        #expect(throws: PhoneListError.match) { try ProtectedRoomList.prepare(list, sample, sample + " ") }
        #expect(throws: PhoneListError.password) { try ProtectedRoomList.prepare(list, "short", "short") }
        #expect(throws: PhoneListError.password) {
            try ProtectedRoomList.prepare(list, sample + "\n", sample + "\n")
        }
        var unchecked = list
        let skipped = try #require(unchecked.lines.first)
        unchecked.include(skipped.id, false)
        #expect(throws: PhoneListError.confirmation) { try ProtectedRoomList.prepare(unchecked, sample, sample) }
        // Optional synthetic Apple-to-browser handoff for the offline test
        // recipe. Never overwrite a previous file or inspect a user's move.
        if let folder = ProcessInfo.processInfo.environment["HOMER_TEST_LIST_DIRECTORY"], !folder.isEmpty {
            let output = URL(fileURLWithPath: folder, isDirectory: true)
            try one.write(to: output.appendingPathComponent("practice-apple.json"), options: .withoutOverwriting)
        }
    }

    @Test func invalidFilesAreRejectedBeforeAReaderCanAskForAPassword() throws {
        let inner = try Data(contentsOf: root.appendingPathComponent("vectors/phone-list.csv"))
        let foreign = try Data(contentsOf: root.appendingPathComponent("fixtures/SeattleProtectedCopy/known.json"))
        #expect(throws: PhoneListError.moveFile) { try ProtectedRoomList(foreign) }
        let good = try String(contentsOf: fixture, encoding: .utf8)
        for value in [
            inner, Data(), Data(count: PhoneListFile.wrappedLimit + 1),
            Data(good.replacingOccurrences(of: "{", with: "{\"s\\u0061lt\":\"xx\",").utf8),
            Data(good.replacingOccurrences(of: "}", with: ",\"name\":\"x\"}").utf8),
            Data(good.replacingOccurrences(of: "}", with: ",}").utf8),
        ] {
            #expect(throws: PhoneListError.format) { try ProtectedRoomList(value) }
        }
        let invalid = fixture.deletingLastPathComponent().appendingPathComponent("invalid")
        for url in try FileManager.default.contentsOfDirectory(at: invalid, includingPropertiesForKeys: nil)
        where url.pathExtension == "json" {
            #expect(throws: PhoneListError.self) { try ProtectedRoomList(Data(contentsOf: url)) }
        }
        var copy = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: fixture))
        copy["salt"] = "AAECAwQFBgcICQoLDA0ODx=="
        #expect(throws: PhoneListError.format) { try ProtectedRoomList(JSONEncoder().encode(copy)) }
    }
    @MainActor private func exporter(_ h: SeattleTestMove) throws -> PhoneListExport {
        let session = PhoneListExport(try inventory(h))
        session.names(rooms: true, items: true)
        session.selectVisible(true)
        session.preview()
        session.confirm()
        return session
    }

    @MainActor @Test func cancelRetryAndReadBackOnlyTheRightDownload() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let session = try exporter(h.household)
        #expect(session.step == .password && session.request(in: h.store, owner: h.owner) == nil)
        let initial = try #require(session.protect(sample, again: sample, in: h.store))
        #expect(session.protect(sample, again: sample, in: h.store) == nil)
        session.pause()
        await initial.value
        #expect(!session.busy && session.step == .password)
        await session.protect(sample, again: sample + "!", in: h.store)?.value
        #expect(session.step == .password && session.notice == .match)
        await session.protect(sample, again: sample, in: h.store)?.value
        #expect(session.step == .ready && session.notice == nil)
        let canceled = try #require(session.request(in: h.store, owner: h.owner))
        #expect(session.step == .saving && session.request(in: h.store, owner: h.owner) == nil)
        session.cancel(canceled.id, failed: true)
        #expect(session.step == .ready && session.notice == .save)
        let file = try #require(session.request(in: h.store, owner: h.owner))
        #expect(file.id != canceled.id && file.data == canceled.data)
        #expect(session.saved(canceled.id, at: fixture) == nil && session.step == .saving)
        let path = h.folder.appendingPathComponent("renamed.json")
        await session.saved(file.id, at: path)?.value
        #expect(session.step == .saved && session.notice == .unreadable)
        await session.check(fixture)?.value
        #expect(session.step == .saved && session.notice == .mismatch)
        try (file.data + Data(" ".utf8)).write(to: path)
        await session.check(path)?.value
        #expect(session.step == .saved && session.notice == .mismatch)
        try file.data.write(to: path)
        await session.check(path)?.value
        #expect(session.step == .verified && session.notice == nil)
        session.choose()
        #expect(session.step == .choose && session.review?.approved == false)
        #expect(session.request(in: h.store, owner: h.owner) == nil)
        session.selectVisible(false)
        session.preview()
        #expect(session.step == .choose && session.notice == .empty)
        session.close()
        #expect(session.review == nil)
    }

    @MainActor @Test func aSuccessfulSaveRequiresFreshProtectionForAnotherFile() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let session = try exporter(h.household)
        await session.protect(sample, again: sample, in: h.store)?.value
        let first = try #require(session.request(in: h.store, owner: h.owner))
        session.saved(first.id, at: nil)
        #expect(session.step == .saved && session.request(in: h.store, owner: h.owner) == nil)
        session.couldNotReadSelection()
        #expect(session.notice == .unreadable)
        let path = h.folder.appendingPathComponent("first.json")
        try first.data.write(to: path)
        await session.check(path)?.value
        #expect(session.step == .verified && session.request(in: h.store, owner: h.owner) == nil)
        session.couldNotReadSelection()
        #expect(session.notice == nil)
        session.choose()
        #expect(session.review?.approved == false)
        session.preview()
        session.confirm()
        await session.protect(sample, again: sample, in: h.store)?.value
        let second = try #require(session.request(in: h.store, owner: h.owner))
        let a = try PhoneListFile.inspect(first.data)
        let b = try PhoneListFile.inspect(second.data)
        #expect(a.salt != b.salt && a.nonce != b.nonce && a.sealed != b.sealed)
        #expect(try ProtectedRoomList(first.data).open(sample) == ProtectedRoomList(second.data).open(sample))
        await session.saved(second.id, at: path)?.value
        #expect(session.step == .saved && session.notice == .mismatch)
        session.close()
    }

    @MainActor @Test func protectIsNeverAnAuthorizationToSaveALaterInventory() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let session = try exporter(h.household)
        await session.protect(sample, again: sample, in: h.store)?.value
        #expect(session.step == .ready)
        try h.household.add("Ceiling light")
        #expect(session.request(in: h.store, owner: h.owner) == nil)
        #expect(session.notice == .changed && session.review == nil)
        let next = try PhoneListExport(PhoneList(h.household.board))
        next.preview()
        next.confirm()
        let preparing = try #require(next.protect(sample, again: sample, in: h.store))
        try h.store.append([Commands.eraseMove(h.household.board.move, context: h.household.command())])
        await preparing.value
        #expect(next.request(in: h.store, owner: h.owner) == nil && next.step == .changed)
    }

    @MainActor @Test func openingNeverCommitsAndCancellationsDropTheSelection() async throws {
        let h = try SeattleTestMove(HouseholdStore())
        let before = try h.store.eventCount()
        let opener = PhoneListImport()
        let board = try h.board
        #expect(opener.choose(on: board, owner: UUID()) == nil && opener.notice == .changed)
        let old = try #require(opener.choose(on: board, owner: h.householdID))
        let reading = try #require(opener.read(fixture, from: old, in: h.store))
        opener.close()
        let new = try #require(opener.choose(on: board, owner: h.householdID))
        await reading.value
        #expect(opener.selection == new && !opener.asking && !opener.busy)
        #expect(opener.read(fixture, from: old, in: h.store) == nil)
        await opener.read(fixture, from: new, in: h.store)?.value
        #expect(opener.asking && opener.review == nil)
        let late = try #require(opener.unlock(sample, from: new, in: h.store))
        opener.pause()
        await late.value
        #expect(!opener.busy && opener.asking && opener.review == nil)
        await opener.unlock(sample + " ", from: new, in: h.store)?.value
        #expect(opener.asking && opener.notice == .unlock)
        await opener.unlock(sample, from: new, in: h.store)?.value
        let received = try #require(opener.review)
        #expect(!opener.asking && !received.ready && received.summary.pieces == 7)
        #expect(try h.store.eventCount() == before)
        opener.changed(move: h.moveID, owner: nil)
        #expect(opener.review == nil && opener.notice == .changed && opener.selection == nil)
    }

    @MainActor @Test func originalMoveIsUnavailableAfterAHouseholdWipe() async throws {
        let local = try OfflineHouse()
        defer { local.close() }
        let session = try exporter(local.household)
        await session.protect(sample, again: sample, in: local.store)?.value
        let opener = PhoneListImport()
        let board = try local.household.board
        let ticket = try #require(opener.choose(on: board, owner: local.owner))
        await opener.read(fixture, from: ticket, in: local.store)?.value
        try local.store.wipeLocalHouseholdCompletely(
            householdId: local.owner, captureBlobStore: local.files.captures,
            documentBlobStore: local.files.documents, keyStore: local.keys)
        await opener.unlock(sample, from: ticket, in: local.store)?.value
        #expect(opener.review == nil && opener.notice == .changed)
        #expect(session.request(in: local.store, owner: local.owner) == nil && session.notice == .changed)
        #expect(try local.store.eventCount() == 0)
    }

    @Test func roundTripFromTheShippedGuideKeepsCountsAndFindsTheExistingLines() throws {
        let path = ProcessInfo.processInfo.environment["HOMER_TEST_LIST_RETURN"]
        let live = path.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        let url = live ?? root.appendingPathComponent("vectors/phone-list-book.json")
        let source =
            live?.deletingLastPathComponent().appendingPathComponent("practice-apple.json")
            ?? root.appendingPathComponent("vectors/phone-list-apple.json")
        let reader = try SeattleCopyReader(url)
        let returned = try reader.unlock("Practice only 🌲 · Mudanza del café")
        #expect(returned.book.items.map(\.label) == ["Bookcase", "Chair", "Table, \"Maple\"", "Phone carton 1 · Café"])
        #expect(returned.book.items.map { returned.quantity($0.id) } == [2, 6, 1, 1])
        #expect(returned.destination.city == "Tacoma")
        let h = try SeattleTestMove(HouseholdStore())
        let newMove = try returned.prepare(in: h.householdID, context: h.command())
        try h.store.saveSeattleImport(newMove)
        let b = try #require(try h.store.moveBoard(id: newMove.moveID))
        let originalMove = try h.board
        #expect(originalMove.items.isEmpty && originalMove.boxes.isEmpty)
        let box = try #require(b.boxes.first)
        #expect(box.number == 4 && box.contentsSummary == "Phone carton 1 · Café" && box.fragile)
        #expect(box.itemIds.isEmpty && box.custodyByPoint.isEmpty)
        #expect(b.items.count == 3 && b.items.contains { $0.quantity == 2 && $0.disposition == .donate })
        #expect(b.moving.count == 2 && b.moving.map(\.quantity).sorted() == [1, 6])
        #expect(b.observations.isEmpty && b.charges.isEmpty && b.captures.isEmpty)
        #expect(Reconciliation(b).loaded == 0)
        let original = try ProtectedRoomList(Data(contentsOf: source))
        let again = try RoomListReview(original.open(sample), on: b)
        #expect(again.summary.alreadyListed == [2, 3, 4, 5] && !again.ready)
        var report = PhoneList(b)
        report.names(rooms: true, items: true)
        report.selectVisible(true)
        report.confirm(true)
        let rows = try PhoneListFile.read(report.approvedData())
        #expect(rows.map(\.quantity) == [2, 6, 1, 1])
        #expect(rows[3].label == "Phone carton 4 · Café")
        let first = try SeattleTestMove(HouseholdStore())
        _ = try inventory(first)
        let repeats = try RoomListReview(rows, on: first.board)
        #expect(repeats.summary.alreadyListed == [2, 3, 4, 5] && !repeats.ready)
        try SeattleTestMove.acknowledgeExample("guide", at: url)
    }

    @MainActor @Test func B3101OnlyAValidChooserCanOpenTheHouseholdReview() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("6 x Chair\nLamp")
        let waiting = try h.board
        let start = PhoneList(waiting)
        let id = try #require(waiting.items.first?.id)
        try h.store.append([ItemCommands.setDisposition(
            householdId: h.householdID, itemId: id, disposition: .move, context: h.command())])
        let mixed = try h.board
        let stale = PhoneListExport(start)
        #expect(stale.leaveForMovingReview(on: mixed, owner: h.householdID) == nil)
        #expect(stale.review == nil && stale.step == .changed)
        let session = PhoneListExport(PhoneList(mixed))
        session.preview()
        #expect(session.step == .review)
        #expect(session.leaveForMovingReview(on: mixed, owner: h.householdID) == nil)
        session.confirm()
        #expect(session.step == .password)
        #expect(session.leaveForMovingReview(on: mixed, owner: h.householdID) == nil)
        let approved = try #require(session.review)
        session.selectMoving()
        #expect(session.review?.approved == true && approved.approved)
        session.choose()
        #expect(session.leaveForMovingReview(on: mixed, owner: UUID()) == nil)
        #expect(session.review == nil && session.step == .changed)
        var decision = MovingListReview(mixed)
        decision.includeAll(true)
        _ = try h.store.confirmMovingList(decision, context: h.command())
        let all = try h.board
        let complete = PhoneListExport(PhoneList(all))
        #expect(complete.leaveForMovingReview(on: all, owner: h.householdID) == nil)
        #expect(complete.step == .choose && complete.review?.summary.loose == 7)
    }

    @MainActor @Test func B3102ReturnClearsNamesScopeAndEveryPriorSelection() throws {
        let h = try SeattleTestMove(HouseholdStore())
        _ = try inventory(h)
        try h.add("Sofa")
        let atStart = try h.board
        let list = PhoneList(atStart)
        let session = PhoneListExport(list)
        session.names(rooms: true, items: true)
        session.selectVisible(true)
        session.chooseRoom(try #require(list.rooms.last?.id))
        let target = try #require(session.leaveForMovingReview(on: atStart, owner: h.householdID))
        #expect(session.step == .changed && session.review == nil)
        #expect(session.leaveForMovingReview(on: atStart, owner: h.householdID) == nil)
        let stop = try #require(target.restart(list, on: atStart, owner: h.householdID))
        #expect(stop.selected.isEmpty && !stop.useLabels && !stop.useRoomNames)
        var choices = MovingListReview(atStart)
        choices.includeAll(true)
        let receipt = try h.store.confirmMovingList(choices, context: h.command())
        let board = try h.board
        #expect(target.restart(list, on: board, owner: h.householdID) == nil)
        var after = PhoneList(board)
        after.selectVisible(true)
        after.names(rooms: true, items: true)
        after.chooseRoom(try #require(after.rooms.first?.id))
        after.confirm(true)
        #expect(after.approved && after.roomID != nil)
        let clean = try #require(target.restart(after, on: board, owner: h.householdID))
        #expect(clean.selected.isEmpty && clean.roomID == nil && !clean.approved)
        #expect(!clean.useRoomNames && !clean.useLabels && clean.summary.problem == .empty)
        #expect(!clean.canReviewMovingItems && clean.lines.count == 5)
        let again = PhoneListExport(clean)
        again.preview()
        #expect(again.notice == .empty && again.step == .choose)
        again.selectMoving()
        let included = try #require(again.review?.summary)
        #expect(again.notice == nil && included.loose == 8 && included.aside == 0 && included.cartons == 1)
        again.preview()
        #expect(again.step == .review && again.review?.approved == false)
        again.confirm()
        #expect(again.step == .password && again.review?.approved == true)
        try h.store.undoMovingList(receipt, context: h.command())
        let restored = try h.board
        again.observe(restored, owner: h.householdID)
        #expect(again.step == .changed && again.review == nil)
        #expect(target.restart(PhoneList(restored), on: restored, owner: h.householdID)?.selected.isEmpty == true)
    }

    @MainActor @Test func B3103DoNotReturnToADifferentOrClosedMove() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Chair")
        let start = try h.board
        let file = PhoneList(start)
        let session = PhoneListExport(file)
        let target = try #require(session.leaveForMovingReview(on: start, owner: h.householdID))
        #expect(!target.allows(start, owner: nil) && !target.allows(start, owner: UUID()))
        let other = try SeattleTestMove(HouseholdStore()).board
        #expect(!target.allows(other, owner: h.householdID))
        #expect(!target.allows(other, owner: other.move.householdId))
        #expect(target.restart(PhoneList(other), on: start, owner: h.householdID) == nil)
        _ = try h.act(.stage(.closed))
        let closed = try h.board
        #expect(!target.allows(closed, owner: h.householdID))
        #expect(!PhoneList(closed).canReviewMovingItems)
        #expect(target.restart(PhoneList(closed), on: closed, owner: h.householdID) == nil)
    }

    @Test func fixedHouseholdIDCannotAuthorizeAnAmbiguousOrRetiringStore() throws {
        let local = try OfflineHouse()
        defer { local.close() }
        let db = try DatabaseQueue(path: local.folder.appendingPathComponent("HouseholdDatabase/household.sqlite").path)
        let rows = try RoomList.parse("Pantry:\nBowl")
        var review = try RoomListReview(rows, on: local.household.board)
        review.confirmCounts(true)
        let other = UUID().uuidString
        let before = try local.store.eventCount()
        func blocked() throws {
            #expect(try local.store.helperBoard(id: local.move, household: local.owner) == nil)
            #expect(throws: (any Error).self) {
                try local.store.saveRoomList(review, context: local.household.command())
            }
            #expect(try local.store.eventCount() == before)
        }
        try db.write { try $0.execute(sql: "INSERT INTO households (id, name) VALUES (?, NULL)", arguments: [other]) }
        try blocked()
        try db.write { db in
            try db.execute(sql: "DELETE FROM households WHERE id = ?", arguments: [other])
            try db.execute(
                sql: "INSERT INTO switchCleanup (singleton, oldHouseholdId) VALUES (1, ?)", arguments: [other])
        }
        try blocked()
        try db.write { db in
            try db.execute(sql: "DELETE FROM switchCleanup")
            try WipedHouseholdRow(householdId: local.owner.uuidString).insert(db)
        }
        try blocked()
    }
}
