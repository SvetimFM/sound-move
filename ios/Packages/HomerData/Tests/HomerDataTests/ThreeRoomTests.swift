#if DEBUG
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Use easy-to-audit dimensions, without calling the production converter
/// to construct either the sent measurements or our expected totals.
@Suite struct ThreeRoomTests {
    func object(_ kind: String, _ width: Double, _ depth: Double, _ height: Double)
        -> CapturedRoomMirror.Object
    {
        .init(
            category: kind, widthM: width * 0.3048, lengthM: depth * 0.3048, heightM: height * 0.3048,
            confidence: .high)
    }

    func record(_ objects: [CapturedRoomMirror.Object], in name: String, at house: OfflineHouse)
        async throws
        -> InventoryProposal
    {
        let room = try #require(try house.household.board.rooms.first { $0.name == name })
        let chosen = RoomSurvey(
            .init(floor: .init(widthM: 4, lengthM: 5), surfaces: [], objects: objects))
        let basis = try house.store.roomSurveyBasis(room, moveID: house.move)
        return try await house.store.saveRoomSurvey(
            chosen, in: basis, files: house.files.captures, context: house.household.command())
    }

    func apply(
        _ change: StoredInventory.Change, to room: WalkthroughRoom, using store: HouseholdStore
    ) throws {
        try store.saveReview(
            change.proposal, replacing: change.original, committing: change.events, in: room)
    }

    func expectLoad(_ board: MoveBoard, count: Int, cubicFeet: Int) throws {
        #expect(board.moving.count == count)
        let volume = try #require(InventoryTotals.totalVolume(board.moving))
        let weight = try #require(InventoryTotals.totalWeight(board.moving))
        // The five pieces are furniture. The configured room estimate widens
        // their combined bounding boxes by 8% and uses 3–8 lb per cubic foot.
        #expect(abs(volume.lowCuFt * 100 - Double(cubicFeet * 92)) < 0.00001)
        #expect(abs(volume.highCuFt * 100 - Double(cubicFeet * 108)) < 0.00001)
        #expect(abs(weight.lowLb - Double(cubicFeet * 3)) < 0.00001)
        #expect(abs(weight.highLb - Double(cubicFeet * 8)) < 0.00001)
        #expect(board.transportSize != nil)
    }

    @Test func B3065ToB3069ConfirmRoomByRoomThenRescanAndSetAside() async throws {
        let house = try OfflineHouse()
        defer { house.close() }
        _ = try house.key
        _ = try house.store.setOnlinePaused(true, from: house.store.onlineSettings())
        let home = try house.household.board.move.originHomeId
        for (name, kind) in [("Den", RoomKind.living), ("Bedroom", .bedroom)] {
            try house.store.append(
                Commands.addRoom(
                    householdId: house.owner, homeId: home, name: name, kind: kind,
                    context: house.household.command()))
        }
        let chair = object("chair", 2, 2, 2.5)
        let kitchen = try await record(
            [chair, object("table", 5, 2.5, 2), object("sink", 2, 2, 1)], in: "Kitchen", at: house)
        let den = try await record([object("sofa", 6, 3, 2.5)], in: "Den", at: house)
        let bedroom = try await record([object("bed", 6, 5, 2), chair], in: "Bedroom", at: house)
        let before = try house.household.board
        #expect(before.rooms.count == 3 && before.items.isEmpty && before.transportSize == nil)
        #expect(before.captures.count == 3)
        #expect(try house.store.pendingBlobUploads().count == 3)
        let reopened = try HouseholdStorage(root: house.folder, keyStore: house.keys)
        for (batch, count, feet) in [(kitchen, 2, 35), (den, 3, 80), (bedroom, 5, 150)] {
            let room = try #require(before.rooms.first { $0.id == batch.roomId })
            let scope = try reopened.store.walkthroughRoom(room, moveID: house.move)
            let capture = try #require(scope.measured)
            let summary = try await reopened.store.readRoomSurvey(
                capture, room: room, moveID: house.move, files: reopened.captures)
            let review = try scope.stored(batch.id)
            #expect(summary.dimensions == nil && summary.surfaces.isEmpty)
            #expect(
                review.lines.count == summary.objects.count
                    && review.lines.count == batch.candidates.count)
            #expect(review.lines.allSatisfy { $0.ready && $0.candidate.sourceCaptureId == capture.id })
            let add = try review.choose(
                .confirm(review.together.map(\.id)), context: house.household.command())
            try apply(add, to: scope, using: reopened.store)
            #expect(throws: GuidedIssue.changed) { try apply(add, to: scope, using: reopened.store) }
            try expectLoad(house.household.board, count: count, cubicFeet: feet)
        }
        let all = try house.household.board
        #expect(all.items.map(\.label).sorted() == ["Bed", "Chair", "Chair", "Sofa", "Table"])
        #expect(
            Set(all.items.filter { $0.label == "Chair" }.map(\.roomId)) == [
                kitchen.roomId, bedroom.roomId,
            ])
        #expect(all.transportSize == "138–162 ft³ · 450–1,200 lb")
        let again = try await record([chair], in: "Kitchen", at: house)
        let scope = try house.guidedRoom
        let duplicate = try scope.stored(again.id)
        #expect(duplicate.lines.count == 1 && duplicate.together.isEmpty)
        let id = try #require(duplicate.lines.first?.id)
        let drop = try duplicate.choose(.skip(id), context: house.household.command())
        try apply(drop, to: scope, using: house.store)
        let table = try #require(all.items.first { $0.label == "Table" })
        try house.store.append([
            ItemCommands.setDisposition(
                householdId: house.owner, itemId: table.id, disposition: .donate,
                context: house.household.command())
        ])
        let final = try HouseholdStorage(root: house.folder, keyStore: house.keys)
        let saved = try #require(try final.store.moveBoard(id: house.move))
        try expectLoad(saved, count: 4, cubicFeet: 125)
        #expect(saved.items.count == 5)
        #expect(saved.transportSize == "115–135 ft³ · 375–1,000 lb")
        #expect(saved.items.first { $0.id == table.id }?.disposition == .donate)
        #expect(
            try final.store.walkthroughRoom(scope.room, moveID: house.move).stored(again.id).skipped
                == 1)
    }
}
#endif
