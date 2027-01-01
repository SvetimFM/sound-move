import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct SeattlePlannerTests {
    private let device = UUID()
    private let clock = HLCGenerator()
    private func command() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }

    private func bytes() throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        return try Data(
            contentsOf: root.appendingPathComponent(
                "HomerContracts/Tests/HomerContractsTests/Fixtures/SeattlePlanner/seattle.json"))
    }

    @Test func plannerChecksBeforeAllocatingAnyIdentity() throws {
        let start = try String(decoding: bytes(), as: UTF8.self)
        for (before, after) in [
            (#""homer.seattle/3""#, #""homer.seattle/2""#),
            (#""toCity": "Bellevue""#, #""toCity": "Spruce St NW""#),
            (#""fromCity": "Seattle""#, #""fromCity": "Main Way""#),
            (#""vendor": "Sample broker""#, #""vendor": "Sample broker +1 (206) 555-0140""#),
            (#""carrier": "Sample carrier""#, #""carrier": "Sample.example""#),
            (#""identifier": "UTC 42""#, #""identifier": "206 555 0140""#),
            (#""registeredName": "Other company""#, #""registeredName": "Other company hello@example.org""#),
            (#""registration": "UTC 93""#, #""registration": "2065550140""#),
            (#""vendor": "Sample help""#, #""vendor": "Sample help 10 Test Street""#),
            (#""quantity": 6"#, #""quantity": 5"#),
            (
                #""itemId": "79e0c1b9-8c85-4e22-ace8-000000000032""#,
                #""itemId": "a0300000-5254-427a-8230-000000000007""#
            ),
            (#""point": "delivery""#, #""point": "pickup""#),
            (#""present": 3"#, #""present": 5"#),
            (#""damaged": 1"#, #""damaged": 4"#),
            (#""missing": 2"#, #""missing": 0"#),
            (
                #""conditionId": "79e0c1b9-8c85-4e22-ace8-000000000033""#,
                #""conditionId": "79e0c1b9-8c85-4e22-ace8-000000000032""#
            ),
            (#""B003""#, #""B004""#),
            (#""B004""#, #""PIN004""#),
            (#""codes": ["B003", "B004", "B005"]"#, #""codes": ["1","2","3","4","5","6","7"]"#),
            (#""worker_time""#, #""crew_time""#),
            (#""travelHigh": 15"#, #""travelHigh": -1"#),
            (#""increment": 15"#, #""increment": 0"#),
            (#""aligned": false"#, #""aligned": true"#),
            (#""reservationIds": []"#, #""reservationIds": ["79e0c1b9-8c85-4e22-ace8-000000000032"]"#),
            (#""Sample Lift""#, #""Sample Lift +1 206 555 0140""#),
            (#""offerIds": []"#, #""offerIds": ["a0300000-5254-427a-8230-000000000002"]"#),
            (
                #""leadId": "79e0c1b9-8c85-4e22-ace8-000000000035""#,
                #""leadId": "79e0c1b9-8c85-4e22-ace8-000000000032""#
            ),
            (#""followUpOn": "2027-01-04""#, #""followUpOn": "2027-01-01""#),
            (#""kind": "survey""#, #""kind": "called""#),
            ("79e0c1b9-8c85-4e22-ace8-000000000036", "a0300000-5254-427a-8230-000000000001"),
        ] {
            #expect(start.contains(before), "\(before)")
            let input = Data(start.replacingOccurrences(of: before, with: after).utf8)
            #expect(throws: SeattleFileError.self, "\(after)") { try SeattleFile(data: input) }
        }
    }

    @Test func sameCopyTwiceHasNoSharedHouseholdReferencesAndNeedsFreshReview() throws {
        let file = try SeattleFile(data: bytes())
        let preview = SeattlePreview(file)
        #expect(file.version == "3" && file.movingUnits == 8 && file.totalUnits == 9)
        let detail = try #require(preview.belongings.last?.detail)
        #expect(detail.contains("6 pieces") && detail.contains("B003"))
        #expect(preview.records.contains { $0.title.contains("Shortlist") })
        #expect(preview.records.contains { $0.title.contains("Cost option") })
        #expect(
            preview.records.flatMap(\.lines).contains { $0.title.contains("3 of 6") && $0.title.contains("2 missing") })
        let db = try HouseholdStore()
        let start = try Commands.createHousehold(context: command())
        let household = start[0].streamId
        try db.append(start)
        var seen = Set<UUID>()
        for _ in 0..<2 {
            let batch = try file.prepare(in: household, context: command())
            #expect(
                batch.events.allSatisfy { e in
                    e.provenance.contains { $0.extractor.task == "seattle_import" && $0.extractor.taskVersion == "3" }
                })
            try db.saveSeattleImport(batch)
            let board = try #require(try db.moveBoard(id: batch.moveID))
            let ids = Set(board.entries.map(\.streamId) + board.items.map(\.id) + board.boxes.map(\.id))
            #expect(seen.isDisjoint(with: ids))
            seen.formUnion(ids)
            let group = try #require(board.moving.first { $0.quantity == 6 })
            #expect(group.volumeRange.lowCuFt == 30 && group.volumeRange.highCuFt == 108)
            let delivery = try #require(Reconciliation(board).lines.first { $0.id == group.id })
            #expect(delivery.arrivedUnits == 3 && delivery.missingUnits == 2 && delivery.damagedUnits == 1)
            #expect(delivery.uncheckedUnits == 1 && !delivery.received && !delivery.deliveryRecount)
            #expect(!board.settledRooms.flatMap(\.items).contains { $0.id == group.id })
            guard case .match("B003", let hit) = StickerIndex(board).lookup("B-003") else {
                Issue.record("Missing sticker")
                return
            }
            #expect(hit.id.id == group.id)
            let lead = try #require(board.shortlist.first)
            #expect(lead.profile?.role == .labor && lead.latest?.value.kind == .survey)
            #expect(lead.latest?.value.followUpOn?.description == "2027-01-04" && lead.checks.isEmpty)
            let cost = try #require(board.costOptions.first)
            let version = try #require(cost.current)
            #expect(version.value.sheet.offerId == board.selected?.id && version.value.sheet.checked.isEmpty)
            let review = try #require(board.costReviews(now: Date()).first)
            #expect(review.changes.first?.contains("imported") == true && review.subtotal == nil)
            var draft = try cost.edit(board, version: version)
            #expect(throws: CostError.changed) { try board.record(.saveCost(draft), context: command()) }
            draft.recheck(board)
            let subtotal = try CostSubtotal(draft.sheet, board: board)
            #expect(subtotal.cents == 200015...212515 && !subtotal.open.isEmpty)
            let events = String(decoding: try HomerJSON.encoder.encode(batch.events), as: UTF8.self)
            #expect(!events.lowercased().contains("79e0c1b9-8c85-4e22-ace8-"))
        }
        #expect(try db.moves().count == 2)
    }

    @Test func rollbackAfterTheLastContactLeavesNoImportedMove() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        let path = url.appendingPathComponent("import.sqlite").path
        let db = try HouseholdStore(path: path)
        let initial = try Commands.createHousehold(context: command())
        try db.append(initial)
        let batch = try SeattleFile(data: bytes()).prepare(in: initial[0].streamId, context: command())
        let queue = try DatabaseQueue(path: path)
        try queue.write { db in
            try db.execute(
                sql: """
                    CREATE TRIGGER full BEFORE INSERT ON events WHEN NEW.type = 'mover.lead_update'
                    BEGIN SELECT RAISE(ABORT,'out of space'); END;
                    """)
        }
        #expect(throws: (any Error).self) { try db.saveSeattleImport(batch) }
        #expect(try db.moves().isEmpty)
        #expect(try db.homes().isEmpty)
        #expect(try db.pendingEnvelopes().map(\.id) == initial.map(\.id))
        try queue.write { db in try db.execute(sql: "DROP TRIGGER full") }
        try db.saveSeattleImport(batch)
        #expect(try db.moves().count == 1)
    }
}

extension SeattlePlannerTests {
    @Test func importReviewedCountsFindTheOnlyGapAndCorrectItBeforeAnyCartonsExist() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let raw = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-counts.json"))
        let file = try SeattleFile(data: raw)
        let db = try HouseholdStore()
        let created = try Commands.createHousehold(context: command())
        try db.append(created)
        let household = created[0].streamId
        let batch = try file.prepare(in: household, context: command())
        try db.saveSeattleImport(batch)
        let board = try #require(try db.moveBoard(id: batch.moveID))
        let offer = try #require(board.offers.first)
        let reviewed = ScopeReview(board, offer: offer)
        #expect(reviewed.includedLines == 204 && reviewed.unchecked == 0 && reviewed.looseCount == 205)
        #expect(reviewed.plannedBoxes == nil && reviewed.quotedBoxes == nil)
        #expect(board.moving.reduce(0) { $0 + $1.quantity } == 247)
        #expect(reviewed.differences.count == 1 && reviewed.differences.first?.piece.label == "Item 04 · Gold Desk")
        let gap = try #require(reviewed.differences.first)
        #expect(gap.piece.quantity == 2 && gap.quoted == 1)
        var draft = OfferScopeDraft(board, offer: offer)
        #expect(draft.basis == .numbered && draft.inventory.numbered == 0)
        draft.counts[gap.id] = ""
        let row = "2 × Gold Desk"
        var again = try OfferListReview(row, draft: draft)
        #expect(again.summary.changes.count == 1 && again.summary.same.count == 1)
        again.approved = true
        let changes = try again.applying(to: draft, source: row, board: board)
        try db.saveMoveAction(.scope(changes), moveID: batch.moveID, householdID: household,
                              context: command(), custody: command())
        let after = try #require(try db.moveBoard(id: batch.moveID))
        let corrected = ScopeReview(after, offer: offer)
        #expect(corrected.includedLines == 205 && corrected.differences.isEmpty)
        #expect(corrected.plannedBoxes == nil && corrected.quotedBoxes == nil)
        #expect(after.offers == board.offers && after.charges == board.charges && after.items == board.items)
    }

    @Test func browserComparisonUsesActualCarrierChecksAndFullWindowsAcrossImportAndReplay() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let raw = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-bids.json"))
        let file = try SeattleFile(data: raw)
        let db = try HouseholdStore()
        let created = try Commands.createHousehold(context: command())
        try db.append(created)
        let household = created[0].streamId
        let batch = try file.prepare(in: household, context: command())
        try db.saveSeattleImport(batch)
        let board = try #require(try db.moveBoard(id: batch.moveID))
        #expect(board.route == .interstate && board.offers.count == 4)
        let ids = board.offers.map(\.id)
        let chosen = try #require(BidPair.start(board))
        #expect(chosen == BidPair.Selection(ids[0], ids[1]))
        let date = try #require(ISO8601DateFormatter().date(from: "2027-02-19T00:00:00Z"))
        let pair = try #require(BidPair(board, chosen, now: date))
        let later = HandoffCheck(board: board, offer: board.offers[3], now: date)
        let alert = try #require(later.alerts.first)
        let source = try #require(alert.evidence(in: board, now: date))
        #expect(alert.offerID == ids[1] && alert.contextID == ids[3] && alert.subject == .carrier)
        #expect(source.record == board.carrierChecks[ids[1]])
        #expect(source.record?.fromGuide == true && source.record?.value.inquiry?.callback == .denied)
        #expect(source.registry == "FMCSA" && alert.name == "Fictional Ferry")
        #expect(alert.contextLabel(in: board) == "From offer #4")
        #expect(board.prompts(now: date).allSatisfy { $0.companyAlert == nil })
        #expect(pair.disputed && pair.next.first?.source == ids[1])
        #expect(pair.next.first?.detail.contains("Fictional Ferry") == true)
        #expect(pair.next.first?.detail.contains("payee") == true && pair.next.count == 3)
        #expect(pair.b.handoff.parties.first?.label.contains("imported") == true)
        #expect(pair.b.access.count == 1 && pair.a.access.isEmpty)
        #expect(pair.difference.reverses && pair.difference.quoted == -57000)
        #expect(pair.difference.known == 8000...53000)
        #expect(pair.providers.groups.count == 2 && pair.providers.repeated == 1)
        #expect(pair.providers.omission(ids[3]) == .proposed)
        #expect(pair.providers.common(ids[1],ids[2]) == .carrier)
        #expect(pair.providers.common(ids[1],ids[3]) == .revision)
        #expect(pair.lines.count == 4 && pair.b.scope.differences.count == 3)
        #expect(pair.a.scope.plannedBoxes == 40 && pair.b.scope.plannedBoxes == 50)
        #expect(pair.b.questions.count == 3 && pair.b.draft.contains("$650.00"))
        #expect(!pair.b.draft.contains("Fictional") && !pair.b.draft.contains("Sample note"))
        #expect(pair.b.counts == "0 of 4 match · 1 omitted · 1 short · 1 above list · 1 unchecked")
        #expect(pair.b.serviceStatus == "1 excluded · 1 unpriced or unclear")
        let preview = try #require(BidPreview(board,selection:chosen,id:ids[1],now:date))
        let second = try HouseholdStore()
        try second.append(created)
        try second.append(Array(batch.events.reversed()))
        let replayed = try #require(try second.moveBoard(id: batch.moveID))
        let following = try #require(BidPair(replayed,chosen,now:date))
        #expect(following.difference == pair.difference && following.next == pair.next)
        #expect(preview.current(replayed,selection:chosen,now:date))
        #expect(replayed.selected?.id == ids[0] && replayed.charges.isEmpty)
        let other = try #require(BidPair(replayed,.init(ids[0],ids[2]),now:date))
        #expect(other.next.first?.label == "Possibly related · #2" && other.b.handoff.concerns.isEmpty)
        let replacement = try #require(BidPair(replayed,.init(ids[0],ids[3]),now:date))
        #expect(replacement.next.first?.label == "Earlier · #2")
        var revised = OfferScopeDraft(board,offer:pair.b.offer)
        let index = try #require(revised.answers.firstIndex { $0.id == .shuttle })
        revised.answers[index].treatment = .included
        try db.saveMoveAction(.scope(revised), moveID: batch.moveID, householdID: household,
                              context: command(), custody: command())
        let changed = try #require(try db.moveBoard(id: batch.moveID))
        #expect(!preview.current(changed,selection:chosen,now:date))
        let updated = try #require(BidPair(changed,chosen,now:date))
        #expect(!updated.difference.reverses && updated.difference.known == (-57000)...(-57000))
        #expect(updated.disputed && updated.next.first?.source == ids[1])
        #expect(changed.selected == board.selected && changed.offers == board.offers && changed.charges.isEmpty)
    }

    @Test func importingTwoNearestQuarterRowsKeepsRatesButRequiresAnotherReview() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let raw = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-hourly.json"))
        let file = try SeattleFile(data: raw)
        let malformed = String(decoding: raw, as: UTF8.self).replacingOccurrences(
            of: #""increment": 15"#, with: #""increment": 10"#)
        #expect(throws: SeattleFileError.self) { try SeattleFile(data: Data(malformed.utf8)) }
        let db = try HouseholdStore()
        let created = try Commands.createHousehold(context: command())
        try db.append(created)
        let batch = try file.prepare(in: created[0].streamId, context: command())
        try db.saveSeattleImport(batch)
        let board = try #require(try db.moveBoard(id: batch.moveID))
        let option = try #require(board.costOptions.first { $0.title == "Rental with help" })
        let version = try #require(option.current)
        let sheet = version.value.sheet
        #expect(sheet.checked.isEmpty && !sheet.aligned)
        #expect(sheet.lines.count == 6)
        let lines = sheet.lines.filter { $0.basis.isTime }
        #expect(lines.map(\.basis) == [.workerQuarter, .crewQuarter])
        #expect(lines.map(\.minimum) == [65, 60])
        let charges = try lines.map { try CostLineInput($0).calculate() }
        #expect(charges.map(\.line) == lines)
        #expect(charges.map(\.cents) == [11996...11997, 18000...18000])
        var draft = try option.edit(board, version: version)
        #expect(throws: CostError.changed) { try board.record(.saveCost(draft), context: command()) }
        draft.recheck(board)
        #expect(try CostSubtotal(draft.sheet, board: board).cents == 63736...98535)
        let start = try CrewStamp.capture(.work, now: Date(timeIntervalSince1970: 1_796_000_000), zone: .gmt)
        let log = try CrewShift.start(start, part: .pickup)
        #expect(board.crewRates(for: log).isEmpty)
        func save(_ action: MoveAction) throws {
            try db.saveMoveAction(
                action, moveID: batch.moveID, householdID: created[0].streamId, context: command(), custody: command())
        }
        try save(.saveCost(draft))
        try save(.crew(.start(start, part: .pickup)))
        let refreshed = try #require(try db.moveBoard(id: batch.moveID))
        let source = try #require(refreshed.crewRates(for: log).first)
        #expect(source.rate.amountCents == 5537)
        let snapshot = try #require(refreshed.crewLogs.first)
        var form = source.draft(for: log)
        #expect(form.workers == "" && form.outside == "")
        form.outside = "0"
        form.workers = "3"
        let pending = try CrewCommand.reuse(snapshot, rate: source, terms: form.terms(), checked: true)
        let active = try #require(refreshed.costOptions.first { $0.id == option.id })
        try save(.eraseCost(active))
        #expect(throws: CrewError.changedRate) { try save(.crew(pending)) }
        let stopped = try #require(try db.moveBoard(id: batch.moveID))
        #expect(stopped.crewLogs.first?.current?.value.shift.bill == .blank)
        #expect(stopped.charges == board.charges)
    }

    private func plannerFile() throws -> SeattleFile {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let bytes = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-planner.json"))
        return try SeattleFile(data: bytes)
    }

    private func checkFamily(_ db: HouseholdStore, id: UUID) throws {
        let b = try #require(try db.moveBoard(id: id))
        let offer = try #require(b.selected)
        let chair = try #require(b.moving.first { $0.quantity == 6 })
        #expect(chair.volumeRange.lowCuFt == 31.74 && chair.volumeRange.highCuFt == 43.02)
        #expect(chair.weightRange.lowLb == 85.74 && chair.weightRange.highLb == 99.30)
        #expect(chair.dimensionRange?.highIn == 42)
        let scope = ScopeReview(b, offer: offer)
        #expect(scope.differences.first?.piece.id == chair.id && scope.differences.first?.quoted == 4)
        let inventory = Reconciliation(b)
        let line = try #require(inventory.lines.first { $0.id == chair.id })
        #expect(line.pickupUnits == 5 && line.arrivedUnits == 3 && line.missingUnits == 2)
        #expect(line.damagedUnits == 1 && line.uncheckedUnits == 1 && !line.received)
        let report = try #require(line.issue)
        #expect(b.issues[report.id]?.value.amount?.amountCents == 38433)
        #expect(b.lossValues[report.id]?.value.replacementCost?.amountCents == 29922)
        #expect(b.lossValues[report.id]?.value.repairEstimate?.amountCents == 8511)
        #expect(inventory.boxCount.total == 1 && inventory.boxCount.received == 1)
        let stickers = StickerIndex(b)
        guard case .match("B003", let group) = stickers.lookup("B-003"),
            case .match("B03", let carton) = stickers.lookup("B-03")
        else {
            Issue.record("Distinct leading zeroes must survive rekey and replay")
            return
        }
        #expect(group.id.id == chair.id && carton.id.id == b.boxes.first?.id)
        #expect(b.shortlist.count == 2)
        let lead = try #require(b.prospects(for: offer).first)
        #expect(lead.profile?.tradeName == "Example North Moving")
        #expect(lead.offerIDs == [offer.id] && lead.updates.count == 2 && lead.currentUpdates.count == 1)
        #expect(lead.latest?.value.surveyOn?.description == "2028-02-10")
        #expect(lead.latest?.value.followUpOn?.description == "2028-02-12")
        #expect(lead.checks.isEmpty)
        #expect(b.outreachConcerns(lead, now: Date()).count == 2)
        let helper = try #require(b.shortlist.first { $0.profile?.role == .labor })
        #expect(b.outreachConcerns(helper, now: Date()).isEmpty)
        #expect(b.checks[offer.id]?.value.inquiry?.callback == .denied)
        let custody = HandoffCheck(board: b, offer: offer, now: offer.occurredAt)
        let priority = try #require(b.prompts(now: Date()).compactMap(\.companyAlert).first)
        #expect(priority == custody.alerts.first && priority.subject == .company)
        let note = try #require(priority.evidence(in: b, now: Date()))
        #expect(note.record?.fromGuide == true && note.record?.id == b.checks[offer.id]?.id)
        #expect(note.registry == "Washington UTC" && note.offer.id == offer.id)
        #expect(custody.concerns.count == 2)
        #expect(custody.concerns.contains { $0.contains("phone differs") })
        #expect(custody.concerns.contains { $0.contains("office") })
        #expect(custody.gaps.contains { $0.contains("imported") })
        let extra = try #require(b.charges.first { $0.value.kind == .extraRequested })
        let comparison = try db.compareShipment(moveID: id, chargeID: extra.id)
        #expect(comparison.change == "+9.55 ft³")
        #expect(b.costOptions.count == 2)
        #expect(b.costReviews(now: Date()).allSatisfy { $0.subtotal == nil })
        for option in b.costOptions {
            let version = try #require(option.current)
            let sheet = version.value.sheet
            #expect(sheet.checked.isEmpty && !sheet.aligned)
            var draft = try option.edit(b, version: version)
            #expect(throws: CostError.changed) { try b.record(.saveCost(draft), context: command()) }
            draft.recheck(b)
            let subtotal = try CostSubtotal(draft.sheet, board: b)
            if option.title == "Rental with help" {
                #expect(sheet.lines.count == 6 && sheet.reservationIds.isEmpty && sheet.offerId == nil)
                #expect(subtotal.cents == 75134...125012 && subtotal.linkedPayments == nil)
            } else {
                #expect(option.title == "Quoted move" && sheet.offerId == offer.id)
                #expect(sheet.reservationIds == b.reservations.map(\.id))
                #expect(subtotal.cents == 205401...207127 && subtotal.linkedPayments == 22855)
                #expect(!subtotal.open.isEmpty)
            }
        }
    }

    @Test func localResolutionSurvivesRestartWithoutSilencingALateCallOnTheOtherDevice() throws {
        let file = try plannerFile()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("checks.sqlite").path
        let initial = try Commands.createHousehold(context: command())
        let household = initial[0].streamId
        let first = try file.prepare(in: household, context: command())
        let sibling = try file.prepare(in: household, context: command())
        let peer = try HouseholdStore()
        try peer.append(initial)
        try peer.saveSeattleImport(first)
        func board(_ db: HouseholdStore) throws -> MoveBoard {
            try #require(try db.moveBoard(id: first.moveID))
        }
        let original = try board(peer)
        let selected = try #require(original.selected)
        let id = selected.id
        let note = try #require(original.checks[id])
        let lead = try #require(original.prospects(for: selected).first)
        let prepared = EstimateRequest(original, lead: lead, include: [.cities])
        let stale = InquirySnapshot(board: original, id: id, subject: .company)
        func resolve(_ snapshot: InquirySnapshot) -> MoveAction {
            .check(
                id, .matched, name: "Example North Moving", number: "HG00061",
                inquiry: .init(authority: .carrierActive, phone: .same, callback: .confirmed),
                snapshot: snapshot, resolve: true)
        }
        func save(_ db: HouseholdStore, _ action: MoveAction) throws {
            try db.saveMoveAction(
                action, moveID: first.moveID, householdID: household, context: command(), custody: command())
        }
        let late = try original.record(
            .check(
                id, .discrepancy, name: nil, number: nil,
                inquiry: .init(authority: .restricted, phone: .unknown, callback: .unanswered)),
            context: .init(deviceId: UUID(), hlcGenerator: HLCGenerator()))
        try peer.append([late])
        #expect(throws: MoveInputError.reference) { try save(peer, resolve(stale)) }
        #expect(try !prepared.isCurrent(board(peer)))
        do {
            let db = try HouseholdStore(path: path)
            try db.append(initial)
            try db.saveSeattleImport(first)
            try db.saveSeattleImport(sibling)
            try save(db, resolve(stale))
        }
        let db = try HouseholdStore(path: path)
        let restored = try board(db)
        let fix = try #require(restored.checks[id])
        #expect(fix.value.resolvedCheckIds == [note.id])
        #expect(!fix.fromGuide && restored.outreachConcerns(lead, now: Date()).isEmpty)
        #expect(!prepared.isCurrent(restored))
        let sent = try #require(restored.entries.first { $0.streamId == fix.id })
        try db.append([late])
        try peer.append([sent])
        for replica in [db, peer] {
            let result = try board(replica)
            let warnings = result.outreachConcerns(lead, now: Date())
            #expect(warnings.count == 1 && warnings.first?.contains("restricted") == true)
        }
        try save(db, .delete(fix.id))
        try db.append([sent])
        #expect(try board(db).outreachConcerns(lead, now: Date()).count == 3)
        try checkFamily(db, id: sibling.moveID)
    }

    @Test func ordinaryBrowserFormsSurviveReverseReplayFreshIdentitiesAndRelaunch() throws {
        let file = try plannerFile()
        #expect(file.route == .washington && file.movingUnits == 7)
        let initial = try Commands.createHousehold(context: command())
        let household = initial[0].streamId
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("planner.sqlite").path
        let a = try file.prepare(in: household, context: command())
        let b = try file.prepare(in: household, context: command())
        let both = a.events + b.events
        #expect(Set(both.map(\.id)).count == both.count)
        let wire = String(decoding: try HomerJSON.encoder.encode(both), as: UTF8.self).lowercased()
        #expect(!wire.contains("a045af15-e80d-41f0-ab85-"))
        #expect(!wire.contains("555-0133") && !wire.contains("555-0144"))
        do {
            let first = try HouseholdStore(path: path)
            try first.append(initial)
            try first.saveSeattleImport(a)
            try first.saveSeattleImport(a)
            try first.saveSeattleImport(b)
            #expect(try first.moves().count == 2)
        }
        let live = try HouseholdStore(path: path)
        let peer = try HouseholdStore()
        try peer.append(initial)
        try peer.append(Array(both.reversed()))
        try peer.append(both)
        for db in [live, peer] {
            try checkFamily(db, id: a.moveID)
            try checkFamily(db, id: b.moveID)
        }

        let old = try #require(try live.moveBoard(id: a.moveID))
        let selected = try #require(old.selected)
        let company = try #require(old.prospects(for: selected).first)
        let item = try #require(old.moving.first { $0.quantity == 6 })
        let option = try #require(old.costOptions.first { $0.title == "Rental with help" })
        for action: MoveAction in [.prospect(.erase(LeadSnapshot(old, company))), .eraseCost(option)] {
            try live.saveMoveAction(
                action, moveID: a.moveID, householdID: household, context: command(), custody: command())
        }
        try live.removeItem(live.reviewRemoval(of: item), including: [], context: command())
        let deletions = try live.pendingEnvelopes().filter {
            if case .subjectDeleted = $0.event { return true }
            return false
        }
        #expect(deletions.count >= 3)
        try peer.append(Array(deletions.reversed()))
        for db in [live, peer] {
            try db.append(both)
            let erased = try #require(try db.moveBoard(id: a.moveID))
            #expect(erased.shortlist.count == 1 && erased.shortlist.first?.profile?.role == .labor)
            #expect(erased.costOptions.count == 1 && erased.costOptions.first?.title == "Quoted move")
            #expect(erased.offers.count == 1 && erased.charges.count == 2 && erased.lossValues.isEmpty)
            #expect(erased.moving.isEmpty && Reconciliation(erased).boxCount.received == 1)
            try checkFamily(db, id: b.moveID)
        }
    }
}

extension SeattlePlannerTests {
    @Test func carrierTranscriptionPersistsOnlyAsComparisonThroughRestartAndReorder() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let raw = try Data(contentsOf: root.appendingPathComponent("schemas/vectors/seattle-bids.json"))
        let created = try Commands.createHousehold(context: command())
        let household = created[0].streamId
        let batch = try SeattleFile(data: raw).prepare(in: household, context: command())
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("party.sqlite").path
        func board(_ db: HouseholdStore) throws -> MoveBoard {
            try #require(try db.moveBoard(id: batch.moveID))
        }
        func save(_ db: HouseholdStore, _ action: MoveAction) throws {
            try db.saveMoveAction(
                action, moveID: batch.moveID, householdID: household, context: command(), custody: command())
        }
        let confirmed: UUID
        let denied: UUID
        let earlier: UUID
        do {
            let db = try HouseholdStore(path: path)
            try db.append(created)
            try db.saveSeattleImport(batch)
            let b = try board(db)
            let carrier = b.offers[1]
            earlier = carrier.id
            let old = try #require(b.carrierChecks[earlier])
            denied = old.id
            #expect(old.fromGuide && old.value.carrierNumberMatched == nil)
            #expect(old.value.inquiry?.callback == .denied)
            var draft = CompanyCheckDraft(b, offer: carrier, subject: .carrier)
            draft.name = "Fictional Ferry"
            draft.number = "USDOT 0000004"
            draft.carrierPaper = "US DOT #0000004"
            draft.offeredPhone = "206-555-0133"
            draft.officialPhone = "+1 (206) 555-0133"
            draft.result = .matched
            draft.authority = .carrierActive
            draft.callback = .confirmed
            draft.resolve = true
            let broken = MoveAction.check(
                earlier, .matched, name: draft.name, number: draft.number, subject: .carrier, inquiry: draft.inquiry,
                snapshot: draft.snapshot, resolve: true, carrierPaper: "USDOT 000004")
            #expect(throws: MoveInputError.registration) { try save(db, broken) }
            let afterError = try board(db)
            #expect(afterError.entries.count == b.entries.count && afterError.carrierChecks[earlier] == old)
            try save(db, draft.action())
            let fresh = try board(db)
            let saved = try #require(fresh.carrierChecks[earlier])
            confirmed = saved.id
            #expect(saved.value.resolvedCheckIds == [denied])
            #expect(saved.value.carrierNumberMatched == true && !saved.fromGuide)
        }
        let db = try HouseholdStore(path: path)
        let restored = try board(db)
        let correction = try #require(restored.entries.first { $0.streamId == confirmed })
        let encoded = try JSONEncoder().encode(correction)
        for extra in ["US DOT #0000004", "206-555-0133", "(206)", "carrierPaper"] {
            #expect(!String(decoding: encoded, as: UTF8.self).contains(extra))
        }
        let second = try HouseholdStore()
        try second.append(created)
        try second.append([correction] + Array(batch.events.reversed()))
        for store in [db, second] {
            let r = try board(store)
            #expect(r.carrierChecks[earlier]?.id == confirmed)
            #expect(r.carrierChecks[earlier]?.value.carrierNumberMatched == true)
            #expect(r.selected?.id == r.offers[0].id && r.charges.isEmpty)
            #expect(HandoffCheck(board: r, offer: r.offers[3], now: Date()).alerts.isEmpty)
            #expect(r.checks[earlier]?.fromGuide == true)
            try save(store, .delete(confirmed))
            let after = try board(store)
            let alerts = HandoffCheck(board: after, offer: after.offers[3], now: Date()).alerts
            #expect(alerts.first?.checkID == denied && alerts.first?.subject == .carrier)
        }
    }
}
