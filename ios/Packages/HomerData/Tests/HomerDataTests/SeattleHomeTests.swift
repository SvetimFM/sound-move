import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

private let jan = CalendarDate(year: 2028, month: 1, day: 31)
private let feb = CalendarDate(year: 2028, month: 2, day: 29)

private extension SeattleTestMove {
    func homeCommand(on day: CalendarDate = jan) -> CommandContext {
        .init(deviceId: device, hlcGenerator: clock, occurredAt: day.noon())
    }

    func apply(_ change: HomeChange, on day: CalendarDate = jan) throws {
        try store.saveHomeChange(change, context: homeCommand(on: day))
    }

    func settled(_ text: String = "Refrigerator") throws -> UUID {
        try add(text)
        let id = try #require(try board.items.first?.id)
        try act(.stage(.pickup))
        try act(.condition(id, .item, .loaded, detail: nil, capture: nil))
        try act(.stage(.delivery))
        try act(.condition(id, .item, .received, detail: nil, capture: nil))
        try act(.stage(.closed))
        return id
    }

    func snapshot(_ id: UUID) throws -> HomeSnapshot { try #require(try board.homeSnapshot(id)) }

    func addDetails(_ id: UUID) throws -> HomeSnapshot {
        var edit = try HomeCardEdit(snapshot(id))
        edit.fields.room = "Kitchen"
        edit.fields.model = "Sample 112"
        edit.fields.serial = "Hidden serial"
        edit.fields.manufacturer = "Synthetic"
        edit.fields.purchased = jan.shifted(-365)
        edit.fields.warranty = feb
        edit.fields.price = "1,220.18"
        edit.fields.receipt = "Private drawer"
        edit.fields.care = jan
        edit.fields.note = "Private task"
        edit.fields.intervalMonths = 1
        try apply(.edit(edit))
        return try snapshot(id)
    }

    func visit(_ item: UUID, _ amount: String = "129.95", on date: CalendarDate = jan) throws -> HomeWork {
        var edit = try HomeWork(snapshot(item), today: date)
        edit.fields.provider = "Example Repair"
        edit.fields.note = "Replaced pump"
        edit.fields.paid = amount
        edit.fields.receipt = "Invoice 109"
        edit.fields.kind = .repair
        edit.confirmed = true
        return edit
    }
}

@Suite struct SeattleHomeTests {
    @Test func additionDoesNotRewriteTheShipmentAndTransfersOnlyByChoice() throws {
        let h = try SeattleTestMove(HouseholdStore())
        var premature = try HomeAcquisition(h.board)
        premature.line = .init("Washer")
        premature.confirmed = true
        #expect(throws: HomeRecordError.stage) { try h.apply(.acquire(premature)) }
        let fridge = try h.settled()
        let before = try h.board
        var add = HomeAcquisition(before)
        add.line = .init("Washer")
        add.fields.room = "Laundry"
        add.fields.warranty = feb
        add.fields.price = "749.50"
        add.fields.serial = "Secret washer"
        #expect(throws: HomeRecordError.review) { try h.apply(.acquire(add)) }
        add.confirmed = true
        try h.apply(.acquire(add))
        #expect(throws: HomeRecordError.duplicate) { try h.apply(.acquire(add)) }
        let b = try h.board
        #expect(b.additions.count == 1 && b.items.count == 1 && b.items[0].id == fridge)
        let washer = try #require(b.additions.first)
        #expect(washer.homeId == b.move.destinationHomeId && washer.category == .appliance)
        #expect(b.settledRooms(matching: "Laundry").flatMap(\.items) == [washer])
        #expect(b.homeRecords[washer.id]?.value.warrantyEndsOn == feb)
        let digest = HomeOverview(b, today: jan)
        #expect(digest.acquired == 1 && digest.delivered == 1 && digest.total == 2)
        #expect(digest.hasWarrantyDate == 1 && digest.needsWarrantyReview == 1)
        #expect(Reconciliation(b).lines == Reconciliation(before).lines)
        #expect(ScopeInventory(b) == ScopeInventory(before))
        #expect(b.moving == before.moving && b.charges.isEmpty && b.openIncidents.isEmpty)
        #expect(throws: MoveInputError.reference) { try h.act(.condition(washer.id, .item, .received, detail: nil, capture: nil)) }
        var copy = try h.store.reviewNextMove(from: h.moveID)
        #expect(copy.draft.review.lines.count == 2 && copy.draft.chosen.isEmpty)
        #expect(copy.draft.review.lines.first { $0.id == washer.id }?.afterMove == true)
        copy.draft.selected = [washer.id]
        let next = try h.store.openNextMove(copy, origin: MoveAddress.locality(city: "Bellevue", state: "WA"),
            destination: MoveAddress.locality(city: "Kent", state: "WA"), when: nil, context: h.command())
        let second = try #require(try h.store.moveBoard(id: next))
        #expect(second.items.map(\.label) == ["Washer"] && second.items[0].id != washer.id)
        #expect(second.homeHistory.isEmpty && second.additions.isEmpty && Reconciliation(second).received == 0)
        #expect(second.rooms.first?.name == "Laundry")
        var correction = InventoryCorrection(washer)
        correction.label = "Washer and stand"
        try h.store.updateItem(washer, with: correction.review(in: b, context: h.command()))
        let changed = try #require(try h.board.additions.first)
        #expect(changed.label == "Washer and stand")
        let removal = try h.store.reviewRemoval(of: changed)
        #expect(removal.privateDetails == 1)
        try h.store.removeItem(removal, including: [], context: h.command())
        #expect(try h.board.homeHistory.isEmpty && h.board.additions.isEmpty)
        #expect(try h.store.moveBoard(id: next)?.items == second.items)
    }

    @Test func workLogSeparatesZeroUnknownCorrectionsAndReminders() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let fridge = try h.settled()
        let first = try h.addDetails(fridge)
        let old = try h.board
        let oldTask = try #require(old.schedule(today: jan).first { $0.id.hasPrefix("care-") })
        try h.act(.task(oldTask.id, done: true))
        #expect(try h.snapshot(fridge).history.jobs.isEmpty)
        try h.act(.task(oldTask.id, done: false))
        var care = try h.visit(fridge)
        care.care = .repeatInterval
        #expect(care.suggested == feb)
        try h.apply(.service(care))
        #expect(throws: HomeRecordError.stale) { try h.apply(.service(care)) }
        #expect(throws: HomeRecordError.stale) { try h.apply(.erase(first)) }
        let serviced = try h.board
        #expect(serviced.homeRecords[fridge]?.value.careOn == feb)
        #expect(serviced.homeRecords[fridge]?.value.intervalMonths == 1)
        #expect(serviced.homeRecords[fridge]?.value.paid?.amountCents == 122018)
        #expect(serviced.homeHistory[fridge]?.serviceCost == 12995)
        #expect(serviced.schedule(today: jan).first { $0.id.hasPrefix("care-") }?.due == feb)
        #expect(serviced.charges.isEmpty && MoveBalance(serviced).paidCents == 0)
        var repair = try h.visit(fridge, "0")
        repair.fields.kind = .warranty
        try h.apply(.service(repair))
        let unknown = try h.visit(fridge, "")
        try h.apply(.service(unknown))
        let detail = try h.snapshot(fridge)
        let history = detail.history
        #expect(history.jobs.count == 3 && history.costUnknown == 1 && history.serviceCost == 12995)
        let blank = try #require(history.jobs.first { $0.current?.value.paid == nil })
        var change = HomeWork(detail, correcting: blank, today: jan)
        change.fields.paid = "89.01"
        change.confirmed = true
        try h.apply(.service(change))
        let corrected = try h.snapshot(fridge)
        #expect(corrected.history.costUnknown == 0 && corrected.history.serviceCost == 21896 && corrected.history.jobs.count == 3)
        #expect(corrected.history.jobs.first { $0.id == blank.id }?.records.count == 2)
        #expect(throws: HomeRecordError.stale) { try h.apply(.eraseService(detail, job: blank.id)) }
        try h.apply(.eraseService(corrected, job: blank.id))
        let after = try h.snapshot(fridge)
        #expect(after.history.serviceCost == 12995 && after.history.jobs.count == 2)
        #expect(after.history.current?.value.careOn == feb)
        var oneOff = try h.visit(fridge, "0", on: feb)
        oneOff.care = .complete
        try h.apply(.service(oneOff), on: feb)
        let completed = try h.board
        #expect(completed.homeRecords[fridge]?.value.careOn == nil)
        #expect(completed.homeRecords[fridge]?.value.intervalMonths == nil)
        #expect(completed.schedule(today: feb).allSatisfy { !$0.id.hasPrefix("care-") })
        #expect(completed.schedule(today: feb).contains { $0.id.hasPrefix("warranty-") })
    }

    @Test func validationOfServiceDatesAccessAndPrivateReferences() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.settled()
        let prior = try h.addDetails(id)
        var edit = try h.visit(id)
        edit.confirmed = false
        #expect(throws: HomeRecordError.review) { try h.apply(.service(edit)) }
        edit.confirmed = true
        edit.fields.performed = feb
        #expect(throws: HomeRecordError.future) { try h.apply(.service(edit)) }
        edit.fields.performed = jan.shifted(-390)
        #expect(throws: HomeRecordError.purchase) { try h.apply(.service(edit)) }
        edit.fields.performed = .init(year: 2027, month: 2, day: 29)
        #expect(throws: HomeRecordError.invalidDate) { try h.apply(.service(edit)) }
        edit.fields.performed = jan
        edit.care = .newPlan(day: jan, months: nil)
        #expect(throws: HomeRecordError.reminder) { try h.apply(.service(edit)) }
        edit.care = .newPlan(day: feb, months: 0)
        #expect(throws: HomeRecordError.interval) { try h.apply(.service(edit)) }
        edit.care = .unchanged
        edit.fields.receipt = "Card 4242 4242 4242 4242"
        #expect(throws: HomeRecordError.credential) { try h.apply(.service(edit)) }
        edit.fields.receipt = "Door code 6175"
        #expect(throws: MoveInputError.access) { try h.apply(.service(edit)) }
        edit.fields.receipt = ""
        edit.fields.paid = "free"
        #expect(throws: MoveInputError.price) { try h.apply(.service(edit)) }
        edit.fields.paid = "450"
        edit.fields.provider = "contact@example.org"
        #expect(throws: ProspectError.businessOnly) { try h.apply(.service(edit)) }
        var card = HomeCardEdit(prior)
        card.fields.intervalMonths = 121
        #expect(throws: HomeRecordError.interval) { try h.apply(.edit(card)) }
        card.fields.intervalMonths = 2
        card.fields.care = nil
        #expect(throws: HomeRecordError.interval) { try h.apply(.edit(card)) }
        #expect(try h.snapshot(id) == prior)
    }

    @Test func oneRepairOnTwoOfflineDevicesMustNotDoubleChargeOrSilentlyChoose() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.settled()
        let base = try h.addDetails(id)
        let before = try h.board
        var a = try h.visit(id)
        a.care = .repeatInterval
        var b = try h.visit(id, "160")
        b.care = .newPlan(day: feb.shifted(1), months: 3)
        let one = try HomeChange.service(a).entries(on: before, context: h.homeCommand())
        let two = try HomeChange.service(b).entries(on: before, context: h.homeCommand())
        try h.store.append(Array((one + two).reversed()))
        let conflict = try h.snapshot(id)
        #expect(conflict.history.conflict && conflict.history.versions.count == 2)
        #expect(conflict.history.jobs.count == 1 && conflict.history.jobs.first?.versions.count == 2)
        #expect(conflict.history.serviceCost == 0 && conflict.history.costUnknown == 1)
        #expect(try h.board.homeRecords[id] == nil)
        #expect(try NextMoveReview(h.board).lines.isEmpty)
        #expect(throws: HomeRecordError.stale) { try h.apply(.erase(base)) }
        var accept = HomeCardEdit(conflict)
        #expect(throws: HomeRecordError.competing) { try h.apply(.edit(accept)) }
        let first = try #require(conflict.history.versions.first { $0.value.careOn == feb })
        accept.useVersion(first.id)
        accept.reviewedConflicts = true
        try h.apply(.edit(accept))
        let current = try h.snapshot(id)
        let disputed = try #require(current.history.jobs.first)
        var job = HomeWork(current, correcting: disputed, today: jan)
        job.confirmed = true
        #expect(throws: HomeRecordError.job) { try h.apply(.service(job)) }
        let chosen = try #require(disputed.versions.first { $0.value.paid?.amountCents == 12995 })
        job.keep(chosen.id)
        job.confirmed = true
        try h.apply(.service(job))
        let after = try h.snapshot(id)
        #expect(!after.history.unsettled && after.history.current?.value.careOn == feb)
        #expect(after.history.serviceCost == 12995 && after.history.jobs[0].records.count == 3)
        #expect(try NextMoveReview(h.board).lines.count == 1)
        let replica = try HouseholdStore()
        let all = try h.store.pendingEnvelopes()
        try replica.append(Array(all.reversed()))
        try replica.append(all)
        #expect(try replica.moveBoard(id: h.moveID)?.homeSnapshot(id) == after)
    }

    @Test func reopenedDeliveryCanWithdrawAnItemWithoutLosingItsPrivateHistory() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.settled()
        let before = try h.addDetails(id)
        var old = HomeCardEdit(before)
        old.fields.room = "Study"
        try h.act(.stage(.delivery))
        let reopened = try h.board
        #expect(reopened.destinations.contains(.household))
        #expect(reopened.schedule(today: jan).contains { $0.id.hasPrefix("care-") })
        #expect(throws: HomeRecordError.stale) { try h.apply(.edit(old)) }
        let priorToCorrection = try h.snapshot(id)
        try h.act(.condition(id, .item, .missing, detail: nil, capture: nil))
        #expect(throws: HomeRecordError.stale) { try h.apply(.erase(priorToCorrection)) }
        let now = try h.board
        let held = try #require(now.homeSnapshot(id))
        #expect(!held.atHome && now.settledRooms.isEmpty)
        #expect(HomeOverview(now, today: jan).privateReviews.map(\.id) == [id])
        #expect(HomeOverview(now, today: jan).pending.isEmpty)
        #expect(now.schedule(today: jan).allSatisfy { !$0.id.hasPrefix("care-") })
        #expect(throws: HomeRecordError.hidden) { try h.apply(.edit(HomeCardEdit(held))) }
        try h.apply(.erase(held))
        #expect(try h.board.homeHistory.isEmpty && h.board.openIncidents.count == 1)
    }

    @Test func serviceFailureRollsBackDateAdvanceAndErasureSurvivesLateOfflineWork() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("Home.sqlite").path
        let h = try SeattleTestMove(HouseholdStore(path: path))
        let id = try h.settled()
        let prior = try h.addDetails(id)
        let queue = try DatabaseQueue(path: path)
        try queue.write { db in
            try db.execute(sql: """
                CREATE TRIGGER stopBeforeJob BEFORE INSERT ON events WHEN NEW.type = 'move.home_service_recorded'
                BEGIN SELECT RAISE(ABORT, 'full disk'); END;
                """)
        }
        var work = try h.visit(id)
        work.care = .repeatInterval
        #expect(throws: (any Error).self) { try h.apply(.service(work)) }
        #expect(try h.snapshot(id) == prior)
        try queue.write { db in try db.execute(sql: "DROP TRIGGER stopBeforeJob") }
        try h.apply(.service(work))
        let before = try h.board
        let due = try #require(before.schedule(today: jan).first { $0.id.hasPrefix("care-") })
        try h.act(.task(due.id, done: true))
        let snapshot = try h.snapshot(id)
        let stored = try h.store.pendingEnvelopes()
        var late = try h.visit(id)
        late.fields.provider = "Late Company"
        late.care = .complete
        let disconnected = try HomeChange.service(late).entries(on: h.board, context: h.homeCommand())
        let root = try #require(snapshot.history.cards.first?.id)
        try h.apply(.erase(snapshot))
        let erasure = try #require(try h.store.pendingEnvelopes().first { $0.streamId == root })
        let replica = try HouseholdStore()
        try replica.append([erasure])
        try replica.append(Array(stored.reversed()))
        for db in [h.store, replica] {
            try db.append(disconnected)
            try db.append(stored + disconnected)
            let check = try #require(try db.moveBoard(id: h.moveID))
            #expect(check.homeHistory.isEmpty && check.settledRooms.first?.items.first?.id == id)
            #expect(!check.done.contains(due.id))
            #expect(check.observations == before.observations && check.items == before.items)
            let log = try db.allEnvelopes(householdId: h.householdID)
            let json = String(decoding: try HomerJSON.encoder.encode(log), as: UTF8.self)
            for privateValue in ["Hidden serial", "Late Company", "Example Repair", "Sample 112", "Private drawer", "Replaced pump"] {
                #expect(!json.contains(privateValue))
            }
            let pending = Set(try db.pendingEventDeletions().map(\.subjectId))
            #expect(snapshot.history.allIDs.union(disconnected.map(\.streamId)).isSubset(of: pending))
        }
        let reloaded = try HouseholdStore(path: path)
        #expect(try reloaded.moveBoard(id: h.moveID)?.homeHistory.isEmpty == true)
    }

    @Test func newCardCanStartAfterIntentionalErasureWithoutResurrectingTheOldOne() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let id = try h.settled()
        let original = try h.addDetails(id)
        var late = HomeCardEdit(original)
        late.fields.serial = "Offline serial"
        let events = try HomeChange.edit(late).entries(on: h.board, context: h.homeCommand())
        try h.apply(.erase(original))
        var create = try HomeCardEdit(h.snapshot(id))
        create.fields.model = "New Model"
        try h.apply(.edit(create))
        try h.store.append(events)
        let active = try h.snapshot(id)
        #expect(active.history.versions.count == 1 && active.history.current?.value.model == "New Model")
        #expect(active.history.current?.value.serial == nil && active.history.cards.count == 1)
        let work = try h.visit(id)
        try h.apply(.service(work))
        let removal = try h.store.reviewRemoval(of: active.item)
        #expect(removal.privateDetails == 2)
        try h.store.removeItem(removal, including: [], context: h.command())
        #expect(try h.board.homeHistory.isEmpty && h.board.items.isEmpty)
        let log = try h.store.allEnvelopes(householdId: h.householdID)
        #expect(!String(decoding: try HomerJSON.encoder.encode(log), as: UTF8.self).contains("Example Repair"))
    }
}
