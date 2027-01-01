import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// The same expectations apply to the checked-in fictional copy and a
/// newly written one from the built page. Use an unrelated local move and
/// reopen the database before trying any edits on the imported record.
@Suite struct DeliveryReturnTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    private func source() -> URL {
        if let path = ProcessInfo.processInfo.environment["HOMER_TEST_DELIVERY_RETURN"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        var folder = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { folder.deleteLastPathComponent() }
        return folder.appendingPathComponent("schemas/vectors/phone-delivery-book.json")
    }

    @Test func deliveryRecordFromTheShippedGuide() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("practice.sqlite").path

        let input = source()
        let previous = try Data(contentsOf: input)
        let reader = try SeattleCopyReader(input)
        #expect(reader.plain == nil)
        let file = try reader.unlock("Practice only 🌲 · Mudanza del café")
        let ids = try reviewAndAccept(file, path: path)
        let db = try HouseholdStore(path: path)
        let board = try #require(try db.moveBoard(id: ids.imported))
        let other = try #require(try db.moveBoard(id: ids.existing))
        #expect(try db.moves().count == 2)
        #expect(other.charges.isEmpty && other.releases.isEmpty && other.items.isEmpty)
        #expect(other.boxes.isEmpty && other.observations.isEmpty)
        try reviewDelivery(board, file: file)
        try reviewLedgerAndLoad(board)
        try revise(board, store: db)
        #expect(try Data(contentsOf: input) == previous)
        try SeattleTestMove.acknowledgeExample("delivery", at: input)
    }

    private func reviewAndAccept(_ file: SeattleFile, path: String) throws -> (existing: UUID, imported: UUID) {
        let household = try SeattleTestMove(HouseholdStore(path: path))
        let before = try household.store.eventCount()
        #expect(file.destination.city == "Tacoma")
        #expect(file.totalUnits == 10 && file.movingUnits == 8)
        #expect(file.paidCents == 14922 && file.requestedCents == 480000)
        let preview = SeattlePreview(file)
        let money = try #require(preview.records.first { $0.title == "Charges and payments" })
        #expect(preview.requestHistory.followUp == "1 of 2 · Charge 2")
        #expect(money.lines.count == 3)
        let a = try #require(money.lines.first { $0.detail.contains("Earlier shuttle") })
        let b = try #require(money.lines.first { $0.detail.contains("Later stair request") })
        #expect(a.title.contains("Charge 1 · Resolved") && !a.title.contains("Charge 2"))
        #expect(b.title.contains("Charge 2 · Open") && !b.title.contains("Charge 1"))
        #expect(!money.lines[0].title.contains("Charge 1"))
        let groups = preview.records.filter { $0.title.hasPrefix("Delivery report ") }
        #expect(groups.count == 11)
        let first = try #require(groups.first)
        #expect(first.title == "Delivery report 1" && first.lines.count == 13)
        let text = first.lines.map(\.detail).joined(separator: "\n")
        for term in [
            "Private dispatch", "Correction from resident", "Llamada 9 · recepción", "An old remedy",
            "Confirm the date",
        ] {
            #expect(text.contains(term))
        }
        #expect(!text.contains("Received the other load"))
        let batch = try file.prepare(in: household.householdID, context: household.command())
        #expect(try household.store.eventCount() == before)
        #expect(try household.store.moves().count == 1)
        try household.store.saveSeattleImport(batch)
        #expect(household.moveID != batch.moveID)
        return (household.moveID, batch.moveID)
    }

    private func reviewDelivery(_ board: MoveBoard, file: SeattleFile) throws {
        let history = try #require(file.deliveryReports)
        #expect(history.reports.count == 11 && board.releases.count == 11)
        #expect(board.releaseContacts.count == 10)
        #expect(board.incidents.count == 13 && board.openIncidents.count == 11)
        #expect(board.reportsForReview.first?.id == board.releases.last?.id)
        for (source, local) in zip(history.reports, board.releases) {
            #expect(source.id != local.id)
            #expect(local.fromGuide && local.value.report == source.report)
            #expect(abs(local.occurredAt.timeIntervalSince(source.occurredAt)) < 0.002)
        }
        let first = try #require(board.releases.first)
        let second = try #require(board.releases.dropFirst().first)
        let read = ReleaseReview(first, in: board)
        #expect(read.reportLabel == "Report 1" && read.hasCorrection && read.latestCorrectionPage == 1)
        #expect(read.contacts.count == 10 && read.contacts.first?.value.contact.kind == .correction)
        #expect(read.contacts.last?.value.contact.detail == "Llamada 9 · recepción")
        for (source, local) in zip(history.contacts, read.contacts) {
            #expect(source.id != local.id)
            #expect(local.value.reportId == first.id && local.value.contact == source.contact)
            #expect(abs(local.occurredAt.timeIntervalSince(source.occurredAt)) < 0.002)
            #expect(board.deliveryHistoryTarget(local.id)?.entryID == first.id)
        }
        #expect(read.outcomes.map(\.value.state) == [.open, .submitted])
        #expect(read.outcomes.map { $0.value.amount?.amountCents } == [18455, 0])
        #expect(board.issues[first.id]?.value.remedy == "Confirm the date")
        #expect(board.issues[second.id]?.value.state == .resolved)
        #expect(board.issues[second.id]?.value.remedy == "Received the other load")
        #expect(board.followups(for: second.id).isEmpty)
        for source in history.outcomes {
            let slot = try #require(history.reports.firstIndex { $0.id == source.entryId })
            let owner = try #require(board.releases.dropFirst(slot).first)
            let match = try #require(board.releaseOutcomes(for: owner.id).first { $0.value.remedy == source.remedy })
            #expect(source.id != match.id && match.value.entryId == owner.id)
            #expect(abs(match.occurredAt.timeIntervalSince(source.occurredAt)) < 0.002)
        }
        let index = IncidentDirectory(board: board, reports: board.reportsForReview)
        #expect(index.results().pages == 2)
        #expect(index.results(.init(query: "Report 1", state: .submitted)).rows.map(\.id) == [first.id])
        #expect(index.results(.init(query: "Report 2", state: .resolved)).rows.map(\.id) == [second.id])
        #expect(index.results(.init(query: "Private")).count == 0)
        let claim = try ClaimReview(board: board, incidentID: first.id)
        #expect(claim.releaseAmounts.isEmpty)
        let request = try claim.selected(ClaimSelection()).text
        #expect(request.contains("Confirm the date"))
        for term in [
            "7,250", "5,335", "200.03", "2,400", "Private dispatch", "Correction from", "Llamada", "old remedy",
        ] {
            #expect(!request.contains(term))
        }
    }

    private func reviewLedgerAndLoad(_ board: MoveBoard) throws {
        let balance = MoveBalance(board)
        #expect(balance.paidCents == 14922 && balance.requestedCents == 480000)
        #expect(board.charges.count == 3 && balance.expensesCents == 0)
        let charges = board.charges.filter { $0.value.kind == .extraRequested }
        #expect(charges.map(\.value.reason) == ["Earlier shuttle", "Later stair request"])
        let first = try #require(charges.first)
        let last = try #require(charges.last)
        #expect(board.issues[first.id]?.value.state == .resolved)
        #expect(board.issues[first.id]?.value.remedy == "Cancelled shuttle")
        #expect(board.issues[last.id] == nil)
        let history = ExtraRequestHistory(board)
        #expect(history.followUp == "1 of 2 · Charge 2")
        #expect(history[first.id]?.description == "Charge 1 · Resolved")
        #expect(history[last.id]?.description == "Charge 2 · Open")
        let index = IncidentDirectory(board: board, reports: board.reportsForReview)
        #expect(index.results(.init(query: "Charge 1", state: .resolved)).rows.map(\.id) == [first.id])
        #expect(index.results(.init(query: "Charge 2", state: .open)).rows.map(\.id) == [last.id])
        let cargo = Reconciliation(board)
        #expect(cargo.itemCount.total == 7 && cargo.itemCount.unchecked == 7)
        #expect(cargo.boxCount.unchecked == 1 && cargo.boxCount.total == 1)
        #expect(cargo.loaded == 0 && cargo.received == 0 && cargo.missing == 0)
        #expect(board.moving.map(\.quantity).sorted() == [1, 6])
        #expect(board.items.contains { $0.disposition == .donate && $0.quantity == 2 })
        let box = try #require(board.boxes.first)
        #expect(box.fragile && box.number == 4 && box.contentsSummary == "Phone carton 1 · Café")
    }

    private func revise(_ board: MoveBoard, store: HouseholdStore) throws {
        let first = try #require(board.releases.first)
        let row = MoveIncident.release(first)
        var earlier = IssueRevision(row, in: board)
        earlier.state = .resolved
        let original = ReleaseReview(first, in: board)
        let call = MoveAction.releaseContact(original.revision, .init(kind: .office, detail: "After the return"))
        try store.saveMoveAction(
            call, moveID: board.move.id, householdID: board.move.householdId,
            context: context(), custody: context())
        let before = try store.eventCount()
        #expect(throws: IssueEditError.stale) { try store.saveIssue(earlier, context: context()) }
        #expect(try store.eventCount() == before)
        let refreshed = try #require(try store.moveBoard(id: board.move.id))
        let active = try #require(refreshed.releases.first(where: { $0.id == first.id }))
        let review = ReleaseReview(active, in: refreshed)
        #expect(review.hasCorrection && review.contacts.count == 11)
        #expect(review.contacts.last?.value.contact.detail == "After the return")
        #expect(refreshed.issues[first.id]?.value.state == .submitted)
        var latest = IssueRevision(.release(active), in: refreshed)
        latest.state = .resolved
        try store.saveIssue(latest, context: context())
        let updated = try #require(try store.moveBoard(id: board.move.id))
        #expect(updated.openIncidents.count == 10)
        #expect(updated.issues[first.id]?.value.state == .resolved)
        #expect(updated.releaseOutcomes(for: first.id).count == 3)
        try reviewLedgerAndLoad(updated)
    }
}
