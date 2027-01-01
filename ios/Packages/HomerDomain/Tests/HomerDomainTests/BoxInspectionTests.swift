import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct BoxInspectionTests {
    private struct Run {
        let clock = HLCGenerator()
        let device = UUID()
        let move = MoveProjection(
            id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
            dateWindow: nil, captureIntent: nil)
        let room = UUID(), second = UUID(), box = UUID()
        var items = [ItemProjection]()
        var extra = [BoxProjection]()
        var absent = [UUID]()
        var images = [CaptureProjection]()
        var events = [EventEnvelope]()
        var roomName = "Kitchen"
        var note = "Handle up"

        func context() -> CommandContext { .init(deviceId: device, hlcGenerator: clock) }
        func item(
            _ name: String, _ count: Int = 1, id: UUID = UUID(), roomID: UUID? = nil, estimated: Bool = false,
            fragile: Bool = false,
            plan: ItemDisposition = .move
        ) -> ItemProjection {
            let estimate = InventoryLine(name, quantity: count)
            return .init(
                id: id, householdId: move.householdId, homeId: move.originHomeId, roomId: roomID ?? room,
                label: name, category: .other, quantity: count, quantityIsEstimate: estimated,
                volumeRange: estimate.volume, weightRange: estimate.weight, dimensionRange: nil,
                fragile: fragile, disassemblyNotes: nil, disposition: plan)
        }
        func carton(_ ids: [UUID], _ n: Int = 6, id: UUID = UUID()) -> BoxProjection {
            .init(
                id: id, householdId: move.householdId, homeId: move.originHomeId, roomId: room, number: n,
                contentsSummary: note, fragile: true, captureIds: [], itemIds: ids, custodyByPoint: [:])
        }
        var board: MoveBoard {
            .init(
                move: move,
                rooms: [
                    .init(
                        id: room, householdId: move.householdId, homeId: move.originHomeId, name: roomName, kind: .other
                    ),
                    .init(
                        id: second, householdId: move.householdId, homeId: move.originHomeId, name: "Bath", kind: .other
                    ),
                ], items: items, boxes: [carton(items.map(\.id) + absent, id: box)] + extra,
                captures: images, events: Array(events.reversed()) + events)
        }
        var inspection: BoxInspection { get throws { try BoxInspection(board, boxID: box) } }
        mutating func act(_ action: MoveAction) throws { events.append(try board.record(action, context: context())) }
        mutating func tag(_ id: UUID, _ text: String) throws {
            let index = StickerIndex(board)
            var review = StickerReview(try #require(index.lines.first { $0.id.id == id }), index: index)
            review.text = text
            review.checked = true
            try act(.stickers(review))
        }
    }

    @Test func anImportedCartonAndItemWithTheSameIDStillNeedTheirOwnEvidence() throws {
        var r = Run()
        r.items = [r.item("Lamp", id: r.box)]
        try r.act(.stage(.delivery))
        var receivedBox = r
        try receivedBox.act(.condition(r.box, .box, .received, detail: nil, capture: nil))
        #expect(receivedBox.board.settledRooms.flatMap(\.items).isEmpty)
        #expect(receivedBox.board.settledRooms.flatMap(\.boxes).map(\.id) == [r.box])
        let check = try receivedBox.inspection
        #expect(check.eligible.map(\.id) == [r.box])
        var receivedItem = r
        let receipt = try receivedItem.inspection
        receivedItem.events += try receipt.checked([r.box], in: r.board, context: r.context())
        #expect(receivedItem.board.settledRooms.flatMap(\.items).map(\.id) == [r.box])
        #expect(receivedItem.board.settledRooms.flatMap(\.boxes).isEmpty)
        let counts = Reconciliation(receivedItem.board)
        #expect(counts.boxCount.received == 0 && counts.itemCount.received == 1)
        #expect(Set(counts.lines.map(\.key)).count == 2)
        let index = BoxFinder(receivedItem.board)
        #expect(index.item(r.box)?.delivery == "Received")
        #expect(index.box(r.box)?.delivery == "Not checked")
        #expect(receivedItem.board.activity.first?.title.contains("Lamp") == true)
    }

    @Test func chooseOneNameAndOneGroupWithoutTouchingTheOtherLampOrCarton() throws {
        var r = Run()
        let a = r.item("Lamp", fragile: true)
        let b = r.item("Lamp", roomID: r.second)
        let cups = r.item("Cup", 6)
        r.items = [a, cups, b]
        try r.tag(a.id, "L-007")
        try r.tag(r.box, "C-22")
        try r.act(.stage(.delivery))
        let check = try r.inspection
        let lamps = check.eligible.filter { $0.label == "Lamp" }
        #expect(lamps.map(\.title) == ["Lamp · line 1 of 2", "Lamp · line 2 of 2"])
        #expect(lamps.first { $0.id == a.id }?.stickers == ["L007"])
        #expect(lamps.first { $0.id == b.id }?.room == "Bath")
        #expect(lamps.first { $0.id == a.id }?.fragile == true)
        #expect(check.stickers == ["C22"] && check.note == "Handle up" && check.room == "Kitchen")
        #expect(check.summary([]) == "0 lines · 0 pieces")
        #expect(check.summary([a.id]) == "1 line · 1 piece")
        #expect(check.summary([cups.id]) == "1 line · 6 pieces")
        let ids: Set<UUID> = [cups.id, b.id]
        #expect(check.summary(ids) == "2 lines · 7 pieces")
        for group: Set<UUID> in [[], [a.id, r.box], [b.id, UUID()]] {
            #expect(throws: InspectionError.invalid) { try check.checked(group, in: r.board, context: r.context()) }
        }
        let proposed = try check.checked(ids, in: r.board, context: r.context())
        let start = r.board
        #expect(start.observations.isEmpty && start.settledRooms.isEmpty)
        #expect(throws: InspectionError.stale) { try check.requireApplied(proposed, checked: ids, on: start) }
        r.events.append(contentsOf: proposed)
        try check.requireApplied(proposed, checked: ids, on: r.board)
        #expect(throws: InspectionError.stale) {
            try check.requireApplied(proposed.reversed(), checked: ids, on: r.board)
        }
        #expect(throws: InspectionError.stale) { try check.checked(ids, in: r.board, context: r.context()) }
        #expect(try r.inspection.eligible.map(\.id) == [a.id])
        #expect(r.board.boxes == start.boxes)
        #expect(Reconciliation(r.board).itemCount.received == 7)
        #expect(Set(r.board.settledRooms.flatMap(\.items).map(\.id)) == ids)
        try r.act(.condition(b.id, .item, .missing, detail: nil, capture: nil))
        #expect(r.board.settledRooms.flatMap(\.items).map(\.id) == [cups.id])
        #expect(r.board.openIncidents.count == 1)
    }

    @Test func leavePartialUntouchedAndCountEstimatedOrIncompletelyTaggedLinesSeparately() throws {
        var r = Run()
        let plates = r.item("Plates", 6)
        let mugs = r.item("Cups", 3, estimated: true)
        let pins = r.item("Pins", 2)
        let clean = r.item("Basket")
        let held = r.item("Kettle")
        let claimed = r.item("Knife set", 4)
        let untouched = r.item("Box cutter")
        r.items = [plates, mugs, pins, clean, claimed, held, untouched]
        try r.act(.stage(.pickup))
        try r.tag(pins.id, "T-1")
        try r.act(
            .condition(
                plates.id, .item, .countedPickup, detail: nil, capture: nil,
                tally: .init(expected: 6, present: 3, damaged: 0, missing: 0)))
        try r.act(.condition(held.id, .item, .withheld, detail: nil, capture: nil))
        #expect(Set(try r.inspection.eligible.map(\.id)) == [clean.id, claimed.id, untouched.id])
        try r.act(.stage(.delivery))
        try r.act(
            .condition(
                claimed.id, .item, .countedDelivery, detail: "Chipped", capture: nil,
                tally: .init(expected: 4, present: 2, damaged: 1, missing: 1)))
        try r.act(.condition(untouched.id, .item, .unchecked, detail: "Unclear", capture: nil))
        let check = try r.inspection
        #expect(check.eligible.map(\.id) == [clean.id])
        #expect(check.lines.first { $0.id == mugs.id }?.approximate == true)
        #expect(check.lines.first { $0.id == untouched.id }?.skip?.contains("unchecked") == true)
        for item in r.items where item.id != clean.id {
            #expect(throws: InspectionError.invalid) {
                try check.checked([clean.id, item.id], in: r.board, context: r.context())
            }
        }
        let previous = r.board.observations
        let issues = r.board.openIncidents.map(\.id)
        r.events += try check.checked([clean.id], in: r.board, context: r.context())
        #expect(Array(r.board.observations.dropLast()) == previous)
        #expect(r.board.openIncidents.map(\.id) == issues)
        #expect(try r.inspection.eligible.isEmpty)
        try r.tag(pins.id, "T-1, T-2")
        #expect(try r.inspection.eligible.map(\.id) == [pins.id])
    }

    @Test func preserveMembershipEvenIfTheNumberOfUnavailableOrAmbiguousLinksStaysTheSame() throws {
        var r = Run()
        let free = r.item("Towel")
        let separate = r.item("Mirror")
        let disputed = r.item("Duvet")
        let gift = r.item("Gift")
        r.items = [free, separate, disputed, gift]
        try r.act(.stage(.pickup))
        r.items[3] = r.item("Gift", id: gift.id, plan: .donate)
        r.absent = [UUID()]
        r.extra = [r.carton([disputed.id], 9)]
        try r.act(.task(MoveBoard.packedKey(separate.id), done: true))
        let first = try r.inspection
        #expect(first.eligible.map(\.id) == [free.id] && first.unavailable == 1)
        r.absent = [UUID()]
        let second = try r.inspection
        #expect(first.lines == second.lines && first.unavailable == second.unavailable)
        #expect(throws: InspectionError.stale) { try first.checked([free.id], in: r.board, context: r.context()) }
        r.extra = [r.carton([disputed.id], 9)]
        let third = try r.inspection
        #expect(second.lines == third.lines)
        #expect(throws: InspectionError.stale) { try second.checked([free.id], in: r.board, context: r.context()) }
        r.extra.append(r.carton([]))
        let conflict = try r.inspection
        #expect(conflict.eligible.isEmpty && conflict.collision?.count == 2)
        #expect(throws: InspectionError.invalid) { try conflict.checked([free.id], in: r.board, context: r.context()) }
    }

    @Test func verifyBeforePhotoAndIdentityOnTheOriginalMoveAndHome() throws {
        var r = Run()
        let item = r.item("Vase")
        r.items = [item]
        let photo = UUID()
        r.images.append(
            .init(
                id: photo, householdId: r.move.householdId, homeId: r.move.originHomeId, roomId: r.room,
                moveId: r.move.id, mediaType: .jpeg, widthPx: 12, heightPx: 13, byteCount: 300,
                sha256: String(repeating: "a", count: 64), takenAt: Date(), custodyPoint: .pickup, source: .camera))
        try r.act(.condition(item.id, .item, .beforeLoading, detail: "Edge intact", capture: photo))
        let check = try r.inspection
        #expect(check.eligible.count == 1)
        for i in 0..<9 {
            var changed = r
            switch i {
            case 0: changed.images = []
            case 1: changed.roomName = "Another room"
            case 2: changed.items = [r.item("Teapot", id: item.id)]
            case 3: changed.items = [r.item("Vase", 2, id: item.id)]
            case 4: changed.note = "Another box"
            case 5: try changed.act(.condition(item.id, .item, .beforeLoading, detail: "Edge worn", capture: nil))
            default:
                let other = MoveProjection(
                    id: i == 6 ? UUID() : r.move.id, householdId: i == 7 ? UUID() : r.move.householdId,
                    originHomeId: i == 8 ? UUID() : r.move.originHomeId, destinationHomeId: r.move.destinationHomeId,
                    dateWindow: nil, captureIntent: nil)
                let board = MoveBoard(
                    move: other, items: r.items, boxes: r.board.boxes, captures: r.images, events: r.events)
                #expect(throws: InspectionError.stale) { try check.checked([item.id], in: board, context: r.context()) }
                continue
            }
            #expect(throws: InspectionError.stale) {
                try check.checked([item.id], in: changed.board, context: r.context())
            }
        }
        let batch = try check.checked([item.id], in: r.board, context: r.context())
        r.events += batch
        try check.requireApplied(batch, checked: [item.id], on: r.board)
        let latest = try #require(Reconciliation(r.board).lines.first { $0.id == item.id })
        #expect(latest.beforePhotoID == photo && latest.loaded && latest.loadingPhotoID == nil)
    }
}

extension BoxInspectionTests {
    @Test func unpackingDoesNotCountHeldBackOrConflictingLinksTwice() throws {
        var r = Run()
        let lamps = [
            r.item("Lamp", estimated: true), r.item("Lamp", roomID: r.second, fragile: true),
        ]
        let tea = r.item("Tea set", 6, fragile: true)
        let held = r.item("Hand luggage")
        let spare = r.item("Extra cord")
        let present = r.item("Tray", plan: .donate)
        r.items = lamps + [tea, held, spare, present]
        r.extra = [r.carton([lamps[0].id], 8)]
        r.absent = [UUID()]
        try r.act(.task(MoveBoard.packedKey(spare.id), done: true))
        try r.act(.stage(.pickup))
        try r.act(.condition(held.id, .item, .withheld, detail: nil, capture: nil))
        try r.act(.stage(.delivery))
        try r.act(.condition(r.box, .box, .received, detail: nil, capture: nil))
        try r.act(
            .condition(
                tea.id, .item, .countedDelivery, detail: "Chipped edge", capture: nil,
                tally: .init(expected: 6, present: 3, damaged: 1, missing: 1)))
        let index = UnpackingIndex(r.board)
        #expect(index.items.total == 9 && index.items.withheld == 1)
        #expect(index.items.unchecked == 5 && index.items.received == 3)
        #expect(index.items.damaged == 1 && index.items.missing == 1)
        #expect(index.boxes.unchecked == 1 && index.boxes.received == 1)
        let queue = index.find().rows
        #expect(queue.first?.pendingInside == 3 && queue.first?.unavailable == 2)
        #expect(queue.filter(\.carton).reduce(0) { $0 + $1.pendingInside } == 3)
        let names = index.find("lamp").rows
        #expect(Set(names.map(\.title)).count == 2)
        #expect(names.first { $0.subjectID == lamps[0].id }?.links.count == 2)
        #expect(names.first { $0.estimated }?.contents == nil)
        #expect(names.first { $0.fragile }?.contents?.id == r.box)
        #expect(index.find("kitchen lamp").rows.first?.subjectID == lamps[0].id)
        #expect(index.find("lamp bath").rows.first?.subjectID == lamps[1].id)
        #expect(index.find("tray", filter: .all).rows.isEmpty)
        #expect(index.find("hand", filter: .all).rows.count == 3) // Hand luggage and two “Handle up” labels.
        #expect(index.find("luggage").showAll && index.find("luggage", filter: .all).rows.first?.withheld == true)
        #expect(index.items.unpackingSummary.contains("1 off the load"))
        #expect(index.initialFilter(for: "luggage") == .separate)
        #expect(index.find("luggage", filter: .separate).rows.first?.withheld == true)
        #expect(index.estimated)
        #expect(index.find("cord").rows.first?.warning?.contains("separately") == true)
        #expect(index.find("cord").rows.first?.contents == nil)
        let groups = index.find(filter: .reports)
        #expect(groups.rows.count == 1)
        let row = try #require(groups.rows.first)
        #expect(row.missing == 1 && row.damaged == 1 && row.unchecked == 2 && row.subjectID == tea.id)
        #expect(r.board.settledRooms.flatMap(\.items).isEmpty)
        let review = try index.review(row, on: r.board)
        #expect(ConditionEdit(review).detail == "Chipped edge")
        #expect(try index.inspect(row, on: r.board).eligible.map(\.id) == [lamps[1].id])
    }

    @Test func aCartonWithTheSameNumberDoesNotBecomeAnUnpackingShortcut() throws {
        var r = Run()
        let kettle = r.item("Kettle")
        r.items = [kettle]
        try r.act(.stage(.delivery))
        try r.act(.condition(r.box, .box, .received, detail: nil, capture: nil))
        let start = UnpackingIndex(r.board)
        let old = try #require(start.find("Kettle").rows.first)
        r.extra = [r.carton([], 6)]
        #expect(throws: InspectionError.stale) { try start.inspect(old, on: r.board) }
        let here = HomeScreenIndex(r.board, today: .civil(Date()))
        let list = here.unpacking
        let rows = list.find("Caja #006").rows
        #expect(rows.count == 2 && Set(rows.map(\.title)).count == 2)
        #expect(rows.allSatisfy { $0.contents == nil && $0.warning != nil })
        let first = try #require(here.directory.matching("6").flatMap(\.boxes).first)
        #expect(here.title(first) == rows.first { $0.subjectID == r.box }?.title)
        let piece = try #require(list.find("Kettle").rows.first)
        #expect(piece.contents == nil && piece.links.first?.ambiguous == true)
        #expect(throws: InspectionError.stale) { try list.inspect(piece, on: r.board) }
        let review = try list.review(try #require(rows.last), on: r.board)
        #expect(ConditionEdit(review).needsCartonMatch)
    }

    @Test func aDescriptionAndAnIdenticalIDNeverCreateAMissingLinkOrTurnADonationIntoALoad() throws {
        var r = Run()
        r.items = [r.item("Tea service", id: r.box, plan: .donate)]
        try r.act(.stage(.pickup))
        try r.act(.stage(.delivery))
        try r.act(.condition(r.box, .box, .received, detail: nil, capture: nil))
        let before = UnpackingIndex(r.board)
        #expect(before.items.total == 0 && before.boxes.received == 1)
        #expect(before.find("Tea", filter: .all).rows.isEmpty)
        let b = MoveBoard(
            move: r.move, rooms: r.board.rooms, items: [r.item("Handle up")], boxes: r.board.boxes, events: r.events)
        let index = UnpackingIndex(b)
        let hits = index.find("handle", filter: .all).rows
        #expect(hits.count == 2 && hits.allSatisfy { $0.links.isEmpty && $0.contents == nil })
        #expect(index.items.unchecked == 1 && index.boxes.unchecked == 0)
    }

    @Test func anUnpackingSelectionBelongsToOneMoveAndStageAndClearsSafely() throws {
        var r = Run()
        r.items = [r.item("Light")]
        let early = UnpackingIndex(r.board)
        #expect(!early.active && early.find(filter: .all).rows.isEmpty)
        try r.act(.stage(.delivery))
        let index = UnpackingIndex(r.board)
        #expect(index.active && !index.empty && index.unchecked)
        let selection = try #require(index.find("Light").rows.first)
        #expect(index.find("Box #x").message != index.find("Box 7").message)
        #expect(index.find("Box 6", sticker: true).rows.isEmpty)
        #expect(index.find("", sticker: true).rows.isEmpty)
        #expect(index.find("999999").rows.isEmpty)
        #expect(index.find(String(repeating: "a", count: 121)).rows.isEmpty)
        #expect(index.find("Light", filter: .reports).showAll)
        let other = MoveProjection(
            id: UUID(), householdId: r.move.householdId,
            originHomeId: r.move.originHomeId, destinationHomeId: r.move.destinationHomeId, dateWindow: nil,
            captureIntent: nil)
        let arrival = try MoveBoard(move: other).record(.stage(.delivery), context: r.context())
        let second = MoveBoard(
            move: other, rooms: r.board.rooms, items: r.items, boxes: r.board.boxes, events: [arrival])
        let switched = UnpackingIndex(second)
        #expect(switched.find("Light").rows.count == 1)
        #expect(throws: CountError.stale) { try switched.review(selection, on: second) }
        #expect(throws: CountError.stale) { try index.review(selection, on: second) }
        try r.act(.stage(.pickup))
        #expect(!UnpackingIndex(r.board).active)
        #expect(throws: CountError.stale) { try index.review(selection, on: r.board) }
        try r.act(.stage(.delivery))
        #expect(throws: CountError.stale) { try index.review(selection, on: r.board) }
        let empty = UnpackingIndex(MoveBoard(move: other, events: [arrival]))
        #expect(empty.empty && empty.active && empty.find().message != index.find("Box 7").message)
    }
}
