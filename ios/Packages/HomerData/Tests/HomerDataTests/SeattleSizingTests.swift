import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@Suite struct SeattleSizingTests {
    @Test func changingTheCountRetiresTheOldRangesUntilReviewed() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Chair")
        let initial = try #require(try h.board.items.first)
        let change = try ItemCommands.correctItem(householdId: h.householdID, itemId: initial.id, field: .quantity,
                                                  value: "4", previousValue: "1", context: h.command())
        try h.store.append([change])
        let b = try h.board
        let item = try #require(b.items.first)
        #expect(item.rangeQuantity == 1 && item.quantity == 4 && item.needsSizing)
        #expect(b.transportSize == nil && InventoryBand(b.moving) == nil)
        #expect(throws: PackingPlanError.sizing) { try PackingRequest(b, role: .household) }
        var draft = InventoryCorrection(item)
        draft.basis = .keep
        #expect(throws: SizingError.stale) { try draft.packing() }
        draft.basis = .estimate
        draft.size = .chair
        draft.label = "Painted chairs"
        draft.highValue = true
        draft.fragile = true
        let reviewed = try draft.review(in: b, context: h.command())
        #expect(reviewed.count == 2 && reviewed.allSatisfy { $0.actor.kind == .user })
        try h.store.append(reviewed)
        let updated = try h.board
        let fixed = try #require(updated.items.first)
        #expect(fixed.label == "Painted chairs" && fixed.highValue && fixed.fragile)
        #expect(fixed.rangeQuantity == 4 && !fixed.needsSizing)
        #expect(fixed.volumeRange.lowCuFt == 20 && fixed.volumeRange.highCuFt == 72)
        #expect(fixed.weightRange.lowLb == 32 && fixed.weightRange.highLb == 240)
        #expect(fixed.volumeRange.method == "packed_size_v1")
        #expect(throws: MoveInputError.reference) { try draft.review(in: updated, context: h.command()) }
        // A local high-value flag now withholds the entire line, even once
        // its sizes are current. A mixed selection must still be usable.
        #expect(throws: PackingPlanError.reviewFirst) { try PackingRequest(updated, role: .household) }
        let other = try HouseholdStore()
        try other.append(Array(h.store.pendingEnvelopes().reversed()))
        let copy = try #require(try other.moveBoard(id: h.moveID))
        #expect(copy.items == updated.items)
        try h.add("Mugs")
        let request = try PackingRequest(h.board, role: .household)
        #expect(request.count == 1 && request.checkFirst == [fixed])
        let serialized = try HomerJSON.encoder.encode(request.value)
        let wire = String(decoding: serialized, as: UTF8.self)
        #expect(!wire.contains("highValue"))
        #expect(!wire.contains("Painted chairs"))
    }

    @Test func entireGroupTotalsAndOneLongestPieceSurviveAnEditAndADispositionChange() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("3 x rug")
        let b = try h.board
        let initial = try #require(b.items.first)
        var edit = InventoryCorrection(initial)
        edit.highValue = true
        edit.basis = .totals
        edit.smallVolume = "5.2"
        edit.largeVolume = "9"
        edit.lowWeight = "23"
        edit.highWeight = "31"
        edit.shortEnd = "200"
        edit.longEnd = "201"
        edit.category = .decor
        try h.store.append(edit.review(in: b, context: h.command()))
        let after = try #require(try h.board.items.first)
        #expect(after.category == .decor && after.rangeQuantity == 3)
        #expect(after.volumeRange.highCuFt == 9 && after.weightRange.highLb == 31)
        #expect(after.dimensionRange?.highIn == 201 && after.weightRange.confidence == nil)
        let disposition = try ItemCommands.setDisposition(householdId: h.householdID, itemId: after.id, disposition: .donate, context: h.command())
        try h.store.append([disposition])
        let changed = try #require(try h.board.items.first)
        #expect(changed.highValue && changed.quantity == 3 && changed.disposition == .donate)
        var later = InventoryCorrection(changed)
        later.label = "New rug"
        try h.store.append(later.review(in: h.board, context: h.command()))
        let next = try #require(try h.board.items.first)
        #expect(next.highValue && next.dimensionRange?.lowIn == 200 && next.label == "New rug")
    }

    @Test func incorrectRangesAndPrivateCodesAreRejected() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Bottle")
        let b = try h.board
        var value = InventoryCorrection(try #require(b.items.first))
        value.basis = .totals
        value.lowWeight = ".3"
        value.highWeight = "1.00"
        value.smallVolume = "0.03"
        for v in ["", ".01", "2001", "1,50", "-1", "0", "NaN", "1e2"] {
            value.largeVolume = v
            #expect(throws: SizingError.range) { try value.packing() }
        }
        value.largeVolume = "2"
        value.shortEnd = "10"
        #expect(throws: SizingError.inches) { try value.packing() }
        value.longEnd = "601"
        #expect(throws: SizingError.inches) { try value.packing() }
        value.longEnd = "10"
        value.label = "Gate code 4455"
        #expect(throws: MoveInputError.access) { try value.review(in: b, context: h.command()) }
    }

    @Test func upgradeFromVersionNineteenReadsOriginalQuantityFromTheEvent() throws {
        let h = try SeattleTestMove(HouseholdStore())
        try h.add("Chair")
        let item = try #require(try h.board.items.first)
        let original = try #require(try h.store.envelopes(streamId: item.id).first)
        let db = try DatabaseQueue()
        let migrator = Migrations.migrator()
        try migrator.migrate(db, upTo: "v19_documentNetworkPermission")
        try db.write { db in
            try EventRow(envelope: original).insert(db)
            let row = try ItemRow(projection: item)
            try db.execute(sql: """
                INSERT INTO items (id,householdId,homeId,roomId,label,category,quantity,quantityIsEstimate,volumeJSON,weightJSON,fragile)
                VALUES (?, ?, ?, ?, ?, ?, 4, 0, ?, ?, 0)
                """, arguments: [row.id, row.householdId, row.homeId, row.roomId, row.label, row.category, row.volumeJSON, row.weightJSON])
        }
        try migrator.migrate(db)
        let migrated = try db.read { db in try ItemRow.fetchOne(db)?.toProjection() }
        #expect(migrated?.quantity == 4 && migrated?.rangeQuantity == 1 && migrated?.needsSizing == true)
        #expect(migrated?.highValue == false)
    }
}
