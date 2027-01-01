import Foundation
import GRDB
import HomerContracts
import HomerDomain
import PDFKit
import Testing

@testable import HomerData

@Suite struct ReleaseStorageTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
    private func bytes(_ path: String = "fixtures/SeattleReleaseFile/seattle") throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("schemas/\(path).json"))
    }

    private func save(_ action: MoveAction, on b: MoveBoard, in db: HouseholdStore) throws {
        try db.saveMoveAction(
            action, moveID: b.move.id, householdID: b.move.householdId,
            context: context(), custody: context())
    }

    @Test func reviewIncludesTheRecordBeforeAnyImport() throws {
        let file = try SeattleFile(data: bytes())
        #expect(file.version == "5" && file.worksheets == nil && file.planning == nil && file.choices == nil)
        let preview = SeattlePreview(file)
        let report = try #require(preview.records.first { $0.title == "Delivery report 1" })
        let details = report.lines.map(\.detail).joined(separator: "\n")
        for text in [
            "Sample broker", "Example Transit", "written reason", "supervisor promised", "confirm delivery", "5,335",
            "7,250", "200.00",
        ] {
            #expect(details.contains(text), "\(text)")
        }
        let source = String(decoding: try bytes(), as: UTF8.self)
        let reportID = "a1400000-5254-427a-8230-000000000001"
        let child = "a1400000-5254-427a-8230-000000000002"
        let offer = "a0300000-5254-427a-8230-000000000002"
        for (old, new) in [
            ("homer.seattle/5", "homer.seattle/6"), ("both_refused", "stolen"), ("due_now", "due"),
            ("725000", "-100"), ("725000", "1000000000"), ("533500", "0.01"),
            (#""currency": "USD""#, #""currency": "EUR""#),
            (#""note": "Asked"#, #""note": "Door code 74569. Asked"#), ("Example Transit", "a@sample.org"),
            (child, reportID), ("\"reportId\": \"\(reportID)\"", "\"reportId\": \"\(offer)\""),
            ("\"entryId\": \"\(reportID)\"", "\"entryId\": \"\(child)\""),
            (#""worksheets": null,"#, ""), (#""contacts": ["#, #""contacts": [],"contacts": ["#),
            (#""contact": {"#, #""contact": {"other": null,"#),
            ("2027-01-09T14:10:02.004Z", "2027-02-30T14:10:02.004Z"),
            ("A supervisor promised to check.", String(repeating: "x", count: 501)),
            ("A supervisor promised to check.", "Gate code 123456"),
        ] {
            #expect(source.contains(old), "\(old)")
            let edited = source.replacingOccurrences(of: old, with: new)
            #expect(throws: SeattleFileError.self, "\(old)") { try SeattleFile(data: Data(edited.utf8)) }
        }
    }

    @Test func fileRetriesHaveSeparateRecordsAndNoPhantomPayment() throws {
        let file = try SeattleFile(data: bytes())
        let db = try HouseholdStore()
        let creation = try Commands.createHousehold(context: context())
        let household = creation[0].streamId
        let source = try #require(file.deliveryReports)
        var ids = Set(source.reports.map(\.id) + source.contacts.map(\.id) + source.outcomes.map(\.id))
        try db.append(creation)
        for _ in 0..<2 {
            let batch = try file.prepare(in: household, context: context())
            try db.saveSeattleImport(batch)
            let board = try #require(try db.moveBoard(id: batch.moveID))
            let row = try #require(board.pendingRelease)
            let contact = try #require(board.followups(for: row.id).first)
            let status = try #require(board.issues[row.id])
            for id in [row.id, contact.id, status.id] {
                #expect(!ids.contains(id))
                ids.insert(id)
            }
            #expect(row.value.report == source.reports[0].report)
            #expect(status.value.state == .open && status.value.remedy == "Please confirm delivery.")
            #expect(contact.value.contact == source.contacts[0].contact)
            #expect(row.value.offerId == board.selected?.id && board.selected != nil)
            #expect(board.route == .interstate && board.charges.count == 2)
            let balance = MoveBalance(board)
            #expect(balance.linkedPaidCents == 30000 && balance.requestedCents == 240000)
            let review = try ClaimReview(board: board, incidentID: row.id)
            var selection = ClaimSelection()
            let first = try review.selected(selection)
            for selected in [false, true] {
                selection.includeReleaseAmounts = selected
                if selected { selection.records = [contact.id] }
                let copy = try review.selected(selection)
                let data = try ClaimPacket.render(copy, photo: { _ in nil }, document: { _ in nil })
                let text = try #require(PDFDocument(data: data)?.string)
                for s in ["Example Transit", "Sample carrier", "Sample broker", "7,250.00"] {
                    #expect(text.contains(s), "\(s)")
                }
                for s in ["5,335.00", "200.00", "supervisor promised"] { #expect(text.contains(s) == selected, "\(s)") }
                for s in ["300.00", "2,400.00", "written reason"] { #expect(!text.contains(s), "\(s)") }
            }
            let snapshot = ReleaseRevision(row, in: board)
            var edit = IssueRevision(.release(row), in: board)
            edit.state = .resolved
            let command = MoveAction.releaseContact(snapshot, .init(kind: .partial, detail: "Three boxes arrived"))
            try save(command, on: board, in: db)
            let count = try db.eventCount()
            #expect(throws: ReleaseProblem.stale) { try save(command, on: board, in: db) }
            #expect(throws: IssueEditError.stale) { try db.saveIssue(edit, context: context()) }
            #expect(try db.eventCount() == count)
            let current = try #require(try db.moveBoard(id: batch.moveID))
            #expect(try ClaimReview(board: current, incidentID: row.id).selected(ClaimSelection()) != first)
            #expect(current.issues[row.id]?.value.state == .open)
            #expect(current.observations.map(\.id) == board.observations.map(\.id))
            #expect(MoveBalance(current) == balance)
            var close = IssueRevision(.release(row), in: current)
            close.state = .resolved
            try db.saveIssue(close, context: context())
            let closed = try #require(try db.moveBoard(id: batch.moveID))
            #expect(closed.pendingRelease == nil && closed.releases.count == 1)
            var reopen = IssueRevision(.release(row), in: closed)
            reopen.state = .submitted
            try db.saveIssue(reopen, context: context())
            #expect(try db.moveBoard(id: batch.moveID)?.pendingRelease?.id == row.id)
        }
        #expect(try db.moves().count == 2)
    }

    @Test func guideWithAllPreviousOptionalSectionsAndDatedUpdates() throws {
        let file = try SeattleFile(data: bytes("vectors/seattle-release"))
        #expect(file.version == "5" && file.worksheets != nil && file.planning != nil && file.choices != nil)
        let initEvents = try Commands.createHousehold(context: context())
        let household = initEvents[0].streamId
        let db = try HouseholdStore()
        try db.append(initEvents)
        let batch = try file.prepare(in: household, context: context())
        try db.saveSeattleImport(batch)
        let b = try #require(try db.moveBoard(id: batch.moveID))
        let r = try #require(b.pendingRelease)
        let review = ReleaseReview(r, in: b)
        #expect(review.releaseReported && !review.hasCorrection)
        #expect(review.offer?.id == b.selected?.id && b.selected != nil)
        #expect(review.contacts.map(\.value.contact.kind) == [.office, .partial])
        #expect(review.contacts.first?.value.contact.detail == "El supervisor llamó.")
        #expect(r.value.report.demanded?.amountCents == 725001 && r.value.report.paid?.amountCents == 20003)
        #expect(r.value.report.offered?.amountCents == 533502)
        #expect(b.issues[r.id]?.value.state == .submitted && b.issues[r.id]?.value.amount?.amountCents == 0)
        #expect(b.methodAnswers.budgetText == "2796.49")
        #expect(b.costReviews(now: Date()).count == 2)
        let tally = Reconciliation(b).itemCount
        #expect(tally.damaged == 1 && tally.missing == 2 && tally.unchecked == 1)
        #expect(b.route == .washington && review.evidence.count == 4)
        let summary = try ClaimReview(board: b, incidentID: r.id).selected(ClaimSelection())
        #expect(!summary.text.contains("Private dispatch") && !summary.text.contains("llamó"))
        let stale = MoveAction.releaseContact(review.revision, .init(kind: .released, detail: "Already released"))
        let count = try db.eventCount()
        #expect(throws: MoveInputError.reference) {
            try db.saveMoveAction(stale, moveID: b.move.id, householdID: UUID(), context: context(), custody: context())
        }
        #expect(try db.eventCount() == count)
    }

    @Test func atomicFailureColdStartAndLateContactsAfterDeletion() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("release.sqlite").path
        let db = try HouseholdStore(path: path)
        let probe = try DatabaseQueue(path: path)
        let creation = try Commands.createHousehold(context: context())
        let household = creation[0].streamId
        let batch = try SeattleFile(data: bytes()).prepare(in: household, context: context())
        #expect(throws: SeattleFileError.account) { try db.saveSeattleImport(batch) }
        try db.append(creation)
        let count = try db.eventCount()
        try probe.write {
            try $0.execute(
                sql: """
                    CREATE TRIGGER failContact BEFORE INSERT ON events WHEN NEW.type='move.release_contact_recorded'
                    BEGIN SELECT RAISE(ABORT,'No contact'); END
                    """)
        }
        #expect(throws: DatabaseError.self) { try db.saveSeattleImport(batch) }
        #expect(try db.eventCount() == count)
        #expect(try db.moves().isEmpty)
        try probe.write { try $0.execute(sql: "DROP TRIGGER failContact") }
        try db.saveSeattleImport(batch)
        let restarted = try HouseholdStore(path: path)
        let b = try #require(try restarted.moveBoard(id: batch.moveID))
        let row = try #require(b.pendingRelease)
        let later = try b.record(
            .releaseContact(.init(row, in: b), .init(kind: .agency, detail: "Private later reply")), context: context())
        let deletion = try b.record(.delete(row.id), context: context())
        let other = try HouseholdStore()
        try other.append(creation)
        try other.append([deletion, later])
        try other.append(Array(batch.events.reversed()))
        try save(.removeRelease(.init(row, in: b)), on: b, in: restarted)
        for replica in [restarted, other] {
            try replica.append(batch.events + [later, deletion])
            let after = try #require(try replica.moveBoard(id: batch.moveID))
            #expect(after.releases.isEmpty && after.releaseContacts.isEmpty && after.issues[row.id] == nil)
            #expect(after.charges.count == 2 && after.offers.count == 2)
            #expect(MoveBalance(after) == MoveBalance(b))
            #expect(after.observations.map(\.id) == b.observations.map(\.id))
            let removed = Set(try replica.pendingEventDeletions().map(\.eventId))
            #expect(removed.contains(later.id))
        }
        let remaining = try probe.read { try Data.fetchAll($0, sql: "SELECT envelopeJSON FROM events") }
        for s in ["Private later reply", "supervisor promised", "Example Transit", "Please confirm delivery."] {
            #expect(!remaining.contains { String(decoding: $0, as: UTF8.self).contains(s) })
        }
    }
}
