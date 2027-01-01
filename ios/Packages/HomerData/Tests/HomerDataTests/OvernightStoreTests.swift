import Foundation
import GRDB
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct OvernightStoreTests {
    private let today = CalendarDate(year: 2027, month: 4, day: 24)

    private func reviewed(_ b: MoveBoard) throws -> OvernightSave {
        var review = OvernightReview(in: b, step: .bag)
        for word in OvernightWords.bag { review.set(.question(word), checked: true) }
        review.spanish = true
        return try review.request()
    }

    @discardableResult private func save(
        _ h: SeattleTestMove, _ action: MoveAction, family: UUID? = nil, context: CommandContext? = nil
    ) throws -> UUID {
        try h.store.saveMoveAction(
            action, moveID: h.moveID, householdID: family ?? h.householdID,
            context: context ?? h.command(), custody: h.command())
    }

    @Test func practiceMoveChecksOnlyTheReminderAndCanUndoIt() throws {
        let store = try HouseholdStore()
        let clock = HLCGenerator()
        let device = UUID()
        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        let initial = try Commands.createHousehold(context: context())
        try store.append(initial)
        let owner = initial[0].streamId
        let id = try SeattleDemo.seed(.fourDays, store: store, today: today, context: context)
        func board() throws -> MoveBoard { try #require(try store.moveBoard(id: id)) }
        let first = try board()
        let report = OvernightReview(in: first)
        #expect(report.step == .bag && report.method == .rental && report.gap.nights == 0)
        let old = OvernightReminder(first)
        let count = try store.eventCount()
        let action = MoveAction.bagReady(try reviewed(first))
        let context1 = context()
        func save(_ change: MoveAction, _ command: CommandContext) throws {
            _ = try store.saveMoveAction(change, moveID: id, householdID: owner, context: command, custody: context())
        }
        try save(action, context1)
        let next = try board()
        #expect(try store.eventCount() == count + 1)
        #expect(OvernightReminder(next).done)
        #expect(next.observations == first.observations && next.charges == first.charges)
        #expect(next.items == first.items && next.boxes == first.boxes && next.stage == first.stage)
        #expect(next.entries.last?.custodyLink == nil)
        #expect(throws: OvernightError.stale) { try save(action, context1) }
        #expect(throws: OvernightError.stale) { try save(action, context()) }
        try save(.task(old.completion, done: false), context())
        #expect(try !OvernightReminder(board()).done)
        #expect(throws: OvernightError.stale) { try save(action, context()) }
        try save(.task(old.completion, done: true), context())
        #expect(try OvernightReminder(board()).done)
        #expect(try store.eventCount() == count + 3)
    }

    @Test func interruptedWritesRollBackAndOnlyTheNewJourneyCanBeCheckedAfterARestart() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("catalog.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Camera\nChair")
        let start = try h.board
        let key = OvernightReminder(start).completion
        let action = MoveAction.bagReady(try reviewed(start))
        let count = try h.store.eventCount()
        let db = try DatabaseQueue(path: path)
        try db.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER omitReminder BEFORE INSERT ON events
                    WHEN NEW.type='move.task_changed'
                    BEGIN SELECT RAISE(IGNORE); END
                    """)
        }
        #expect(throws: OvernightError.stale) { try save(h, action) }
        #expect(throws: OvernightError.stale) { try save(h, .task(key, done: true)) }
        #expect(try h.store.eventCount() == count)
        #expect(try !OvernightReminder(h.board).done)
        try db.write { try $0.execute(sql: "DROP TRIGGER omitReminder") }
        try save(h, action)
        let copy = try HouseholdStore(path: path)
        let local = try #require(try copy.moveBoard(id: h.moveID))
        #expect(OvernightReminder(local).done && !OvernightReview(in: local).canSave)
        let peer = try HouseholdStore()
        let entries = try h.store.pendingEnvelopes()
        try peer.append(Array(entries.reversed()))
        try peer.append(entries)
        let replayed = try #require(try peer.moveBoard(id: h.moveID))
        #expect(OvernightReminder(replayed) == OvernightReminder(local))
        let change = try save(h, .book(.pickup, "Change pickup", today.shifted(15), today.shifted(15)))
        #expect(try !OvernightReminder(h.board).done)
        #expect(throws: OvernightError.stale) { try save(h, .task(key, done: false)) }
        try save(h, .delete(change))
        let after = try h.board
        #expect(!OvernightReminder(after).done)
        #expect(OvernightReminder(after).completion != key)
        #expect(after.pickup == start.pickup)
        #expect(throws: OvernightError.stale) { try save(h, action) }
    }

    @Test func currentRoomActiveAccountAndOriginalMoveAreRequired() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let action = MoveAction.bagReady(try reviewed(h.board))
        #expect(throws: OvernightError.stale) { try save(h, action, family: UUID()) }
        let room = try Commands.addRoom(
            householdId: h.householdID, homeId: h.board.move.originHomeId,
            name: "Store room", kind: .other, context: h.command())
        try h.store.append(room)
        #expect(throws: OvernightError.stale) { try save(h, action) }
        let again = MoveAction.bagReady(try reviewed(h.board))
        let move = try h.store.reviewMoveRemoval(h.moveID, in: h.householdID)
        try h.store.removeMove(move, context: h.command())
        #expect(throws: OvernightError.stale) { try save(h, again) }
        #expect(try h.store.moveBoard(id: h.moveID) == nil)
    }

    @Test func earlierGuideCheckBindsIndependentlyOnEachImport() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        for file in [
            "fixtures/SeattleGuide/example", "fixtures/SeattleServiceFile/seattle", "vectors/seattle-off-load",
        ] {
            let bytes = try Data(contentsOf: root.appendingPathComponent("schemas/\(file).json"))
            var envelope = try #require(try JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            var book = try #require(envelope["move"] as? [String: Any])
            var done = try #require(book["done"] as? [String])
            if !done.contains("essentials") { done.append("essentials") }
            book["done"] = done
            envelope["move"] = book
            let source = try SeattleFile(data: JSONSerialization.data(withJSONObject: envelope))
            let h = try SeattleTestMove(HouseholdStore())
            var seen = Set<String>()
            for _ in 0..<2 {
                let batch = try source.prepare(in: h.householdID, context: h.command())
                try h.store.saveSeattleImport(batch)
                let board = try #require(try h.store.moveBoard(id: batch.moveID))
                let mark = OvernightReminder(board)
                #expect(mark.done)
                #expect(board.done.contains(mark.completion))
                #expect(!board.done.contains("essentials"))
                seen.insert(mark.completion)
            }
            #expect(seen.count == 2)
        }
    }

    @Test func staticPrintSheetsPreserveEveryPromptAndGenerousMargins() async throws {
        for spanish in [false, true] {
            let bytes = try await OvernightPDF.prepare(spanish: spanish)
            if let folder = ProcessInfo.processInfo.environment["HOMER_TEST_OVERNIGHT"] {
                let name = spanish ? "es.pdf" : "en.pdf"
                try bytes.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
            }
            let file = try #require(PDFDocument(data: bytes))
            #expect(file.pageCount == 2)
            let words = OvernightWords(spanish: spanish)
            let page1 = OvernightWords.bag + OvernightWords.night + [.paperBackup]
            let page2 =
                OvernightWords.professional + OvernightWords.selfMove + OvernightWords.rental + OvernightWords.container
                + OvernightWords.leave + [.paperLast, .paperRooms]
            for i in 0..<2 {
                let page = try #require(file.page(at: i))
                let bounds = page.bounds(for: .mediaBox)
                #expect(page.annotations.isEmpty && bounds.size == CGSize(width: 612, height: 792))
                let text = try #require(page.string)
                let plain = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                for key in (i == 0 ? page1 : page2) {
                    #expect(plain.contains(words(key)))
                }
                #expect(!plain.contains("2027") && !plain.contains("Camera") && !plain.contains("Seattle"))
                let lines = try #require(page.selection(for: bounds)?.selectionsByLine())
                #expect(lines.count > 15)
                for line in lines {
                    let r = line.bounds(for: page)
                    #expect(r.minX > 35 && r.maxX < 577 && r.minY > 31 && r.maxY < 761)
                }
            }
        }
    }
}
