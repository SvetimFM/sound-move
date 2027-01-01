import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

extension SeattleProtectionTests {
    @Test func legacyScanWeightStaysAnEstimateThroughReplayADemandAndTheNextMove() throws {
        let h = try SeattleTestMove(HouseholdStore())
        let entry = try ItemCommands.confirmItem(
            householdId: h.householdID, homeId: h.board.move.originHomeId, roomId: h.roomID,
            label: "Birch chair", category: .furniture, quantity: 1, quantityIsEstimate: false,
            volume: .init(lowCuFt: 4, highCuFt: 6, confidence: 0.95, method: "measured"),
            weight: .init(lowLb: 15, highLb: 40, confidence: 0.95, method: "measured"),
            dimensionRange: nil, fragile: false, disassemblyNotes: nil, modelProvenance: [],
            proposalId: UUID(), context: h.command())
        try h.store.append([entry.envelope])
        let id = entry.itemId
        let original = try h.store.envelopes(streamId: id)
        let raw = try #require(try h.store.item(id: id))
        #expect(raw.weightRange.confidence == 0.95)
        #expect(raw.currentVolume?.confidence == 0.95)
        #expect(raw.currentWeight?.confidence == nil)
        #expect(raw.currentWeight?.method == "inventory_weight_estimate")
        let terms = MoveTerms(
            vendor: "Example mover", role: .carrier, carrier: nil, identifier: nil,
            quoteType: .nonbinding, total: .init(amountCents: 485000, currency: "USD"), deposit: nil, pickup: nil,
            delivery: nil, valuation: .unknown, cancellationOn: nil, terms: nil, written: true, surveyed: true,
            cashOnly: false, blankFields: false)
        let agreement = try h.act(.offer(terms, kind: .agreed, baseline: nil, document: nil))
        try h.act(.plan(.professional, .household, .cost, offer: agreement))
        let demand = try h.act(
            .money(.extraRequested, .init(amountCents: 240000, currency: "USD"), reason: "Extra service"))
        let details = try h.store.compareShipment(moveID: h.moveID, chargeID: demand)
        let band = try #require(details.before)
        #expect(band.weight == .init(lowLb: 15, highLb: 40))
        #expect(band.confidence == nil && details.after == details.before)
        #expect(band.basis.contains("confidence incomplete"))
        #expect(try h.board.reading(for: agreement)?.weight == nil)
        #expect(try h.board.reading(for: demand)?.weight == nil)
        #expect(try h.board.charges.allSatisfy { $0.value.kind == .extraRequested })
        #expect(try h.store.envelopes(streamId: id) == original)

        let peer = try HouseholdStore()
        let events = try h.store.pendingEnvelopes()
        try peer.append(Array(events.reversed()))
        try peer.append(events)
        #expect(try peer.compareShipment(moveID: h.moveID, chargeID: demand) == details)
        #expect(try peer.item(id: id)?.weightRange == raw.weightRange)
        #expect(try peer.item(id: id)?.currentWeight == raw.currentWeight)
        let remove = try peer.reviewRemoval(of: raw)
        try peer.removeItem(remove, including: [], context: h.command())
        try peer.append(events)
        #expect(try peer.item(id: id) == nil)
        #expect(try peer.compareShipment(moveID: h.moveID, chargeID: demand).before == nil)

        try h.act(.stage(.pickup))
        try h.act(.stage(.delivery))
        try h.act(.condition(id, .item, .received, detail: nil, capture: nil))
        try h.act(.stage(.closed))
        var start = try h.store.reviewNextMove(from: h.moveID)
        let line = try #require(start.draft.review.lines.first)
        #expect(line.id == id)
        start.draft.selected.insert(id)
        let city = try MoveAddress.locality(city: "", state: "")
        let nextID = try h.store.openNextMove(
            start, origin: start.draft.review.startingCity ?? city, destination: city, when: nil, context: h.command())
        let next = try #require(try h.store.moveBoard(id: nextID))
        let chair = try #require(next.items.first { $0.label == "Birch chair" })
        #expect(chair.id != id)
        #expect(chair.currentWeight?.lowLb == 15 && chair.currentWeight?.highLb == 40)
        #expect(chair.weightRange.method == "prior_inventory")
        #expect(chair.weightRange.confidence == nil)
        #expect(chair.currentVolume?.confidence == 0.95)
        #expect(next.measurements.isEmpty && next.charges.isEmpty)
        #expect(try h.store.envelopes(streamId: id) == original)
    }
}
