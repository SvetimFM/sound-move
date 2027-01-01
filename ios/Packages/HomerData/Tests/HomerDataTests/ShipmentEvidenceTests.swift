import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

@Suite struct ShipmentEvidenceTests {
    private func newMove() throws -> SeattleTestMove { try .init(HouseholdStore()) }

    @discardableResult private func add(
        _ h: SeattleTestMove, volume: Bool, weight: Bool, count: Int = 3, about: Bool = true
    ) throws -> UUID {
        let group = try ItemCommands.confirmItem(
            householdId: h.householdID, homeId: h.board.move.originHomeId, roomId: h.roomID,
            label: "Private silk", category: .clothing, quantity: count, quantityIsEstimate: about,
            volume: volume
                ? .init(lowCuFt: 0.29, highCuFt: 1.39, confidence: 0.85, method: "survey")
                : .init(lowCuFt: 0, highCuFt: 0, confidence: nil, method: "unmeasured_group"),
            weight: weight
                ? .init(lowLb: 8.29, highLb: 13.23, confidence: 0.61, method: "survey")
                : .init(lowLb: 0, highLb: 0, confidence: nil, method: "unmeasured_group"),
            dimensionRange: nil, fragile: false, disassemblyNotes: "Keep private note", modelProvenance: [],
            proposalId: UUID(), context: h.command())
        try h.store.append([group.envelope])
        return group.itemId
    }

    @Test func theSameTotalsSurviveTwoDatabaseBatchesAndAnUnorderedReplay() throws {
        let h = try newMove()
        let home = try h.board.move.originHomeId
        let contents = try (1...401).map { number in
            try ItemCommands.confirmItem(
                householdId: h.householdID, homeId: home, roomId: h.roomID, label: "Private group \(number)",
                category: .clothing, quantity: 3, quantityIsEstimate: false,
                volume: .init(lowCuFt: 0.29, highCuFt: 1.39, confidence: 0.85, method: "survey"),
                weight: .init(lowLb: 8.29, highLb: 13.23, confidence: number == 397 ? nil : 0.61, method: "survey"),
                dimensionRange: nil, fragile: false, disassemblyNotes: nil, modelProvenance: [],
                proposalId: UUID(), context: h.command()
            ).envelope
        }
        try h.store.append(contents)
        _ = try h.estimate()
        try h.addVolume("Late", 85, 85)
        let bill = try h.demand()
        let review = try h.comparison(bill)
        let history = try #require(review.history)
        #expect(history.earlier.lines == 401 && history.later.lines == 402)
        #expect(history.earlier.volume.range == "116.29–557.39 ft³")
        #expect(history.earlier.weight.range == "3,324.29–5,305.23 lb")
        #expect(history.earlier.volume.confidence == 0.85)
        #expect(history.earlier.weight.confidence == nil && review.before?.confidence == nil)
        #expect(history.later.volume.range == "201.29–642.39 ft³")
        #expect(history.later.weight.range == "3,334.29–5,355.23 lb")
        #expect(history.included.lines == 1 && history.firstListed == 1)
        #expect(history.changedCounts == 0 && history.changedSizing == 0)
        let message = try h.store.shipmentDraft(review, includeRanges: true)
        #expect(!message.contains("Private") && !message.contains("Late"))
        #expect(message.contains("85 ft³") && message.contains("201.29–642.39 ft³"))
        let other = try HouseholdStore()
        let events = try h.store.pendingEnvelopes()
        try other.append(Array(events.reversed()))
        let after = try other.compareShipment(moveID: h.moveID, chargeID: bill)
        #expect(after.sameEvidence(as: review))
        #expect(try other.shipmentDraft(review, includeRanges: true) == message)
    }

    @Test func aReportedDateIsSeparateFromTheSavedOrderOfTheRecords() throws {
        let h = try newMove()
        try h.addVolume("Early", 10, 20)
        let agreement = try h.estimate()
        try h.addVolume("Second", 2, 3)
        let board = try h.board
        let terms = try #require(board.selected)
        let charge = MoveAction.money(
            .extraRequested, .init(amountCents: 2500, currency: "USD"),
            reason: "Asked earlier", link: .specified(agreement))
        let earlier = CommandContext(
            deviceId: h.device, hlcGenerator: h.clock,
            occurredAt: terms.occurredAt.addingTimeInterval(-86400))
        let demand = try board.batch(charge, context: earlier, custody: h.command())
        try h.store.append(demand)
        let request = try #require(demand.first)
        let report = try h.comparison(request.streamId)
        #expect(report.timing?.contains("dated after the request") == true)
        #expect(report.history?.firstListed == 1 && report.history?.later.volume.range == "12–23 ft³")
        let text = try h.store.shipmentDraft(report, includeRanges: true)
        #expect(text.contains("when I recorded") && !text.contains("when I signed"))
        let olderClock = CommandContext(
            deviceId: UUID(), hlc: HLC(millis: 1, counter: 1),
            occurredAt: terms.occurredAt.addingTimeInterval(86400))
        let late = try board.batch(charge, context: olderClock, custody: h.command())
        try h.store.append(late)
        let later = try #require(late.first)
        let reversed = try h.comparison(later.streamId)
        #expect(reversed.timing == nil && reversed.history == nil)
        #expect(reversed.unavailable?.contains("doesn’t establish") == true)
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(reversed, includeRanges: true) }
        let estimate = try h.act(.offer(terms.value.terms, kind: .estimate, baseline: nil, document: nil))
        let linked = try h.act(
            .money(
                .extraRequested, .init(amountCents: 100, currency: "USD"),
                reason: "Linked estimate", link: .specified(estimate)))
        let pair = try h.comparison(linked)
        #expect(pair.timing?.contains("estimate") == true)
        #expect(try h.store.shipmentDraft(pair, includeRanges: false).contains("estimate I have on file"))
        let proposed = try h.act(.offer(terms.value.terms, kind: .proposed, baseline: nil, document: nil))
        #expect(throws: MoveInputError.reference) {
            try h.act(
                .money(
                    .extraRequested, .init(amountCents: 123, currency: "USD"),
                    reason: "Unconfirmed change", link: .specified(proposed)))
        }
    }

    @Test func anHonestSingleUnitSurvivesEvenWhenTheOtherUnitIsMissing() throws {
        for volume in [true, false] {
            let h = try newMove()
            let item = try add(h, volume: volume, weight: !volume)
            let offer = try h.estimate()
            let bill = try h.demand()
            let move = try h.board
            let review = try h.comparison(bill)
            let timeline = try #require(review.history)
            #expect(review.offer?.id == offer && review.change == "+460 ft³")
            #expect(timeline.sharedUnits == [volume ? .volume : .weight])
            #expect(review.before == nil && review.after == nil)
            #expect(review.quantityEdits == 0 && timeline.revisions.isEmpty)
            #expect(timeline.earlier.lines == 1 && timeline.later.lines == 1)
            #expect(timeline.earlier.approximate == 1 && timeline.earlier.undecided == 1)
            #expect(timeline.earlier.description.contains("1 estimated count"))
            #expect(timeline.earlier.description.contains("1 still undecided"))
            let known = volume ? timeline.earlier.volume : timeline.earlier.weight
            let unknown = volume ? timeline.earlier.weight : timeline.earlier.volume
            let expected = volume ? "0.29–1.39 ft³" : "8.29–13.23 lb"
            #expect(known.range == expected && known.recorded == 1 && known.missing == 0)
            #expect(known.confidence == (volume ? 0.85 : 0.61))
            #expect(known.detail.contains(volume ? "85%" : "61%"))
            #expect(unknown.range == nil && unknown.confidence == nil && unknown.recorded == 0)
            #expect(unknown.detail.contains("Missing for 1 of 1 line"))
            #expect(EquipmentSizing(move).band == nil)
            #expect(EquipmentSizing(move).suggestions.allSatisfy { $0.units == nil })
            let short = try h.store.shipmentDraft(review, includeRanges: false)
            let full = try h.store.shipmentDraft(review, includeRanges: true)
            #expect(!short.contains(expected) && !short.contains("counts were"))
            #expect(full.contains(expected) && full.contains("counts were estimates"))
            #expect(full.contains("still deciding") && full.contains("rough inventory"))
            #expect(!(volume ? full.contains("13.23 lb") : full.contains("1.39 ft³")))
            for text in [short, full] {
                for secret in [
                    "Private silk", "private note", "Kitchen", "Example carrier", item.uuidString, "123 Example",
                ] {
                    #expect(!text.contains(secret))
                }
                #expect(text.contains("$2,400.00") && text.contains("+460 ft³"))
                #expect(text.contains("does not authorize") && text.contains("payments credited"))
            }
            let peer = try HouseholdStore()
            let events = try h.store.pendingEnvelopes()
            try peer.append(Array(events.reversed()))
            try peer.append(events)
            let synced = try peer.compareShipment(moveID: h.moveID, chargeID: bill)
            #expect(synced.sameEvidence(as: review))
            #expect(try peer.shipmentDraft(synced, includeRanges: true) == full)
        }
    }

    @Test func aMissingWeightAtOnePointCannotTurnThePartialSumIntoTheTotal() throws {
        let h = try newMove()
        try h.addVolume("Confidential", 2, 5)
        _ = try h.estimate()
        try add(h, volume: true, weight: false)
        let charge = try h.demand()
        let report = try h.comparison(charge)
        let history = try #require(report.history)
        #expect(history.sharedUnits == [.volume])
        #expect(history.earlier.weight.range == "10–50 lb")
        #expect(history.later.weight.range == nil)
        #expect(history.later.weight.recorded == 1 && history.later.weight.missing == 1)
        #expect(history.later.volume.range == "2.29–6.39 ft³")
        #expect(history.later.volume.confidence == 0.5)
        #expect(history.included.volume.range == "0.29–1.39 ft³")
        #expect(history.firstListed == 1 && history.reclassified == 0)
        #expect(history.draftLabel == "Include volume estimates only")
        let message = try h.store.shipmentDraft(report, includeRanges: true)
        #expect(!message.contains("10–50 lb") && message.contains("Newly included lines"))
        #expect(message.contains("2.29–6.39 ft³") && !message.contains("Confidential"))
        try add(h, volume: false, weight: true)
        let latest = try h.comparison(charge)
        #expect(latest.history == history)
        #expect(!latest.sameEvidence(as: report))
        #expect(try report.requestText(h.board, includeRanges: true).isEmpty)
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(report, includeRanges: true) }
    }

    @Test func noCommonTotalMeansNoOptionToIncludeAOneSidedRange() throws {
        let h = try newMove()
        let early = try add(h, volume: true, weight: false)
        _ = try h.estimate()
        try h.store.append([
            ItemCommands.setDisposition(
                householdId: h.householdID, itemId: early, disposition: .sell, context: h.command())
        ])
        try add(h, volume: false, weight: true)
        let charge = try h.demand()
        let report = try h.comparison(charge)
        let history = try #require(report.history)
        #expect(history.earlier.volume.range != nil && history.later.weight.range != nil)
        #expect(history.sharedUnits.isEmpty && history.draft.isEmpty && history.draftLabel == nil)
        #expect(history.setAside.lines == 1 && history.included.lines == 1)
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(report, includeRanges: true) }
        #expect(
            try report.requestText(h.board, includeRanges: true) == report.requestText(h.board, includeRanges: false))
        #expect(try !h.store.shipmentDraft(report, includeRanges: false).contains("13.23"))
    }

    @Test func compareQuantitySizeAndDispositionEditsSeparatelyFromNewLines() throws {
        let h = try newMove()
        let counted = try h.addVolume("Counted", 3, 4)
        let sized = try h.addVolume("Sized", 1, 2)
        let donated = try h.addVolume("Not moving", 11, 20)
        let returning = try h.addVolume("Returning", 8, 12)
        func classify(_ id: UUID, _ choice: ItemDisposition) throws {
            try h.store.append([
                ItemCommands.setDisposition(
                    householdId: h.householdID, itemId: id, disposition: choice, context: h.command())
            ])
        }
        try classify(returning, .sell)
        _ = try h.estimate()
        try classify(returning, .move)
        try classify(donated, .donate)
        try h.addVolume("New", 2, 3)
        for id in [counted, sized] {
            var change = InventoryCorrection(try #require(try h.store.item(id: id)))
            if id == counted { change.quantity = 2 }
            change.basis = .totals
            change.smallVolume = "3"
            change.largeVolume = "5"
            change.lowWeight = "20"
            change.highWeight = "30"
            try h.store.append(change.review(in: h.board, context: h.command()))
        }
        let charge = try h.demand()
        let review = try h.comparison(charge)
        let timeline = try #require(review.history)
        #expect(timeline.firstListed == 1 && timeline.reclassified == 1)
        #expect(timeline.changedCounts == 1 && timeline.changedSizing == 1 && review.quantityEdits == 1)
        #expect(timeline.included.lines == 2 && timeline.setAside.lines == 1)
        #expect(timeline.revisions.count == 4)
        #expect(review.additions?.volume.lowCuFt == 10 && review.setAside?.volume.lowCuFt == 11)
        #expect(timeline.later.volume.range == "16–25 ft³")
        #expect(timeline.later.volume.confidence == nil && timeline.earlier.volume.confidence == 0.5)
        let draft = try h.store.shipmentDraft(review, includeRanges: true)
        #expect(draft.contains("distinguish corrections") && draft.contains("already listed"))
        #expect(draft.contains("set aside") && !draft.contains("Returning"))
    }
}

extension ShipmentEvidenceTests {
    @Test func simultaneousCorrectionsWithdrawalsAndRetriesUseOnlyTheirOriginalSource() throws {
        let h = try newMove()
        try h.addVolume("Curtain", 0.29, 2)
        let terms = try h.estimate()
        try h.act(.money(.payment, .init(amountCents: 38_000, currency: "USD"), reason: "Deposit"))
        let id = try h.demand()
        let original = try h.comparison(id)
        let basis = try #require(try ShipmentEntry(h.board, entry: terms))
        let correction = try basis.edit(volume: "1240", weight: "4000.29")
        let stale = try basis.edit(volume: "1240", weight: "200")
        let second = try #require(try ShipmentEntry(h.board, entry: id))
        let withdrawal = try second.edit(volume: "", weight: "", withdraw: true)
        let receipts = try h.board.charges
        let payment = try #require(receipts.first { $0.value.kind == .payment })
        #expect(try ShipmentEntry(h.board, entry: payment.id) == nil)
        #expect(throws: MeasurementError.empty) { try second.edit(volume: " ", weight: "") }
        #expect(throws: ShipmentEditError.withdraw) { try second.edit(volume: "1", weight: "", withdraw: true) }
        #expect(throws: MeasurementError.invalid) { try second.edit(volume: "7.126", weight: "35") }
        let old = CommandContext(deviceId: UUID(), hlc: .init(millis: 1, counter: 1))
        let pending = try h.store.pendingEnvelopes()
        #expect(throws: ShipmentEditError.stale) { try h.store.saveShipment(correction, context: old) }
        #expect(try h.store.pendingEnvelopes() == pending)
        let first = try h.store.saveShipment(correction, context: h.command())
        #expect(try h.board.measurements[terms]?.id == first)
        #expect(try !basis.current(on: h.board))
        #expect(try second.current(on: h.board))
        #expect(try !original.current(on: h.board))
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(original, includeRanges: true) }
        let changed = try h.comparison(id)
        #expect(changed.figures.missing == .requestWeight && changed.change == "+460 ft³")
        let short = try h.store.shipmentDraft(changed, includeRanges: false)
        #expect(short.contains("weight in pounds for the request"))
        #expect(short.contains("4,000.29 lb") && !short.contains("0.29–2"))
        let after = try h.store.pendingEnvelopes()
        for edit in [correction, stale] {
            #expect(throws: ShipmentEditError.stale) { try h.store.saveShipment(edit, context: h.command()) }
        }
        #expect(try h.store.pendingEnvelopes() == after)
        let removal = try h.store.saveShipment(withdrawal, context: h.command())
        let cleared = try h.board
        #expect(cleared.reading(for: id) == nil && cleared.measurements[id] == nil)
        let withdrawn = try #require(cleared.entries.first { $0.streamId == removal })
        #expect(ShipmentEntry(cleared, entry: id)?.includesLatest(withdrawn) == true)
        #expect(cleared.charges == receipts)
        #expect(cleared.offers.first?.id == terms && cleared.reading(for: terms)?.weight == 4000.29)
        #expect(cleared.activity.contains { $0.title.contains("withdrawn") })
        #expect(cleared.activity.contains { $0.detail == "1,700 ft³" })
        #expect(throws: ShipmentEditError.stale) { try h.store.saveShipment(withdrawal, context: h.command()) }
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(changed, includeRanges: false) }
        let updated = try h.comparison(id)
        #expect(updated.change == nil && updated.figures.missing == .requestMissing)
        #expect(try !h.store.shipmentDraft(updated, includeRanges: false).contains("1,700 ft³"))
        let empty = try #require(ShipmentEntry(cleared, entry: id))
        #expect(!empty.hasFigures && empty.reading == nil)
        #expect(throws: ShipmentEditError.withdraw) { try empty.edit(volume: "", weight: "", withdraw: true) }
        let originalEvents = try h.store.pendingEnvelopes()
        let peer = try HouseholdStore()
        try peer.append(Array(originalEvents.reversed()))
        try peer.append(originalEvents)
        #expect(try peer.compareShipment(moveID: h.moveID, chargeID: id).sameEvidence(as: updated))
        try h.act(.delete(id))
        #expect(try h.board.measurements[id] == nil)
        #expect(throws: ShipmentEditError.stale) {
            try h.store.saveShipment(empty.edit(volume: "500", weight: ""), context: h.command())
        }
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(updated, includeRanges: false) }
        try h.store.append(originalEvents)
        #expect(try h.board.measurements[id] == nil && !h.board.charges.contains { $0.id == id })
        #expect(try h.board.charges.contains { $0.id == payment.id })
    }

    @Test func editsSurviveAcknowledgmentsButNotAnotherHouseholdOrAReusedAction() throws {
        let h = try newMove()
        let id = try h.demand()
        let start = try #require(try ShipmentEntry(h.board, entry: id))
        let message = try h.comparison(id)
        let edit = try start.edit(volume: "1700", weight: "1200")
        let received = Date().addingTimeInterval(25)
        let rows = try h.store.pendingEnvelopes()
        try h.store.append(rows.reversed().map { $0.withRecordedAt(received) })
        #expect(try start.current(on: h.board))
        #expect(try h.comparison(id).sameEvidence(as: message))
        #expect(try !h.store.shipmentDraft(message, includeRanges: false).isEmpty)
        try h.addVolume("Later private item", 1, 2)
        #expect(try start.current(on: h.board))
        let other = try newMove()
        #expect(try !start.current(on: other.board))
        #expect(try message.requestText(other.board, includeRanges: false).isEmpty)
        #expect(throws: ShipmentEditError.stale) { try other.store.saveShipment(edit, context: other.command()) }
        #expect(throws: ShipmentEditError.stale) { try other.store.shipmentDraft(message, includeRanges: false) }
        let saved = try h.store.saveShipment(edit, context: h.command())
        try h.act(.delete(saved))
        #expect(try h.board.reading(for: id)?.weight == nil)
        #expect(throws: ShipmentEditError.stale) { try h.store.saveShipment(edit, context: h.command()) }
        #expect(try h.board.reading(for: id)?.weight == nil)
    }

    @Test func aLateEventCanChangeAnEarlierRangeWithoutChangingTodaysBoard() async throws {
        let h = try newMove()
        try h.addVolume("Already listed", 10, 15)
        let key = try h.addVolume("Decision arrived late", 20, 30)
        let delayed = try ItemCommands.setDisposition(
            householdId: h.householdID, itemId: key, disposition: .sell, context: h.command())
        _ = try h.estimate()
        let moved = try ItemCommands.setDisposition(
            householdId: h.householdID, itemId: key, disposition: .move, context: h.command())
        try h.store.append([moved])
        let id = try h.demand()
        let list = try h.board.items
        var events = h.store.observeShipment(moveID: h.moveID, householdID: h.householdID, chargeID: id)
            .makeAsyncIterator()
        let first = try await events.next() ?? nil
        let start = try #require(first)
        #expect(start.history?.earlier.volume.range == "30–45 ft³")
        #expect(start.history?.included.lines == 0)
        try h.store.append([delayed])
        let second = try await events.next() ?? nil
        let finish = try #require(second)
        #expect(try h.board.items == list)
        #expect(finish.history?.earlier.volume.range == "10–15 ft³")
        #expect(finish.history?.later.volume.range == "30–45 ft³")
        #expect(finish.history?.reclassified == 1 && finish.history?.firstListed == 0)
        #expect(!finish.sameEvidence(as: start))
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(start, includeRanges: true) }
        #expect(try h.store.shipmentDraft(finish, includeRanges: true).contains("already listed"))
        try h.act(.delete(id))
        let third = try await events.next() ?? nil
        #expect(third == nil)
        var other = h.store.observeShipment(moveID: h.moveID, householdID: UUID(), chargeID: id).makeAsyncIterator()
        let hidden = try await other.next() ?? nil
        #expect(hidden == nil)
    }

    @Test func deletedItemsDoNotReturnWhenTheEarlierFileReplays() throws {
        let h = try newMove()
        try h.addVolume("Surviving", 1, 3)
        let removed = try h.addVolume("Later erased", 870, 940)
        _ = try h.estimate()
        let id = try h.demand()
        let before = try h.comparison(id)
        let original = try h.store.pendingEnvelopes()
        let item = try #require(try h.store.item(id: removed))
        let review = try h.store.reviewRemoval(of: item)
        try h.store.removeItem(review, including: [], context: h.command())
        try h.store.append(original)
        let after = try h.comparison(id)
        #expect(before.before?.volume.lowCuFt == 871 && after.before?.volume.lowCuFt == 1)
        #expect(after.after?.volume.highCuFt == 3 && after.additions == nil && after.setAside == nil)
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(before, includeRanges: true) }
        let text = try h.store.shipmentDraft(after, includeRanges: true)
        #expect(!text.contains("871") && !text.contains("Later erased") && text.contains("1–3 ft³"))
    }
}

extension ShipmentEvidenceTests {
    @Test func anUnsupportedSyncedFigureRequiresCheckingTheOriginalBeforeReplacingIt() throws {
        let h = try newMove()
        let terms = try h.estimate()
        let id = try h.demand()
        let seed = try #require(try ShipmentReading.parse(volume: "1400", weight: "4100"))
        let source = try h.board.record(.measurement(terms, seed), context: h.command())
        let older = MoveMeasurementRecorded(
            type: "move.measurement_recorded", moveId: h.moveID,
            entryId: terms, volumeCuFt: 1400.009, weightLb: 4100)
        try h.store.append([
            EventEnvelope(
                id: source.id, householdId: source.householdId, streamType: source.streamType,
                streamId: source.streamId,
                hlc: source.hlc, deviceId: source.deviceId, event: .moveMeasurementRecorded(older),
                schemaVersion: source.schemaVersion,
                actor: source.actor, provenance: source.provenance, proposalId: source.proposalId,
                causationId: source.causationId,
                correlationId: source.correlationId, occurredAt: source.occurredAt, recordedAt: nil,
                custodyLink: source.custodyLink)
        ])
        let entry = try #require(try ShipmentEntry(h.board, entry: terms))
        #expect(entry.reading?.label == "4,100 lb")
        #expect(entry.correctionNotice?.contains("volume") == true)
        #expect(throws: ShipmentEditError.verify) { try entry.edit(volume: "1400", weight: "4100") }
        let report = try h.comparison(id)
        #expect(report.change == nil && report.figures.missing == .differentUnits)
        let text = try h.store.shipmentDraft(report, includeRanges: false)
        #expect(!text.contains("1,400.01") && !text.contains("1,240") && text.contains("4,100 lb"))
        let change = try entry.edit(volume: "1400", weight: "4100", verified: true)
        try h.store.saveShipment(change, context: h.command())
        #expect(try ShipmentEntry(h.board, entry: terms)?.correctionNotice == nil)
        #expect(try h.comparison(id).change == "+300 ft³")
    }

    @Test func noPersonalFiguresAfterAHouseholdWipe() async throws {
        let h = try newMove()
        try h.addVolume("Private", 1, 5)
        _ = try h.estimate()
        let id = try h.demand()
        let report = try h.comparison(id)
        let current = try #require(try ShipmentEntry(h.board, entry: id))
        let change = try current.edit(volume: "12", weight: "")
        var wrong = h.store.observeShipment(moveID: h.moveID, householdID: UUID(), chargeID: id).makeAsyncIterator()
        let inaccessible = try await wrong.next() ?? nil
        #expect(inaccessible == nil)
        try h.store.wipeLocalHouseholdCompletely(
            householdId: h.householdID, captureBlobStore: makeTestBlobStore(),
            documentBlobStore: makeTestDocumentBlobStore(), keyStore: InMemoryHouseholdKeyStore())
        #expect(throws: ShipmentEditError.stale) { try h.store.shipmentDraft(report, includeRanges: true) }
        #expect(throws: ShipmentEditError.stale) { try h.store.saveShipment(change, context: h.command()) }
        #expect(throws: MoveInputError.reference) { try h.comparison(id) }
        #expect(try h.store.allEnvelopes(householdId: h.householdID).isEmpty)
    }
}

extension ShipmentEvidenceTests {
    @Test func theHomeMoneyAndIssueShortcutsUseASingleRevisionWithoutInventory() throws {
        let h = try newMove()
        try h.addVolume("Sensitive", 120, 500)
        let offer = try h.estimate()
        let bill = try h.demand()
        let source = try h.board
        let charge = try #require(source.charges.first { $0.id == bill })
        let short = try #require(ItemizationRequest(charge, in: source))
        let report = try h.comparison(bill)
        #expect(try short.text == h.store.shipmentDraft(report, includeRanges: false))
        #expect(short.text.contains("+460 ft³") && !short.text.contains("120–500"))
        #expect(!short.text.contains("Sensitive") && !short.text.contains("Example carrier"))
        try h.addVolume("Later", 12, 15)
        #expect(try short.current(on: h.board))
        let ack = Date().addingTimeInterval(5)
        try h.store.append(h.store.pendingEnvelopes().reversed().map { $0.withRecordedAt(ack) })
        #expect(try short.current(on: h.board))
        let entry = try #require(try ShipmentEntry(h.board, entry: offer))
        try h.store.saveShipment(entry.edit(volume: "1240", weight: "7523.29"), context: h.command())
        let updated = try h.board
        #expect(!short.current(on: updated))
        let next = try #require(ItemizationRequest(charge, in: updated))
        let incident = try ClaimDraft(board: updated, incidentID: bill)
        for value in [next.text, incident.text] {
            #expect(value.contains("7,523.29 lb") && value.contains("+460 ft³"))
            #expect(value.contains("weight in pounds for the request"))
            #expect(!value.contains("Sensitive") && !value.contains("120–500"))
        }
        try h.act(.delete(offer))
        let detached = try h.board
        #expect(!next.current(on: detached))
        let noOffer = try #require(ItemizationRequest(charge, in: detached))
        #expect(noOffer.text.contains("Which offer") && !noOffer.text.contains("4,850"))
        #expect(!noOffer.text.contains("7,523") && noOffer.text.contains("1,700 ft³"))
        try h.act(.delete(bill))
        let gone = try h.board
        #expect(!noOffer.current(on: gone))
        #expect(ItemizationRequest(charge, in: gone) == nil && gone.itemizationRequest(charge).isEmpty)
    }

    @Test func allSetAsideIsDifferentFromAZeroShipment() throws {
        let h = try newMove()
        let lamp = try h.addVolume("Lamp", 1, 5)
        _ = try h.estimate()
        try h.store.append([
            ItemCommands.setDisposition(
                householdId: h.householdID, itemId: lamp, disposition: .donate, context: h.command())
        ])
        let review = try h.comparison(h.demand())
        let history = try #require(review.history)
        #expect(history.later.lines == 0 && history.setAside.lines == 1)
        #expect(history.later.volume.range == nil && history.later.weight.range == nil)
        #expect(history.later.description.contains("No moving lines"))
        #expect(history.limitation?.contains("empty list") == true)
        #expect(history.draft.isEmpty && history.draftLabel == nil)
        let text = try h.store.shipmentDraft(review, includeRanges: false)
        #expect(!text.contains("0–0") && !text.contains("Lamp"))
    }
}
