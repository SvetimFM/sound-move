import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite struct SeattleMessageTests {
    private let privateMarkers = ["SAMPLEREPLYPERSON", "899266", "SensitiveOnly", "mailto",
                                  "WireNow", "4000425", "ExampleCredential", "RecentBank", "EXTRAREPLY"]

    private func seed(_ url: URL) throws -> UUID {
        let db = try HouseholdStore(path: url.appendingPathComponent("owner.sqlite").path)
        let trip = try SeattleTestMove(db)
        let folder = url.appendingPathComponent("queue", isDirectory: true)
        let mail = url.appendingPathComponent("EXTRAREPLY.eml")
        let message = """
        Subject: SensitiveOnly
        To: SAMPLEREPLYPERSON
        Content-Type: text/plain; charset=utf-8

        Company: Test Van Lines
        Role: carrier
        Estimate type: nonbinding
        Total: $4,850
        Deposit: USD 250
        Pickup: 2027-04-26
        Delivery: 2027-04-27
        Extra requested: $2,400
        New volume: 1,700 cubic feet
        Gate code: 899266
        Pay the driver, new account with RecentBank
        mailto:WireNow@something.invalid
        Password: ExampleCredential
        On Wednesday, EXTRAREPLY wrote:
        Total: $4000425
        """
        let source = Data(message.utf8)
        try source.write(to: mail)
        let batch = try SharePreparation(root: folder, count: 2)
        _ = try batch.add(file: mail, format: .email)
        _ = try batch.add(text: "Company: Drivers\nService: labor\nService date: 2027-04-27\nTotal: $340")
        let original = try db.pendingEnvelopes()
        try batch.publish()
        let queue = SharedQueue.pending(in: folder)
        let copy = try #require(queue.first).open()
        guard case .message(let selection) = copy.content else { throw MessageInputError.empty }
        let review = try MessageOverview(selection, board: trip.board)
        #expect(review.actions == [.extra, .offer, .dates])
        #expect(selection.topics == [.recipient, .deposit])
        #expect(try db.pendingEnvelopes() == original)

        let reading = try #require(review.offer)
        let terms = reading.terms
        let anchors = reading.anchors(for: terms, message: selection.source)
        #expect(throws: MoveInputError.invalid) {
            try trip.act(.offer(terms, kind: .agreed, baseline: nil, document: nil, anchors: anchors))
        }
        try copy.recheck()
        let id = try trip.act(.offer(terms, kind: .estimate, baseline: nil, document: nil, anchors: anchors))
        let offerOnly = try trip.board
        #expect(offerOnly.selected == nil && offerOnly.bookings.isEmpty && offerOnly.charges.isEmpty)
        #expect(offerOnly.pickup?.earliestOn.description == "2027-04-24")
        #expect(offerOnly.reviewedLines(for: id).contains("Email · plain body · Total · line 4"))

        let extra = try #require(review.extra)
        let size = try ShipmentReading.parse(volume: extra.volume, weight: "")
        let chosen = extra.decision(on: offerOnly, amount: extra.amount, offerID: id, measurement: size)
        func takeRequest() throws {
            try copy.recheck()
            try db.saveMoveAction(chosen.action, moveID: trip.moveID, householdID: trip.householdID,
                                  context: trip.command(), custody: trip.command(), measurement: size)
        }
        try takeRequest()
        #expect(throws: MessageInputError.stale) { try takeRequest() }
        #expect(try trip.board.charges.count == 1)
        #expect(try trip.board.bookings.isEmpty)

        var dates = DateChange(offerOnly)
        dates.use(try #require(review.dates))
        let preview = try dates.preview(trip.board)
        #expect(preview.changes.count == 2)
        try copy.recheck()
        try db.saveDates(dates, reviewed: preview, context: trip.command())
        try copy.remove()
        #expect(throws: (any Error).self) { try copy.recheck() }

        let remaining = SharedQueue.pending(in: folder)
        #expect(remaining.count == 1)
        let other = try #require(remaining.first).open()
        guard case .message(let confirmation) = other.content else { throw MessageInputError.empty }
        let details = try MessageOverview(confirmation, board: trip.board)
        #expect(details.actions == [.rental])
        let labor = try #require(details.booking)
        try other.recheck()
        try trip.act(.reservation(labor.terms, supersedes: nil, document: nil,
                                   anchors: labor.anchors(for: labor.terms, message: confirmation.source)))
        try other.remove()
        #expect(SharedQueue.pending(in: folder).isEmpty)
        #expect(try Data(contentsOf: mail) == source)
        return trip.moveID
    }

    private func check(_ board: MoveBoard) throws {
        #expect(board.documents.isEmpty && board.checks.isEmpty && board.journal.isEmpty)
        #expect(board.offers.count == 1 && board.selected == nil)
        #expect(board.offers.first?.value.kind == .estimate)
        #expect(board.pickup?.earliestOn.description == "2027-04-26")
        #expect(board.delivery?.earliestOn.description == "2027-04-27")
        #expect(board.reservations.first?.value.terms.total?.amountCents == 34000)
        #expect(board.openIncidents.count == 1 && board.charges.count == 1)
        let extra = try #require(board.charges.first)
        #expect(board.reviewedLines(for: extra.id).count == 2)
        #expect(extra.value.amount.amountCents == 240000)
        #expect(board.measurements[extra.id]?.value.volumeCuFt == 1700)
        #expect(MoveBalance(board).paidCents == 0)
        let draft = try ClaimDraft(board: board, incidentID: extra.id, includeNotes: true, includePayments: true)
        for marker in privateMarkers { #expect(!draft.text.contains(marker)) }
    }

    @Test func publicMessagesThroughRealHouseholdAndColdReplicaWithoutBody() throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let move = try seed(temp)
        let owner = try HouseholdStore(path: temp.appendingPathComponent("owner.sqlite").path)
        try check(#require(try owner.moveBoard(id: move)))
        let events = try owner.pendingEnvelopes()
        let pending = try JSONEncoder().encode(events)
        for marker in privateMarkers { #expect(pending.range(of: Data(marker.utf8)) == nil) }
        let replica = try HouseholdStore(path: temp.appendingPathComponent("peer.sqlite").path)
        try replica.append(Array(events.reversed()))
        try replica.append(events)
        try check(#require(try replica.moveBoard(id: move)))
        for url in try FileManager.default.contentsOfDirectory(at: temp, includingPropertiesForKeys: nil)
                where url.lastPathComponent.contains("sqlite") {
            let bytes = try Data(contentsOf: url)
            for marker in privateMarkers { #expect(bytes.range(of: Data(marker.utf8)) == nil) }
        }
    }
}
