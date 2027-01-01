import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct HomeSizeEditTests {
    private let h = SpaceHome()
    private var items: [ItemProjection] { [h.item("Table", 18, 42)] }

    @Test func shortcutNeedsAListAndAPlanButDoesNotNeedAMovingPieceOrRecordedSize() throws {
        let open = h.board(items, band: nil)
        #expect(open.showSpaceShortcut)
        #expect(!h.board([]).showSpaceShortcut)
        #expect(h.board([h.item("Chair", 4, 7, plan: .sell)], band: nil).showSpaceShortcut)
        let current = try HomeSizeEdit(open, role: .origin)
        let pickup = try open.record(.stage(.pickup), context: h.context)
        let dock = h.board(open.items, band: nil, events: [pickup])
        #expect(!dock.showSpaceShortcut && !current.current(dock))
        #expect(throws: HomeSizeIssue.changed) { try HomeSizeEdit(dock, role: .destination) }
        let arrive = try dock.record(.stage(.delivery), context: h.context)
        let ending = h.board(open.items, band: nil, events: [pickup, arrive])
        #expect(!ending.showSpaceShortcut)
        let again = try ending.record(.stage(.planning), context: h.context)
        let back = h.board(open.items, band: nil, events: [pickup, arrive, again])
        #expect(back.showSpaceShortcut)
        #expect(!current.current(back))
    }

    @Test func aMissingOrAmbiguousHomeHasNoWritableRole() throws {
        let board = h.board(items)
        let origin = try #require(board.origin)
        let destination = try #require(board.destination)
        for homes in [[], [origin], [destination]] {
            let incomplete = MoveBoard(move: board.move, homes: homes, items: items)
            #expect(!incomplete.showSpaceShortcut)
            for role in HomeSizeEdit.Role.allCases {
                #expect(throws: HomeSizeIssue.changed) { try HomeSizeEdit(incomplete, role: role) }
            }
        }
        let same = MoveProjection(
            id: h.trip, householdId: h.owner, originHomeId: h.origin, destinationHomeId: h.origin, dateWindow: nil,
            captureIntent: nil)
        let bad = MoveBoard(move: same, homes: [origin], items: items)
        #expect(!bad.showSpaceShortcut)
        #expect(throws: HomeSizeIssue.changed) { try HomeSizeEdit(bad, role: .origin) }
        let original = try HomeSizeEdit(board, role: .destination)
        #expect(!original.current(bad))
        #expect(!original.current(h.board(board.items, id: UUID())))
        #expect(!original.current(SpaceHome().board([])))
        #expect(!original.current(h.board(board.items, band: .oneBedroom)))
    }

    @Test func allBandsAllStorageFlagsAndBothRolesStayIndependent() throws {
        let empty = h.board(items, band: nil)
        for role in HomeSizeEdit.Role.allCases {
            var draft = try HomeSizeEdit(empty, role: role)
            #expect(draft.proposed == nil && !draft.changed && draft.areaNote == nil)
            #expect(role.summary(on: empty) == "No size recorded")
            #expect(throws: HomeSizeIssue.missing) { try draft.command(on: empty, context: h.context) }
            for band in HomeSizeBand.allCases {
                draft.band = band
                let summary = draft.summary
                for mask in 0...7 {
                    draft.garage = mask & 1 != 0
                    draft.basement = mask & 2 != 0
                    draft.storage = mask & 4 != 0
                    let expected = role == .origin ? h.origin : h.destination
                    let payload = try draft.command(on: empty, context: h.context)
                    guard case .homeSizeSet(let choice) = payload.event else {
                        Issue.record("Wrong event")
                        continue
                    }
                    #expect(choice.homeId == expected && draft.homeID == expected)
                    #expect(choice.bedrooms == band.bedrooms && choice.floorArea == band.floorArea)
                    #expect(choice.hasGarage == draft.garage && choice.hasBasement == draft.basement)
                    #expect(choice.hasStorageUnit == draft.storage)
                    #expect(payload.streamType == .household && payload.streamId == h.owner)
                    #expect(payload.householdId == h.owner && payload.proposalId == nil)
                    #expect(draft.summary == summary && summary.contains("ft³"))
                    #expect(draft.areaNote?.contains("40%") == true)
                    #expect(!summary.contains("Private Place") && !summary.contains("Seattle"))
                }
            }
            draft.band = nil
            #expect(!draft.changed)
        }
        #expect(SpaceReview(empty).capacity == nil)
    }

    private func withDetails(_ count: Int, _ area: AreaRange) throws -> MoveBoard {
        let b = h.board(items, band: nil)
        let original = try #require(b.origin)
        let saved = HomeSizeInfo(
            bedrooms: count, floorArea: area, hasGarage: false, hasBasement: true, hasStorageUnit: false)
        let result = HomeProjection(
            id: h.destination, householdId: h.owner, address: original.address, kind: nil, size: saved)
        return MoveBoard(move: b.move, homes: [original, result], rooms: b.rooms, items: b.items)
    }
    @Test func preciseValuesSurviveEvenWhenThePickerHasNoExactOption() throws {
        for count in [0, 1, 2, 3, 4, 5, 7, 10] {
            let value = AreaRange(lowSqFt: 1020.5, highSqFt: 1050, confidence: 0.92, method: "user_entered")
            let board = try withDetails(count, value)
            var draft = try HomeSizeEdit(board, role: .destination)
            #expect(draft.band == nil && draft.basement && !draft.garage)
            #expect(draft.proposed == draft.recorded && !draft.changed)
            #expect(throws: HomeSizeIssue.unchanged) { try draft.command(on: board, context: h.context) }
            draft.storage = true
            #expect(draft.changed)
            #expect(draft.proposed?.bedrooms == count)
            #expect(draft.proposed?.floorArea == value)
            #expect(draft.areaNote?.contains("original source") == true)
            if count >= 5 {
                #expect(draft.summary.contains("\(count) bedrooms"))
                #expect(SpaceReview(board).capacity?.lowCuFt == 1150)
            }
            draft.band = .oneBedroom
            #expect(draft.proposed?.bedrooms == 1)
            #expect(draft.proposed?.floorArea == value)
            let change = try draft.command(on: board, context: h.context)
            guard case .homeSizeSet(let choice) = change.event else {
                Issue.record("Wrong event")
                return
            }
            #expect(choice.floorArea == value)
            draft.band = nil
            draft.storage = false
            #expect(!draft.changed)
        }
        var band = try HomeSizeEdit(h.board(items, band: .studio), role: .destination)
        band.band = .studio
        #expect(!band.changed)
        band.band = .twoBedroom
        #expect(band.changed && band.proposed?.floorArea == HomeSizeBand.twoBedroom.floorArea)
        let invalid = AreaRange(lowSqFt: 150, highSqFt: 20001, confidence: 0.8, method: nil)
        var bad = try HomeSizeEdit(withDetails(3, invalid), role: .destination)
        bad.garage = true
        #expect(!bad.changed)
    }

    @Test func theOtherHomeNeverSuppliesACapacityOrChangesADecision() throws {
        let b = h.board(items, band: .threeBedroom)
        let origin = try HomeSizeEdit(b, role: .origin)
        let changed = h.board(b.items, band: .studio)
        #expect(origin.current(changed))
        #expect(HomeSizeEdit.Role.origin.summary(on: changed) == "No size recorded")
        #expect(HomeSizeEdit.Role.destination.summary(on: changed).contains("150–250 ft³"))
        #expect(HomeSizeEdit.Role.destination.summary(on: b).contains("600–850 ft³"))
        var trial = SpaceReview(changed)
        trial.trySize(.twoBedroom)
        #expect(trial.capacity?.lowCuFt == 400)
        #expect(try HomeSizeEdit(changed, role: .destination).recorded?.bedrooms == 0)
        #expect(!SpaceReview.followUp.contains("bedroom"))
        #expect(!SpaceReview.followUp.contains("Seattle"))
    }
}
