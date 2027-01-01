import Foundation
import GRDB
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct MailStoreTests {
    let day = CalendarDate(year: 2027, month: 4, day: 24)
    private func bytes(_ file: String) throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("schemas/\(file).json"))
    }

    private func progress(_ b: MoveBoard, _ parts: [MailSection]) throws -> MoveAction {
        var sheet = MailReview(b)
        sheet.visit(.post)
        sheet.answer(.household, .stay)
        sheet.answer(.duration, .temporary)
        sheet.visit(.senders)
        sheet.tick(.coverage, true)
        sheet.tick(.publicMail, true)
        sheet.visit(.records)
        sheet.answer(.licensing, .arriving)
        sheet.showHelp(.safety)
        sheet.spanish = true
        sheet.showHelp(nil)
        for part in MailSection.allCases {
            sheet.visit(part)
            sheet.mark(part, parts.contains(part))
        }
        return .mailReview(try sheet.request())
    }

    @discardableResult
    private func save(_ h: SeattleTestMove, _ action: MoveAction, owner: UUID? = nil, context: CommandContext? = nil)
        throws -> UUID
    {
        try h.store.saveMoveAction(
            action, moveID: h.moveID, householdID: owner ?? h.householdID, context: context ?? h.command(),
            custody: h.command())
    }

    private func localFolder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    @Test func onlyTheReviewedStepsSurviveAColdStartAndAReplay() throws {
        let root = try localFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("review.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        try h.add("Camera\nLamp")
        let original = try h.board
        let action = try progress(original, [.post, .records])
        let c = h.command()
        let before = try h.store.eventCount()
        let db = try DatabaseQueue(path: path)
        try db.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER omitSteps BEFORE INSERT ON events
                    WHEN NEW.type='move.mail_reviewed'
                    BEGIN SELECT RAISE(IGNORE); END
                    """)
        }
        #expect(throws: MailError.stale) { try save(h, action) }
        #expect(throws: MailError.stale) { try save(h, .task(MailReminder(original).completion, done: true)) }
        #expect(try h.store.eventCount() == before)
        try db.write { try $0.execute(sql: "DROP TRIGGER omitSteps") }
        let id = try save(h, action, context: c)
        #expect(try h.store.eventCount() == before + 1)
        #expect(throws: MailError.stale) { try save(h, action, context: c) }
        #expect(throws: MailError.stale) { try save(h, action) }
        let fresh = try HouseholdStore(path: path)
        let local = try #require(try fresh.moveBoard(id: h.moveID))
        let review = MailReview(local)
        #expect(review.marked == [.post, .records])
        #expect(review.section == .senders && !review.spanish)
        #expect(review.checked.isEmpty && review.answers.isEmpty && review.help == nil)
        #expect(
            local.items == original.items && local.boxes == original.boxes
                && local.observations == original.observations)
        #expect(local.charges == original.charges && local.stage == original.stage)
        let event = try #require(local.entries.first { $0.streamId == id })
        #expect(event.custodyLink == nil && !event.provenance.isEmpty)
        let raw = String(decoding: try HomerJSON.encoder.encode(event.event), as: UTF8.self)
        for s in [
            "coverage", "publicMail", "stay", "temporary", "arriving", "safety", "Seattle", "Bellevue", "Lamp", "2027-",
        ] {
            #expect(!raw.contains(s))
        }
        let pending = try h.store.pendingEnvelopes()
        let peer = try HouseholdStore()
        try peer.append(Array(pending.reversed()))
        try peer.append(pending)
        let remote = try #require(try peer.moveBoard(id: h.moveID))
        #expect(MailReminder(remote) == MailReminder(local))
        let finish = try progress(local, MailSection.allCases)
        #expect(throws: MailError.stale) { try save(h, finish, owner: UUID()) }
        try save(h, finish)
        #expect(try MailReminder(h.board).done)
        let reopen = try progress(h.board, [.post])
        #expect(throws: MailError.stale) { try save(h, reopen, context: c) }
        try save(h, reopen)
        #expect(try MailReminder(h.board).steps == [.post])
        let removal = try h.store.reviewMoveRemoval(h.moveID, in: h.householdID)
        try h.store.removeMove(removal, context: h.command())
        #expect(throws: MailError.stale) { try save(h, finish) }
        #expect(try h.store.moveBoard(id: h.moveID) == nil)
        #expect(
            try h.store.pendingEnvelopes().allSatisfy { entry in
                if case .moveMailReviewed = entry.event { return false }
                return true
            })
    }

    @Test func dateRemovalCannotCommitWithAnIgnoredReminderReset() throws {
        let root = try localFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("remove.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let base = try h.board
        try save(h, .task(MailReminder(base).completion, done: true))
        try save(h, .task(OvernightReminder(base).completion, done: true))
        let later = day.shifted(12)
        let change = try save(h, .book(.pickup, "New pickup", later, later))
        let updated = try h.board
        #expect(!MailReminder(updated).done && !OvernightReminder(updated).done)
        let count = try h.store.eventCount()
        let db = try DatabaseQueue(path: path)
        try db.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER omitReset BEFORE INSERT ON events
                    WHEN NEW.type='move.task_changed'
                    BEGIN SELECT RAISE(IGNORE); END
                    """)
        }
        #expect(throws: (any Error).self) { try save(h, .delete(change)) }
        #expect(try h.store.eventCount() == count)
        #expect(try h.board.pickup?.earliestOn == later)
        #expect(try h.board.entries.contains { $0.streamId == change })
        try db.write { try $0.execute(sql: "DROP TRIGGER omitReset") }
        try save(h, .delete(change))
        let current = try h.board
        #expect(current.pickup == base.pickup)
        #expect(!MailReminder(current).done && !OvernightReminder(current).done)
        #expect(MailReminder(current).completion != MailReminder(base).completion)
        #expect(throws: MailError.stale) { try save(h, .task(MailReminder(base).completion, done: true)) }
    }

    @Test func separateDatabasesCanResolveOfflineReviewsAndRejectAStaleChoice() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let other = try HouseholdStore()
        try other.append(h.store.pendingEnvelopes())
        let action = try progress(h.board, [.post])
        try save(h, action)
        let device = UUID()
        let clock = HLCGenerator()
        func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        func remote() throws -> MoveBoard { try #require(try other.moveBoard(id: h.moveID)) }
        func contribute(_ steps: [MailSection]) throws {
            _ = try other.saveMoveAction(
                progress(remote(), steps), moveID: h.moveID, householdID: h.householdID, context: command(),
                custody: command())
        }
        try contribute([.senders, .records])
        let stale = try progress(h.board, MailSection.allCases)
        let first = try h.store.pendingEnvelopes()
        let second = try other.pendingEnvelopes()
        try h.store.append(Array(second.reversed()))
        try other.append(first)
        let contested = try MailReminder(h.board)
        #expect(try MailReminder(remote()) == contested)
        #expect(contested.competing && contested.versions.count == 2 && !contested.done && contested.steps.isEmpty)
        #expect(throws: MailError.stale) { try save(h, stale) }
        #expect(throws: MailError.competing) { try save(h, .task(contested.completion, done: true)) }
        let decision = try progress(h.board, [.records])
        try save(h, decision)
        let append = try h.store.pendingEnvelopes()
        try other.append(Array(append.reversed()))
        let final = try MailReminder(remote())
        #expect(try final == MailReminder(h.board))
        #expect(final.issue == nil && !final.done && final.steps == [.records])
        try contribute(MailSection.allCases)
        try h.store.append(other.pendingEnvelopes())
        #expect(try MailReminder(h.board).done)
        #expect(throws: MailError.stale) { try save(h, decision) }
    }

    @Test func ordinaryAndProtectedGuidesRebindMailToOnlyTheirOwnMove() throws {
        let plain = try #require(try SeattleCopyReader(data: bytes("vectors/seattle-mail")).plain)
        let sealed = try SeattleCopyReader(data: bytes("vectors/seattle-mail-locked"))
        #expect(sealed.plain == nil)
        let privateCopy = try sealed.unlock("Test only - mail and arrival")
        #expect(privateCopy.mail == plain.mail && privateCopy.mail == [.post, .records])
        #expect(privateCopy.separate == plain.separate && plain.separate.count == 6)
        #expect(privateCopy.book == plain.book && privateCopy.version == "10")
        let h = try SeattleTestMove(HouseholdStore())
        var identities = Set<String>()
        var copies = [MoveBoard]()
        for f in [plain, privateCopy] {
            let batch = try f.prepare(in: h.householdID, context: h.command())
            try h.store.saveSeattleImport(batch)
            let board = try #require(try h.store.moveBoard(id: batch.moveID))
            let reminder = MailReminder(board)
            #expect(reminder.steps == plain.mail && !reminder.done && reminder.issue == nil)
            #expect(reminder.versions.count == 1 && !reminder.manual)
            #expect(
                board.entries.filter {
                    if case .moveSeparateRecorded = $0.event { return true }
                    return false
                }.count == 6)
            #expect(
                board.entries.contains { record in
                    if case .moveMailReviewed = record.event {
                        return record.custodyLink == nil
                            && record.provenance.contains { $0.extractor.task == "seattle_import" }
                    }
                    return false
                })
            identities.insert(reminder.completion)
            copies.append(board)
        }
        #expect(identities.count == 2)
        #expect(try MailReminder(h.board).steps.isEmpty)
        let complete = try progress(copies[0], MailSection.allCases)
        func apply(_ index: Int) throws {
            _ = try h.store.saveMoveAction(
                complete, moveID: copies[index].move.id, householdID: h.householdID, context: h.command(),
                custody: h.command())
        }
        #expect(throws: MailError.stale) { try apply(1) }
        try apply(0)
        let original = try #require(try h.store.moveBoard(id: copies[0].move.id))
        let other = try #require(try h.store.moveBoard(id: copies[1].move.id))
        #expect(MailReminder(original).done && !MailReminder(other).done)
        #expect(original.observations == copies[0].observations && original.boxes == copies[0].boxes)
        for name in ["example", "complete", "closed"] {
            let file = try SeattleFile(data: bytes("fixtures/SeattleMailFile/" + name))
            let batch = try file.prepare(in: h.householdID, context: h.command())
            try h.store.saveSeattleImport(batch)
            let board = try #require(try h.store.moveBoard(id: batch.moveID))
            #expect(MailReminder(board).steps == file.mail)
            #expect(MailReminder(board).done == (file.mail.count == 3))
            if name == "closed" { #expect(!MailReview(board).editable) }
        }
    }

    @Test func theBlankMailListUsesTwoPagesWithoutActivityOrAStoredChoice() async throws {
        for spanish in [false, true] {
            let bytes = try await MailPDF.prepare(spanish: spanish)
            if let folder = ProcessInfo.processInfo.environment["HOMER_TEST_MAIL"] {
                let name = spanish ? "es.pdf" : "en.pdf"
                try bytes.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
            }
            let pdf = try #require(PDFDocument(data: bytes))
            #expect(pdf.pageCount == 2)
            let w = MailWords(spanish: spanish)
            let first = MailWords.paperMail + MailWords.paperRecords + [.paperHelp, .paperIntro, .paperNotes]
            let next = MailWords.senders + [.paperNotes, .script, .paperSenderIntro]
            for index in 0..<2 {
                let page = try #require(pdf.page(at: index))
                let bounds = page.bounds(for: .mediaBox)
                #expect(page.annotations.isEmpty && bounds.size == CGSize(width: 612, height: 792))
                let plain = try #require(page.string).split(whereSeparator: \.isWhitespace).joined(separator: " ")
                for prompt in (index == 0 ? first : next) {
                    #expect(plain.contains(w(prompt)))
                }
                for unwanted in [
                    "Mail reminder was checked", "Seattle", "Bellevue", "PMB", "ACP", "2027", "safety", "Camera",
                ] {
                    #expect(!plain.contains(unwanted))
                }
                let lines = try #require(page.selection(for: bounds)?.selectionsByLine())
                #expect(lines.count > 14)
                for line in lines {
                    let r = line.bounds(for: page)
                    #expect(r.minX > 35 && r.maxX < 577 && r.minY > 31 && r.maxY < 761)
                }
            }
        }
    }
}
