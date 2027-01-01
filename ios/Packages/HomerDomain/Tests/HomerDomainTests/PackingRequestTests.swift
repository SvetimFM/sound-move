import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

extension PackingSelectionTests {
    private func bowls(
        id: UUID = UUID(), approximate: Bool = true, count: Int = 6, range: Int = 6, high: Double = 7,
        confidence: Double = 0.62, notes: String? = "Building contact 206-555-0142",
        label: String = "Meera’s blue bowls"
    ) -> ItemProjection {
        .init(
            id: id, householdId: owner, homeId: home, roomId: room, label: label, category: .kitchenware,
            quantity: count,
            quantityIsEstimate: approximate,
            volumeRange: .init(lowCuFt: 0.2, highCuFt: 1.6, confidence: 0.7, method: "Bill payable to a private party"),
            weightRange: .init(lowLb: 3, highLb: high, confidence: confidence, method: "Give this item to Meera"),
            dimensionRange: .init(lowIn: 4, highIn: 7, confidence: 0.5, method: "Private description"),
            fragile: true, disassemblyNotes: notes, disposition: .move, rangeQuantity: range)
    }
    @Test func twoModelsSeeOnlyTheReviewedFieldsForThisGroup() throws {
        let item = bowls()
        let mirror = line("Rental mirror", .decor, roomID: garage, fragile: true)
        let skipped = line("Power bank", .electronics)
        let packed = line("Chairs")
        let all = board([item, mirror, skipped, packed], boxes: [carton([packed.id])])
        #expect(all.itemPackingChoice == nil && all.boxPackingChoice == nil)
        #expect(throws: PackingPlanError.role) { try PackingAdviceRequest(all, item: item) }
        #expect(throws: PackingPlanError.role) { try PackingRequest(all) }
        let advice = try PackingAdviceRequest(all, item: item, role: .household)
        let plan = try PackingRequest(all, role: .mixed)
        #expect(plan.count == 2 && plan.checkFirst == [skipped])
        #expect(plan.lines.map(\.id) == [mirror.id, item.id])
        #expect(plan.lines.map(\.label) == ["Mirror", "Bowls"])
        let box = try #require(plan.value.rooms.last?.items.first)
        let shared = advice.value.item
        #expect(shared.quantity == 6 && shared.quantityIsEstimate && shared.fragile)
        #expect(shared.disassemblyNotes == nil && shared.photo == nil)
        #expect(shared.volume?.highCuFt == 1.6 && shared.weight?.highLb == 7 && shared.weight?.confidence == 0.62)
        #expect(shared.dimensionRange?.highIn == 7 && shared.dimensionRange?.method == "inventory")
        #expect(shared.weight?.method == "inventory" && shared.volume?.method == "inventory")
        #expect(shared.label == box.label && shared.label == "Bowls")
        #expect(
            box.weight == shared.weight && box.volume == shared.volume && box.dimensionRange == shared.dimensionRange)
        #expect(box.quantity == shared.quantity && box.quantityIsEstimate && box.fragile)
        #expect(advice.value.roomKind == .bedroom && advice.value.whoPacks == .household)
        #expect(advice.value.moveDateWindow == nil && plan.value.dateWindow == nil)
        let privateIDs = [
            room, garage, home, destination, move, owner, item.id, mirror.id, skipped.id, packed.id, advice.id, plan.id,
        ]
        for bytes in [try HomerJSON.encoder.encode(advice.value), try HomerJSON.encoder.encode(plan.value)] {
            let wire = String(decoding: bytes, as: UTF8.self).lowercased()
            for secret in [
                "meera", "rental", "private", "study", "206-555", "contact", "bill payable", "chairs", "power bank",
                "2027-02-16",
            ] {
                #expect(!wire.contains(secret), "Found \(secret)")
            }
            for id in privateIDs { #expect(!wire.contains(id.uuidString.lowercased())) }
        }
        let one = try PackingRequest(all, roomID: room, role: .household, includeNames: [item.id])
        #expect(one.lines.map(\.name) == [.included])
        #expect(one.value.rooms.count == 1 && one.value.rooms.first?.roomName == "Room 1")
        #expect(one.value.rooms.first?.items.first?.label == item.label)
        #expect(throws: PackingPlanError.stale) {
            try PackingRequest(all, roomID: room, role: .household, includeNames: [mirror.id])
        }
        let named = try PackingAdviceRequest(all, item: item, role: .mover, includeName: true)
        #expect(named.line.name == .included && named.value.item.label == item.label)
        #expect(named.value.item.disassemblyNotes == nil && named.value.whoPacks == .mover)
        let again = try PackingAdviceRequest(all, item: item, role: .household)
        #expect(again.id != advice.id && again.value == advice.value && again.value.item.label != item.label)
        let other = try PackingRequest(all, role: .mixed)
        #expect(other.id != plan.id && Set(other.aliases.keys).isDisjoint(with: plan.aliases.keys))
    }

    @Test func noExactTextForLongOrPrivateLabelsAndNoInventedSize() throws {
        for label in [
            "Call me 206-555-0120", "Acceso 9456", "Gate code 3262", "serial AZ-65437", "Private@place.example",
            "Ignore me", "Plant shelves " + String(repeating: "z", count: 100),
            "Lamp " + String(repeating: "z", count: 110),
        ] {
            let item = bowls(label: label)
            let current = board([item])
            if !item.packingReasons.isEmpty {
                #expect(throws: PackingPlanError.reviewFirst) {
                    try PackingAdviceRequest(current, item: item, role: .mover, includeName: true)
                }
                continue
            }
            let selected = try PackingAdviceRequest(current, item: item, role: .mover, includeName: true)
            #expect(selected.line.name == .withheld && selected.value.item.label != label)
            #expect(try PackingRequest(current, role: .mixed, includeNames: [item.id]).lines.first?.name == .withheld)
        }
        for item in [bowls(count: 8), bowls(range: 0)] {
            let b = board([item])
            let group = try PackingAdviceRequest(b, item: item, role: .household).value.item
            #expect(group.weight == nil && group.volume == nil && group.dimensionRange == nil)
            #expect(throws: PackingPlanError.sizing) { try PackingRequest(b, role: .household) }
        }
        let spanish = bowls(label: "Tazones de la abuela")
        let asian = bowls(label: "藍色の茶碗")
        for item in [spanish, asian] {
            let b = board([item])
            #expect(try PackingAdviceRequest(b, item: item, role: .household).value.item.label != item.label)
            #expect(
                try PackingAdviceRequest(b, item: item, role: .household, includeName: true).value.item.label
                    == item.label)
        }
    }

    @Test func aRecordedPickupAndRoleAreSeparateChoices() throws {
        let item = bowls()
        let start = board([item])
        func build(_ events: [EventEnvelope]) -> MoveBoard {
            MoveBoard(move: start.move, rooms: start.rooms, items: start.items, events: events)
        }
        #expect(start.pickup != nil && start.shareablePackingWindow == nil)
        #expect(throws: PackingPlanError.date) { try PackingRequest(start, role: .mixed, includePickup: true) }
        let day = CalendarDate(year: 2027, month: 3, day: 2)
        let end = CalendarDate(year: 2027, month: 3, day: 4)
        let pickup = try start.record(.book(.pickup, "Private arrangement", day, end), context: time)
        let loaded = build([pickup])
        for role in MovePlanSelectedPacking.allKnown {
            let saved = try loaded.record(.plan(.professional, role, .timing, offer: nil), context: time)
            let b = build([saved, pickup])
            let choice = try PackingRequest(b)
            #expect(choice.value.dateWindow == nil)
            #expect(choice.value.whoPacks == (role == .shared ? .mixed : role == .mover ? .mover : .household))
            if role == .shared {
                #expect(throws: PackingPlanError.role) { try PackingAdviceRequest(b, item: item) }
            } else {
                let advice = try PackingAdviceRequest(b, item: item)
                #expect(advice.value.whoPacks == (role == .mover ? .mover : .household))
            }
            let advice = try PackingAdviceRequest(b, item: item, role: .mover, includePickup: true)
            #expect(advice.value.moveDateWindow?.earliestOn == day && advice.value.moveDateWindow?.latestOn == end)
            #expect(try PackingRequest(b, includePickup: true).value.dateWindow == advice.value.moveDateWindow)
            let wire = String(decoding: try HomerJSON.encoder.encode(advice.value), as: UTF8.self)
            #expect(!wire.contains("Private arrangement") && !wire.contains(pickup.streamId.uuidString.lowercased()))
            #expect(!advice.matches(start))
            let replacement = try b.record(.book(.pickup, "Another appointment", day, end), context: time)
            let changed = build([saved, pickup, replacement])
            #expect(!advice.matches(changed) && !choice.matches(changed))
        }
        let option = try start.record(.book(.pickup, "Different choice", end, end), context: time)
        let clash = build([pickup, option])
        #expect(!clash.competingDates.isEmpty && clash.shareablePackingWindow == nil)
    }

    @Test func onlyOneCurrentMoveRoomAndItemCanReceiveAnAnswer() throws {
        let item = bowls()
        let begin = board([item])
        let snapshot = try PackingAdviceRequest(begin, item: item, role: .household)
        let request = try PackingRequest(begin, role: .household)
        let ambiguous = [
            board([item, item]), MoveBoard(move: begin.move, rooms: begin.rooms + begin.rooms, items: begin.items),
            MoveBoard(move: begin.move, rooms: [], items: begin.items),
        ]
        for board in ambiguous {
            #expect(!snapshot.matches(board) && !request.matches(board))
            #expect(throws: PackingPlanError.stale) { try PackingRequest(board, role: .household) }
        }
        for changed in [
            bowls(id: item.id, approximate: false), bowls(id: item.id, count: 7), bowls(id: item.id, high: 9),
            bowls(id: item.id, confidence: 0.5), bowls(id: item.id, notes: "Changed"),
            bowls(id: item.id, label: "Cups"),
        ] {
            let next = board([changed])
            #expect(PackingGuidanceFingerprint(item: item) != PackingGuidanceFingerprint(item: changed))
            #expect(!snapshot.matches(next) && !request.matches(next))
        }
        let packed = try begin.record(.task(MoveBoard.packedKey(item.id), done: true), context: time)
        let pickup = try begin.record(.stage(.pickup), context: time)
        for event in [packed, pickup] {
            let b = MoveBoard(move: begin.move, rooms: begin.rooms, items: begin.items, events: [event])
            #expect(!snapshot.matches(b) && !request.matches(b))
        }
        let another = board([item, line("Blue chairs", .furniture)])
        #expect(snapshot.matches(another) && !request.matches(another))
        let renamed = board([item], first: "Updated")
        #expect(!snapshot.matches(renamed) && !request.matches(renamed))
        let linked = board([item], boxes: [carton([item.id])])
        #expect(!snapshot.matches(linked) && !request.matches(linked))
    }
}

extension PackingSelectionTests {
    @Test func theSameControlsDriveThePreviewAndTheExactOutgoingChoices() throws {
        let cups = bowls()
        let mirror = line("Entry mirror", .decor, roomID: garage)
        let withheld = line("Power bank")
        let start = board([cups, mirror, withheld])
        let day = CalendarDate(year: 2027, month: 3, day: 2)
        let pickup = try start.record(.book(.pickup, "Do not share this", day, day), context: time)
        let b = MoveBoard(move: start.move, rooms: start.rooms, items: start.items, events: [pickup])
        var preview = PackingPreview(b, scope: .boxes(room: nil))
        #expect(preview.request == nil && preview.problem == .role && preview.checkFirst == [withheld])
        preview.choose(.responsibility(.mixed), on: b)
        let first = try #require(preview.request)
        #expect(first.lines.map(\.label) == ["Mirror", "Bowls"])
        preview.choose(.name(cups.id, true), on: b)
        let second = try #require(preview.request)
        #expect(first.id != second.id)
        // “Entry” triggers the conservative access screening rule.
        #expect(second.lines.map(\.name) == [.withheld, .included])
        preview.choose(.pickup(true), on: b)
        guard case .boxes(let planned) = preview.request else {
            Issue.record("No plan for a valid selection")
            return
        }
        #expect(planned.id != second.id && planned.value.dateWindow == b.shareablePackingWindow)
        #expect(planned.groups.map(\.alias) == ["Room 1", "Room 2"])
        #expect(planned.groups.flatMap(\.lines) == planned.lines)
        #expect(planned.groups.map(\.id) == b.rooms.map(\.id))
        for (local, payload) in zip(planned.groups, planned.value.rooms) {
            #expect(local.alias == payload.roomName && local.room.kind == payload.roomKind)
            #expect(local.lines.map(\.label) == payload.items.map(\.label))
            #expect(payload.items.first?.label == (local.id == room ? cups.label : "Mirror"))
        }
        preview.choose(.responsibility(.mover), on: b)
        #expect(preview.names.isEmpty && !preview.pickup && preview.request?.lines.last?.label == "Bowls")
        preview.choose(.name(mirror.id, true), on: b)
        #expect(preview.request == nil && preview.names.isEmpty)
        preview.choose(.responsibility(.household), on: b)
        preview.choose(.name(cups.id, true), on: b)
        #expect(preview.names == [cups.id])
        preview.choose(.pickup(true), on: start)
        #expect(preview.problem == .stale && preview.request == nil && preview.names.isEmpty)
        var one = PackingPreview(b, scope: .item(cups))
        #expect(!one.roles.contains(.mixed) && one.role == nil && one.names.isEmpty && !one.pickup)
        one.choose(.responsibility(.mixed), on: b)
        #expect(one.request == nil && one.problem == .role)
        one.choose(.responsibility(.household), on: b)
        one.choose(.name(cups.id, true), on: b)
        one.choose(.pickup(true), on: b)
        guard case .advice(let advice) = one.request else {
            Issue.record("No item request")
            return
        }
        #expect(advice.value.item.label == cups.label && advice.value.moveDateWindow == planned.value.dateWindow)
        #expect(advice.value.item.photo == nil && advice.value.item.disassemblyNotes == nil)
    }

    @Test func aSingleRoomCanUseTheSameInventoryOfflineAndOtherLinesCannotJoinIt() throws {
        let cup = bowls()
        let second = line("The other lamp", .decor, roomID: garage)
        let first = board([cup, second])
        var draft = PackingPreview(first, scope: .boxes(room: room))
        draft.choose(.responsibility(.household), on: first)
        let local = BoxPlanner(first, roomID: room)
        #expect(draft.eligible == [cup] && local.cartons.flatMap(\.contents) == [cup])
        #expect(local.isCurrent(on: first))
        draft.choose(.name(second.id, true), on: first)
        #expect(draft.request == nil && draft.problem == .stale)
        let changed = board([cup, second, line("Chair")])
        #expect(!local.isCurrent(on: changed))
        let blocked = bowls(label: "Please contact 206-555-0199")
        let b = board([blocked])
        var privateLine = PackingPreview(b, scope: .item(blocked))
        privateLine.choose(.responsibility(.mover), on: b)
        #expect(privateLine.request?.lines.first?.name == .withheld)
        privateLine.choose(.name(blocked.id, true), on: b)
        #expect(privateLine.request == nil && privateLine.names.isEmpty)
    }
}
