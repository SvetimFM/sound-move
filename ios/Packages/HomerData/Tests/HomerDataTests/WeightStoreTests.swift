import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct WeightStoreTests {
    private let price = Money(amountCents: 48000, currency: "USD")
    private func make(_ store: HouseholdStore, volume: Bool = false) throws -> (SeattleTestMove, UUID, UUID) {
        let h = try SeattleTestMove(store)
        func offer(_ vendor: String, _ n: String) throws -> UUID {
            let terms = MoveTerms(
                vendor: vendor, role: .carrier, carrier: nil, identifier: nil, quoteType: .nonbinding, total: price,
                deposit: nil, pickup: nil, delivery: nil, valuation: .unknown, cancellationOn: nil, terms: nil,
                written: true, surveyed: true, cashOnly: false, blankFields: false)
            let id = try h.act(.offer(terms, kind: .agreed, baseline: nil, document: nil))
            try h.act(.plan(.professional, .household, .cost, offer: id))
            try read(h, id, n)
            return id
        }
        func read(_ h: SeattleTestMove, _ id: UUID, _ value: String) throws {
            let m = try #require(try ShipmentReading.parse(volume: volume ? value : "", weight: volume ? "" : value))
            try h.act(.measurement(id, m))
        }
        let initial = try offer("First example mover", "4250")
        let request = try h.act(.money(.extraRequested, price, reason: "Private example request"))
        try read(h, request, "5970")
        _ = try offer("A different mover", "8212.99")
        return (h, initial, request)
    }
    private func session(_ h: SeattleTestMove, _ request: UUID) throws -> WeightSession {
        var s = WeightSession(in: try h.board, request: request)
        #expect(s.guide.trip == .unsure && s.values.isEmpty && s.sources == [.offer: 425000, .bill: 597000])
        s.choose(.us)
        s.choose(.origin)
        s.choose(.disclosed)
        s.enter()
        s.write(.offer, "12")
        #expect(throws: WeightProblem(.clearFirst, .offer)) { try s.use(.offer) }
        s.write(.offer, "")
        try s.use(.offer)
        #expect(s.values == [.offer: "4,250"])
        s.confirmPairs(true)
        try s.use(.bill)
        #expect(!s.confirmed)
        let src = "Net 5,970 lb\nPrivate Review Road\nAccess code 4761\nGross 13,120 lb\nTare 8,150 lb"
        try s.read([src], for: .first, revision: s.revision)
        for k in WeightTicket.first.fields { s.select(k, true) }
        try s.apply()
        s.confirmPairs(true)
        try s.compare()
        #expect(s.result?.first.net == 497000 && s.result?.outcome == .checkNet)
        #expect(s.result?.gaps.map(\.difference) == [72000, 100000])
        return s
    }
    private func note(_ h: SeattleTestMove, _ s: inout WeightSession) throws -> WeightNote {
        s.reviewNote()
        let b = try h.board
        #expect(throws: WeightProblem(.reviewFirst)) { try s.note(in: b, owner: h.householdID) }
        s.approve(true)
        return try s.note(in: b, owner: h.householdID)
    }
    @Test func oneInertNotePersistsAcrossRestartReplayAndDeletion() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("history.sqlite").path
        let (h, offer, request) = try make(HouseholdStore(path: path))
        let before = try h.board
        #expect(before.selected?.id != offer)
        var s = try session(h, request)
        s.reviewQuestion()
        s.approve(true)
        let plain = try s.question(in: before, owner: h.householdID)
        #expect(!plain.contains("4,970") && plain.contains("I request a reweigh"))
        s.includeFigures(true)
        #expect(!s.approved)
        s.approve(true)
        let full = try s.question(in: before, owner: h.householdID)
        #expect(full.contains("4,970") && full.contains("+1,000"))
        s.back()
        s.reviewNote()
        s.approve(true)
        s.setLanguage()
        #expect(!s.approved)
        s.back()
        #expect(try h.board.entries == before.entries)
        let reviewed = try note(h, &s)
        #expect(reviewed.detail == s.preview && reviewed.detail.contains("Primero − oferta +720"))
        for hidden in [
            "Private", "mover", "4761", "Road", "Access", "8,212.99", h.householdID.uuidString, request.uuidString,
        ] {
            #expect(!reviewed.detail.contains(hidden) && !full.contains(hidden))
        }
        let id = try h.store.saveWeightNote(reviewed, context: h.command())
        s.saved()
        #expect(s.step == .saved && !s.changed && s.preview == nil)
        #expect(throws: WeightProblem(.stale)) { try h.store.saveWeightNote(reviewed, context: h.command()) }
        let opened = try HouseholdStore(path: path)
        let after = try #require(try opened.moveBoard(id: h.moveID))
        #expect(after.journal.count == 1 && after.journal.first?.id == id)
        #expect(after.journal.first?.value.detail == reviewed.detail && after.journal.first?.value.kind == .paperwork)
        #expect(after.journal.first?.value.captureId == nil)
        #expect(after.entries.count == before.entries.count + 1)
        #expect(
            after.charges == before.charges && after.measurements == before.measurements
                && after.offers == before.offers)
        #expect(after.issues == before.issues && after.plan == before.plan)
        let clone = try HouseholdStore()
        let events = try opened.pendingEnvelopes()
        try clone.append(Array(events.reversed()))
        try clone.append(events)
        #expect(try clone.moveBoard(id: h.moveID)?.journal == after.journal)
        try h.act(.delete(id))
        #expect(throws: (any Error).self) { try opened.saveWeightNote(reviewed, context: h.command()) }
        #expect(try h.board.journal.isEmpty)
        #expect(try h.board.charges == before.charges)
    }
    @Test(arguments: ["edit", "clear", "offer", "request", "journal", "household", "move"])
    func staleReviewCannotSaveOrShare(change: String) throws {
        let (h, offer, request) = try make(HouseholdStore())
        var letter = try session(h, request)
        var record = letter
        let approved = try note(h, &record)
        letter.reviewQuestion()
        letter.includeFigures(true)
        letter.approve(true)
        var owner = h.householdID
        switch change {
        case "edit":
            let new = try #require(try ShipmentReading.parse(volume: "", weight: "5970.01"))
            try h.act(.measurement(request, new))
        case "clear":
            let id = try #require(try h.board.measurements[offer]?.id)
            try h.act(.delete(id))
        case "offer": try h.act(.delete(offer))
        case "request": try h.act(.delete(request))
        case "journal": try h.act(.journal(.note, "Another note", capture: nil))
        case "household": owner = UUID()
        default: try h.store.removeMove(h.store.reviewMoveRemoval(h.moveID, in: h.householdID), context: h.command())
        }
        let current = try h.store.helperBoard(id: h.moveID, household: owner)
        #expect(throws: WeightProblem(.stale)) { try letter.question(in: current, owner: owner) }
        #expect(throws: WeightProblem(.stale)) { try record.note(in: current, owner: owner) }
        if change != "household" {
            #expect(throws: WeightProblem(.stale)) { try h.store.saveWeightNote(approved, context: h.command()) }
        } else {
            let new = try HouseholdStore()
            #expect(throws: WeightProblem(.stale)) { try new.saveWeightNote(approved, context: h.command()) }
        }
        record.observe(current, owner: owner)
        letter.observe(current, owner: owner)
        #expect(record.step == .stale && record.values.isEmpty && record.preview == nil)
        #expect(letter.step == .stale && letter.sources.isEmpty && letter.preview == nil)
        #expect(try h.store.moveBoard(id: h.moveID)?.journal.contains { $0.value.detail == approved.detail } != true)
    }
    @Test func volumeNoEstimateOrUnrelatedPaymentCannotSupplyAWeight() throws {
        let (h, _, request) = try make(HouseholdStore(), volume: true)
        let bill = try h.act(.money(.payment, price, reason: "Private payment"))
        let b = try h.board
        #expect(WeightSession(in: b, request: bill).step == .stale)
        #expect(WeightSession(request: request).step == .stale)
        var s = WeightSession(in: b, request: request)
        #expect(s.sources.isEmpty && s.noPounds)
        s.reviewQuestion()
        #expect(s.preview?.contains("conversion") == true)
        s.back()
        s.enter()
        #expect(throws: WeightProblem(.changedReadings)) { try s.use(.offer) }
        s.write(.printed, "212.99")
        s.confirmPairs(true)
        try s.compare()
        let record = try note(h, &s)
        _ = try h.store.saveWeightNote(record, context: h.command())
        try h.act(.delete(request))
        #expect(try h.board.journal.first?.value.detail == record.detail)
        #expect(WeightSession(in: try h.board, request: request).step == .stale)
    }
}

extension WeightStoreTests {
    @Test func guideImportKeepsTheSpanishNoteWithoutTurningItIntoNewReadingsOrCharges() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let bytes = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-weight.json"))
        let file = try SeattleFile(data: bytes)
        #expect(file.route == .interstate && file.paidCents == 0 && file.requestedCents == 0)
        let text = try #require(file.book.journal.first?.detail)
        #expect(text.contains("13,120 − 8,150 = 4,970") && text.contains("Nuevo pesaje − primero +49.99"))
        let store = try HouseholdStore()
        let device = UUID()
        let generator = HLCGenerator()
        func command() -> CommandContext { .init(deviceId: device, hlcGenerator: generator) }
        let owner = try Commands.createHousehold(context: command())
        try store.append(owner)
        let batch = try file.prepare(in: owner[0].streamId, context: command())
        try store.saveSeattleImport(batch)
        try store.saveSeattleImport(batch)
        let b = try #require(try store.moveBoard(id: batch.moveID))
        let entry = try #require(b.journal.first)
        #expect(b.journal.count == 1 && entry.fromGuide && entry.value.kind == .paperwork)
        #expect(entry.id != file.book.journal.first?.id)
        #expect(entry.value.detail == text && entry.value.captureId == nil)
        #expect(b.measurements.isEmpty && b.charges.isEmpty && b.offers.isEmpty && b.issues.isEmpty)
        #expect(WeightSession(in: b).sources.isEmpty)
    }

    @Test func acknowledgingTheExistingEntriesDoesNotInvalidateApproval() throws {
        let (h, offer, request) = try make(HouseholdStore())
        var s = try session(h, request)
        let before = try note(h, &s)
        let events = try h.store.pendingEnvelopes()
        let when = Date(timeIntervalSince1970: 1_900_000_999)
        try h.store.append(events.reversed().map { $0.withRecordedAt(when) })
        let b = try h.board
        #expect(b.measurements[offer]?.recordedAt == when && b.measurements[request]?.recordedAt == when)
        s.observe(b, owner: h.householdID)
        #expect(s.approved && s.preview == before.detail)
        _ = try h.store.saveWeightNote(before, context: h.command())
        #expect(try h.board.journal.first?.value.detail == before.detail)
    }
}
