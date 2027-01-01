import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct LossReportTests {
    private struct Household {
        let clock = HLCGenerator()
        let device = UUID()
        let move = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(), dateWindow: nil,
            captureIntent: nil)
        let room = UUID(), bowl = UUID(), box = UUID()
        var observations = [EventEnvelope]()
        var captures = [CaptureProjection]()
        var papers = [DocumentProjection]()
        var quantity = 6
        var estimate = false
        var deleted = false
        var packed = false
        var contents = "Private journal"
        var scanned: Date?
        var duplicate = false
        var board: MoveBoard {
            let line = InventoryLine("Ceramic Bowls", quantity: quantity)
            let item = ItemProjection(
                id: bowl, householdId: move.householdId, homeId: move.originHomeId, roomId: room,
                label: "Ceramic Bowls", category: .furniture, quantity: quantity, quantityIsEstimate: estimate,
                volumeRange: line.volume, weightRange: line.weight, dimensionRange: nil, fragile: true,
                disassemblyNotes: nil, disposition: .move)
            let carton = BoxProjection(
                id: box, householdId: move.householdId, homeId: move.originHomeId, roomId: room, number: 2,
                contentsSummary: contents, fragile: false, captureIds: [], itemIds: packed ? [bowl] : [],
                custodyByPoint: scanned.map { [.delivered: .init(occurredAt: $0, who: .me)] } ?? [:])
            let conflict = BoxProjection(
                id: UUID(), householdId: move.householdId, homeId: move.originHomeId, roomId: room, number: 2,
                contentsSummary: "Other", fragile: false, captureIds: [], itemIds: [])
            return MoveBoard(
                move: move, items: deleted ? [] : [item], boxes: duplicate ? [carton, conflict] : [carton],
                captures: captures, documents: papers, events: observations.reversed() + observations)
        }
        func money(_ cents: Int) -> Money { .init(amountCents: cents, currency: "USD") }
        @discardableResult mutating func record(_ action: MoveAction) throws -> UUID {
            let event = try board.record(action, context: .init(deviceId: device, hlcGenerator: clock))
            observations.append(event)
            return event.streamId
        }
        mutating func offer(carrier: String? = "North Carrier") throws {
            let terms = MoveTerms(
                vendor: "Fictional Broker", role: .broker, carrier: carrier, identifier: nil, quoteType: .nonbinding,
                total: money(450000), deposit: nil, pickup: nil, delivery: nil, valuation: .fullValue,
                cancellationOn: nil, terms: nil, written: true, surveyed: false, cashOnly: false, blankFields: false)
            let id = try record(.offer(terms, kind: .agreed, baseline: nil, document: nil))
            try record(.plan(.professional, .shared, .cost, offer: id))
        }
        @discardableResult mutating func bowlCount(
            _ present: Int = 3, _ damaged: Int = 1, _ missing: Int = 2, photo: UUID? = nil
        ) throws -> UUID {
            try record(
                .condition(
                    bowl, .item, .countedDelivery, detail: "Private notes for us", capture: photo,
                    tally: .init(expected: quantity, present: present, damaged: damaged, missing: missing)))
        }
        @discardableResult mutating func boxMissing() throws -> UUID {
            try record(.condition(box, .box, .missing, detail: "Internal observation", capture: nil))
        }
        mutating func capture(_ point: CustodyPoint, _ digest: String) -> UUID {
            let id = UUID()
            captures.append(
                .init(
                    id: id, householdId: move.householdId, homeId: move.originHomeId, roomId: room, moveId: move.id,
                    mediaType: .jpeg, widthPx: 18, heightPx: 18, byteCount: 300,
                    sha256: String(repeating: digest, count: 64), takenAt: Date(), custodyPoint: point, source: .camera)
            )
            return id
        }
        mutating func document(_ digest: String = "d") {
            papers.append(
                .init(
                    id: UUID(), householdId: move.householdId, moveId: move.id,
                    sha256: String(repeating: digest, count: 64), pageCount: 16, byteCount: 2300, channel: .fileImport,
                    receivedAt: Date(), kind: .billOfLading, classificationConfidence: nil, quoteExtraction: nil,
                    confirmedFacts: [:]))
        }
        func worksheet() -> LossLetter {
            var draft = LossLetter(in: board)
            draft.service = .washington
            draft.to = "North Carrier"
            draft.from = "Rosa Muñoz"
            draft.reference = "M-T203"
            return draft
        }
        func line(_ id: UUID, letter: LossLetter, price: String = "34.01") throws -> LossLine {
            var row = try letter.begin(id)
            row.piece = id == letter.reports.first(where: { $0.subjectID == bowl })?.id ? "Bowl set" : "Unopened carton"
            row.detail = row.damaged == "0" ? "" : "Chipped rim"
            row.money = price
            return row
        }
    }

    @Test func anOpenGroupAndCartonLeaveEverythingElsePrivate() throws {
        var h = Household()
        try h.offer()
        try h.record(.stage(.delivery))
        let first = try h.bowlCount()
        try h.record(.issue(first, .open, remedy: "My private request", amount: h.money(4213)))
        try h.record(.lossValues(first, declared: h.money(100000), replacement: h.money(29000), repair: h.money(1400)))
        try h.record(.money(.extraRequested, h.money(25000), reason: "Stairs"))
        let second = try h.boxMissing()
        let original = h.board.entries.map(\.id)
        var draft = h.worksheet()
        #expect(draft.lines.isEmpty && draft.reports.count == 2)
        let report = try #require(draft.reports.first { $0.id == first })
        #expect(!report.blocked && report.missing == 2 && report.damaged == 1)
        #expect(report.requested == "42.13" && report.suggestedName == "Ceramic Bowls")
        #expect(report.carrier == "North Carrier")
        var row = try draft.begin(first)
        #expect(
            row.piece.isEmpty && row.money.isEmpty && row.detail.isEmpty && row.missing == "2" && row.damaged == "1")
        row.piece = try #require(report.suggestedName)
        row.detail = "One chipped rim"
        row.money = try #require(report.requested)
        try draft.keep(row)
        #expect(throws: LossProblem(.duplicate)) { try draft.begin(first) }
        row.missing = "3"
        #expect(throws: LossProblem(.stale, nil, line: row.id)) { try draft.keep(row) }
        try draft.keep(h.line(second, letter: draft, price: "100.04"))
        #expect(draft.total == 14217 && draft.available.isEmpty)
        let review = try draft.review(in: h.board)
        #expect(review.differentCarriers.isEmpty)
        #expect(review.text.contains("Missing · 2\nReceived damaged · 1"))
        #expect(review.text.contains("Total requested · $142.17 USD"))
        for hidden in [
            "unchecked", "Private", "private", "observation", "$290", "$1,000", "$250", "$14.00", "$4,500", "Broker",
            h.bowl.uuidString, first.uuidString,
        ] {
            #expect(!review.text.contains(hidden), "Omit \(hidden)")
        }
        #expect(h.board.entries.map(\.id) == original)
        #expect(h.board.issues[first]?.value.state == .open)
        var consent = LossConsent(review)
        consent.intent = true
        consent.privateCopy = true
        #expect(try consent.approved(draft, in: h.board).text == review.text)
        draft.to = "North Carriers"
        let changed = try draft.review(in: h.board)
        #expect(changed.differentCarriers == ["North Carrier"])
        #expect(throws: LossProblem(.stale)) { try consent.approved(draft, in: h.board) }
        var verify = LossConsent(changed)
        verify.intent = true
        verify.privateCopy = true
        #expect(throws: LossProblem(.reviewFirst)) { try verify.approved(draft, in: h.board) }
        verify.carrierCheck = true
        #expect(try verify.approved(draft, in: h.board).text == changed.text)
    }

    @Test(arguments: [false, true]) func cartonContentsAreCheckedBothWays(reversed: Bool) throws {
        for direct in [false, true] {
            var h = Household()
            h.packed = direct
            if !direct { h.contents = "Fragile · 6 × Céramic bowls, Dinner plates" }
            try h.record(.stage(.delivery))
            let a = try h.boxMissing()
            let b = try h.bowlCount()
            var draft = h.worksheet()
            try draft.keep(h.line(reversed ? a : b, letter: draft))
            let second = try h.line(reversed ? b : a, letter: draft)
            #expect(throws: LossProblem(.overlap, nil, line: second.id)) { try draft.keep(second) }
            #expect(draft.lines.count == 1 && draft.total == 3401)
            draft.remove(draft.lines[0].id)
            try draft.keep(second)
            #expect(draft.lines.count == 1)
        }
    }

    @Test func submissionRecoveryUncertainCountsAndOwnershipInvalidateReview() throws {
        var h = Household()
        try h.record(.stage(.delivery))
        let a = try h.bowlCount()
        let b = try h.boxMissing()
        var draft = h.worksheet()
        let line = try h.line(a, letter: draft)
        try draft.keep(line)
        let review = try draft.review(in: h.board)
        var consent = LossConsent(review)
        consent.intent = true
        consent.privateCopy = true
        func rejects(_ copy: MoveBoard?) {
            #expect(throws: LossProblem(.stale)) { try consent.approved(draft, in: copy) }
        }
        rejects(nil)
        rejects(Household().board)
        var same = h.worksheet()
        #expect(throws: LossProblem(.stale, nil, line: line.id)) { try same.keep(line) }
        var change = h
        change.quantity = 9
        rejects(change.board)
        #expect(throws: LossProblem(.uncertain)) { try change.worksheet().begin(a) }
        change = h
        change.estimate = true
        rejects(change.board)
        #expect(throws: LossProblem(.uncertain)) { try change.worksheet().begin(a) }
        change = h
        change.duplicate = true
        #expect(throws: LossProblem(.uncertain)) { try change.worksheet().begin(b) }
        change = h
        change.deleted = true
        rejects(change.board)
        #expect(change.worksheet().reports.map(\.id) == [b])
        change = h
        change.scanned = Date().addingTimeInterval(100)
        rejects(change.board)
        #expect(change.worksheet().reports.map(\.id) == [a])
        change = h
        try change.bowlCount()
        rejects(change.board)
        change = h
        try change.record(.issue(a, .open, remedy: nil, amount: h.money(67890)))
        rejects(change.board)
        try change.record(.issue(a, .submitted, remedy: nil, amount: h.money(78190)))
        #expect(change.worksheet().reports.map(\.id) == [b])
        try change.record(.issue(b, .resolved, remedy: nil, amount: nil))
        #expect(change.worksheet().reports.isEmpty)
        try change.record(.issue(a, .open, remedy: "Correction", amount: nil))
        #expect(change.worksheet().reports.map(\.id) == [a])
        #expect(change.worksheet().reports.first?.requested == nil)
        try change.bowlCount(6, 0, 0)
        #expect(change.worksheet().reports.isEmpty)
        rejects(change.board)
        let next = try change.bowlCount(5, 0, 1)
        #expect(next != a && change.worksheet().reports.map(\.id) == [next])
        #expect(throws: LossProblem(.uncertain)) { try change.worksheet().begin(a) }
    }

    @Test func versionsAndUnknownCarrierDoNotMix() throws {
        var h = Household()
        try h.offer(carrier: nil)
        try h.record(.stage(.delivery))
        let a = try h.bowlCount()
        try h.offer()
        let b = try h.boxMissing()
        var draft = h.worksheet()
        #expect(draft.reports.first(where: { $0.id == a })?.carrier == nil)
        try draft.keep(h.line(a, letter: draft))
        let second = try h.line(b, letter: draft)
        #expect(throws: LossProblem(.separate, nil, line: second.id)) { try draft.keep(second) }
        try h.bowlCount()
        #expect(throws: LossProblem(.uncertain)) { try h.worksheet().begin(a) }
    }

    @Test func evidenceIsOptInIdentityBoundAndLimited() throws {
        var h = Household()
        h.document()
        h.document()
        let before = h.capture(.pickup, "a")
        let pickup = h.capture(.pickup, "b")
        let delivery = h.capture(.delivery, "c")
        let unrelated = h.capture(.delivery, "d")
        try h.record(.condition(h.bowl, .item, .beforeLoading, detail: nil, capture: before))
        try h.record(.stage(.pickup))
        try h.record(.condition(h.bowl, .item, .loaded, detail: nil, capture: pickup))
        try h.record(.stage(.delivery))
        let id = try h.bowlCount(photo: delivery)
        var letter = h.worksheet()
        #expect(letter.choices.photos.isEmpty)
        let row = try h.line(id, letter: letter)
        try letter.keep(row)
        let choices = letter.choices
        #expect(choices.photos.map(\.id) == [before, pickup, delivery] && choices.papers.count == 2)
        #expect(try letter.review(in: h.board).attachmentCount == 0)
        #expect(!choices.photos.contains { $0.id == unrelated })
        let first = ClaimPage(paper: choices.papers[0], number: 3)
        letter.evidence.photos = [before, delivery]
        letter.evidence.pages = [first]
        let review = try letter.review(in: h.board)
        #expect(review.photos.map(\.id) == [before, delivery] && review.pages == [first])
        #expect(review.photos.map(\.caption) == ["Property 1 · Before loading", "Property 1 · At delivery"])
        #expect(!review.text.contains("SHA") && !review.text.contains("Photo"))
        var consent = LossConsent(review)
        consent.intent = true
        consent.privateCopy = true
        #expect(try consent.approved(letter, in: h.board).pages == [first])
        letter.evidence.photos.insert(unrelated)
        #expect(throws: LossProblem(.proofFailure)) { try letter.review(in: h.board) }
        letter.evidence.photos = [delivery]
        #expect(throws: LossProblem(.stale)) { try consent.approved(letter, in: h.board) }
        letter.evidence.pages.insert(.init(paper: choices.papers[1], number: 3))
        #expect(throws: LossProblem(.proofDuplicate)) { try letter.review(in: h.board) }
        letter.evidence.pages = [.init(paper: choices.papers[0], number: 17)]
        #expect(throws: LossProblem(.proofFailure)) { try letter.review(in: h.board) }
        letter.evidence.pages = Set((1...13).map { ClaimPage(paper: choices.papers[0], number: $0) })
        #expect(throws: LossProblem(.proofLimits)) { try letter.review(in: h.board) }
        letter.evidence.pages = [first]
        let title = try letter.review(in: h.board)
        letter.spanish = true
        let translated = try letter.review(in: h.board)
        #expect(translated.photos.first?.caption == "Bien 1 · Al entregar")
        #expect(translated.text != title.text)
        var changed = h
        changed.captures.removeAll { $0.id == delivery }
        #expect(throws: LossProblem(.stale)) { try letter.review(in: changed.board) }
        changed = h
        changed.papers.removeAll()
        #expect(throws: LossProblem(.stale)) { try letter.review(in: changed.board) }
        letter.remove(row.id)
        #expect(letter.evidence.count == 0)
    }

    @Test func duplicatePixelsCannotBecomeTwoExhibits() throws {
        var h = Household()
        let a = h.capture(.pickup, "a")
        let b = h.capture(.delivery, "A")
        try h.record(.condition(h.bowl, .item, .beforeLoading, detail: nil, capture: a))
        try h.record(.stage(.delivery))
        let id = try h.bowlCount(photo: b)
        var letter = h.worksheet()
        try letter.keep(h.line(id, letter: letter))
        letter.evidence.photos = [a, b]
        #expect(throws: LossProblem(.proofDuplicate)) { try letter.review(in: h.board) }
    }
}

extension LossReportTests {
    @Test func bilingualSessionRechecksEveryChangeAndStopsOnRecovery() throws {
        var home = Household()
        try home.offer()
        try home.record(.stage(.delivery))
        let source = try home.bowlCount()
        try home.record(.issue(source, .open, remedy: nil, amount: home.money(4213)))
        let board = home.board
        let owner = board.move.householdId
        var s = LossSession(in: board, preferred: source)
        #expect(s.letter.lines.isEmpty && !s.pending)
        s.choose(.washington)
        try s.advance(in: board)
        #expect(s.step == .shipment)
        s.write(.to, "A different carrier")
        s.write(.reference, "BOL 12334")
        #expect(throws: LossProblem(.required, .from)) { try s.advance(in: board) }
        s.write(.from, "Rosa Muñoz")
        try s.advance(in: board)
        #expect(s.step == .property)
        try s.include(source)
        let record = try #require(s.letter.reports.first)
        s.write(.missing, "7")
        #expect(s.value(.missing) == "2" && !s.dirtyLine)
        s.write(.piece, try #require(record.suggestedName))
        s.write(.detail, "Broken edge")
        s.write(.money, "0.002")
        #expect(throws: LossProblem.self) { try s.advance(in: board) }
        try s.language(in: board)
        #expect(s.dirtyLine && s.value(.money) == "0.002" && s.value(.piece) == "Ceramic Bowls")
        s.write(.money, try #require(record.requested))
        try s.advance(in: board)
        let row = try #require(s.letter.lines.first)
        try s.edit(row.id)
        s.write(.money, "700")
        #expect(s.dirtyLine && s.updating)
        s.back()
        #expect(!s.dirtyLine && s.pending && s.letter.total == 4213)
        s.evidence()
        #expect(s.step == .evidence)
        try s.advance(in: board)
        try s.advance(in: board)
        #expect(s.step == .preview && s.letter.spanish)
        s.confirm(.intent, true)
        s.confirm(.privateCopy, true)
        #expect(throws: LossProblem(.reviewFirst)) { try s.approved(in: board, owner: owner) }
        s.confirm(.carrierCheck, true)
        let spanish = try s.approved(in: board, owner: owner)
        #expect(spanish.text.contains("Broken edge") && spanish.text.contains("Faltan · 2"))
        #expect(throws: LossProblem(.stale)) { try s.approved(in: board, owner: UUID()) }
        try s.language(in: board)
        #expect(!s.checked(.intent) && !s.checked(.privateCopy) && !s.checked(.carrierCheck))
        #expect(throws: LossProblem(.reviewFirst)) { try s.approved(in: board, owner: owner) }
        for key: LossWords.Key in [.intent, .carrierCheck, .privateCopy] { s.confirm(key, true) }
        let english = try s.approved(in: board, owner: owner)
        #expect(english.text.contains("Missing · 2") && english.text != spanish.text)
        var wrong = s
        wrong.observe(board, owner: UUID())
        #expect(wrong.step == .stale && wrong.consent == nil && wrong.letter.lines.isEmpty)
        s.observe(board, owner: owner)
        #expect(s.step == .preview && s.consent?.ready == true)
        try home.bowlCount(6, 0, 0)
        #expect(throws: LossProblem(.stale)) { try s.approved(in: home.board, owner: owner) }
        s.observe(home.board, owner: owner)
        #expect(s.step == .stale && s.value(.from).isEmpty && s.letter.reports.isEmpty)
        s.observe(board, owner: owner)
        #expect(s.step == .stale)
    }
    @Test func aSyncReceiptWithoutAnyNewFactsKeepsTheLetterAndAnActualEditStopsIt() throws {
        var h = Household()
        try h.offer()
        let report = try h.bowlCount()
        try h.record(.issue(report, .open, remedy: "One group", amount: h.money(4213)))
        try h.record(.lossValues(report, declared: h.money(21000), replacement: h.money(7000), repair: nil))
        let start = h.board
        var s = LossSession(in: start)
        try s.advance(in: start)
        s.write(.to, "North Carrier")
        s.write(.from, "Rosa Example")
        s.write(.reference, "MOVE-301")
        try s.advance(in: start)
        try s.include(report)
        s.write(.piece, "Ceramic bowls")
        s.write(.detail, "One rim chipped")
        s.write(.money, "42.13")
        try s.advance(in: start)
        try s.advance(in: start)
        s.confirm(.intent, true)
        s.confirm(.privateCopy, true)
        let owner = start.move.householdId
        let before = try s.approved(in: start, owner: owner)
        h.observations = h.observations.map { $0.withRecordedAt($0.occurredAt.addingTimeInterval(200)) }
        #expect(h.board.issues[report]?.recordedAt != nil && start.issues[report]?.recordedAt == nil)
        s.observe(h.board, owner: owner)
        #expect(s.step == .preview && s.consent?.ready == true)
        #expect(try s.approved(in: h.board, owner: owner) == before)
        try h.record(.issue(report, .open, remedy: "One group", amount: h.money(4214)))
        #expect(throws: LossProblem(.stale)) { try s.approved(in: h.board, owner: owner) }
        s.observe(h.board, owner: owner)
        #expect(s.step == .stale && s.letter.lines.isEmpty)
    }

    @Test func aBlankLetterCannotAdoptAnUnrelatedMove() throws {
        var s = LossSession(in: nil, spanish: true)
        #expect(throws: LossProblem(.badService, .service)) { try s.advance(in: nil) }
        s.choose(.other)
        try s.advance(in: nil)
        s.write(.to, "Transportes del Lago")
        s.write(.from, "Rosa Muñoz")
        s.write(.reference, "BE 209")
        try s.advance(in: nil)
        try s.include()
        s.write(.piece, "Jarrón de vidrio")
        s.write(.money, "0.12")
        s.write(.missing, "1")
        try s.advance(in: nil)
        #expect(s.letter.total == 12)
        s.evidence()
        #expect(s.step == .property)
        try s.advance(in: nil)
        #expect(s.consent?.review.text.contains("Jarrón de vidrio") == true)
        s.confirm(.privateCopy, true)
        s.confirm(.intent, true)
        #expect(try s.approved(in: nil, owner: nil).photos.isEmpty)
        let other = Household().board
        #expect(throws: LossProblem(.stale)) { try s.approved(in: other, owner: other.move.householdId) }
        s.back()
        #expect(s.consent == nil)
        s.remove(try #require(s.letter.lines.first?.id))
        #expect(throws: LossProblem(.empty)) { try s.advance(in: nil) }
    }
}
