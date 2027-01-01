import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct PackingSelectionTests {
    let home = UUID(), room = UUID(), owner = UUID(), move = UUID(), garage = UUID(), destination = UUID()
    var time: CommandContext { .init(deviceId: UUID(), hlcGenerator: HLCGenerator()) }
    func line(
        _ label: String, _ category: ItemCategory = .other, notes: String? = nil, high: Bool = false,
        roomID: UUID? = nil, id: UUID = UUID(), fragile: Bool = false, disposition: ItemDisposition = .move
    ) -> ItemProjection {
        ItemProjection(
            id: id, householdId: owner, homeId: home, roomId: roomID ?? room, label: label, category: category,
            quantity: 1, quantityIsEstimate: false,
            volumeRange: .init(lowCuFt: 0.2, highCuFt: 0.5, confidence: 0.75, method: "fixture"),
            weightRange: .init(lowLb: 1, highLb: 3, confidence: 0.7, method: "fixture"),
            dimensionRange: .init(lowIn: 3, highIn: 6, confidence: 0.75, method: "fixture"), fragile: fragile,
            disassemblyNotes: notes, disposition: disposition, highValue: high)
    }
    func board(
        _ items: [ItemProjection], boxes: [BoxProjection] = [], pickupDay: Int = 16, first: String = "Study",
        name: String = "Private Garage"
    ) -> MoveBoard {
        let date = CalendarDate(year: 2027, month: 2, day: pickupDay)
        return MoveBoard(
            move: .init(
                id: move, householdId: owner, originHomeId: home, destinationHomeId: destination,
                dateWindow: .init(earliestOn: date, latestOn: date, flexibility: .exact), captureIntent: nil),
            rooms: [
                .init(id: room, householdId: owner, homeId: home, name: first, kind: .bedroom),
                .init(id: garage, householdId: owner, homeId: home, name: name, kind: .garage),
            ],
            items: items, boxes: boxes)
    }
    func carton(_ ids: [UUID], _ contents: String? = nil) -> BoxProjection {
        .init(
            id: UUID(), householdId: owner, homeId: home, roomId: room, number: 8, contentsSummary: contents,
            fragile: false, captureIds: [], itemIds: ids)
    }
    @Test func possibleHazardsAndPersonalItemsStayOffAutomaticPlansButRemainOnTheManifest() throws {
        let withheld = [
            line("Gasolina", .kitchenware, fragile: true),
            line("Camping box", notes: "private detail, spare PROPANE tank"),
            line("Wallet"), line("ordinary label", high: true), line("family heirloom", .books),
            line("Hissing lithium battery", .electronics), line("Medical equipment"), line("Houseplant"),
        ]
        let regular = [line("Painted frame"), line("Dog bed"), line("Paint brushes"), line("Plant stand")]
        let all = board(withheld + regular)
        #expect(all.moving.count == 12 && all.needsPacking.count == 12 && all.boxes.isEmpty)
        let attention = PackingAttention(all)
        #expect(attention.lines.count == 8)
        #expect(attention.lines.first?.reasons == [.urgent, .power])
        let ids = Set(regular.map(\.id))
        var local = BoxPlanner(all)
        #expect(Set(local.checkFirst) == Set(withheld))
        let target = try #require(local.cartons.first)
        for item in withheld {
            local.assign(item.id, to: target.id)
            local.assign(item.id, to: nil, newStyle: .small)
        }
        #expect(local.loose.isEmpty)
        #expect(Set(local.cartons.flatMap { $0.contents.map(\.id) }) == ids)
        let request = try PackingRequest(all, role: .household)
        #expect(Set(request.checkFirst) == Set(withheld))
        #expect(request.count == 4)
        let wire = String(decoding: try HomerJSON.encoder.encode(request.value), as: UTF8.self)
        for item in withheld { #expect(!wire.contains(item.label)) }
        #expect(!wire.contains("private detail"))
        let reply = request.demoResponse()
        let draft = try PackingSuggestion(response: reply, request: request, board: all, runID: UUID())
        #expect(Set(draft.plan.checkFirst) == Set(withheld))
        let labels = BoxLabelPlan(all)
        #expect(throws: PackingPlanError.stale) {
            try labels.events(on: all, plan: draft.plan, reviewed: true, context: time)
        }
        let other = try PackingRequest(all, role: .household)
        #expect(throws: PackingPlanError.stale) {
            try labels.events(on: all, plan: draft.plan, request: other, reviewed: true, context: time)
        }
        let online = try labels.events(on: all, plan: draft.plan, request: request, reviewed: true, context: time)
        let offline = try labels.events(on: all, plan: local, reviewed: true, context: time)
        for events in [online, offline] {
            let linked = events.flatMap { event -> [UUID] in
                guard case .boxAdded(let box) = event.event else {
                    Issue.record("Unexpected event")
                    return []
                }
                return box.itemIds
            }
            #expect(Set(linked) == ids && linked.count == 4)
            let encoded = String(decoding: try HomerJSON.encoder.encode(events), as: UTF8.self)
            for item in withheld { #expect(!encoded.contains(item.label)) }
            #expect(!encoded.contains("private detail"))
        }
    }

    @Test func anAllExceptionRoomKeepsTheCorrectShoppingAndPackingScope() throws {
        let item = line("Tea cup", .kitchenware, fragile: false)
        let held = line("Bottle", notes: "old drain cleaner", roomID: garage, fragile: true)
        let alone = board([held])
        #expect(throws: PackingPlanError.reviewFirst) { try PackingRequest(alone, role: .household) }
        let noBox = BoxPlanner(alone)
        #expect(noBox.cartons.isEmpty && noBox.loose.isEmpty && noBox.checkFirst == [held])
        #expect(alone.packingDates.isEmpty)
        #expect(alone.supplies(cached: []).isEmpty)
        #expect(alone.moving == [held])
        let mixed = board([item, held])
        #expect(mixed.packingDates == board([item]).packingDates)
        #expect(mixed.supplies(cached: []) == board([item]).supplies(cached: []))
        #expect(throws: PackingPlanError.reviewFirst) { try PackingRequest(mixed, roomID: garage, role: .household) }
        #expect(try PackingRequest(mixed, roomID: room, role: .household).checkFirst.isEmpty)
        let excluded = board([line("Aerosol", disposition: .donate)])
        #expect(PackingAttention(excluded).lines.isEmpty)
        #expect(throws: PackingPlanError.empty) { try PackingRequest(excluded, role: .household) }
    }

    @Test func editsInvalidateTheOriginalLocalAndOnlineSelection() throws {
        let original = line("Blue tin")
        let sleep = line("Propane tank", roomID: garage)
        let source = board([original, sleep])
        let request = try PackingRequest(source, role: .household)
        let draft = BoxPlanner(source)
        let single = try PackingRequest(source, roomID: room, role: .household)
        for changed in [
            board([line("Blue tin", notes: "fuel", id: original.id), sleep]),
            board([line("Blue tin", high: true, id: original.id), sleep]),
            board([line("Gas can", id: original.id), sleep]), board([sleep]),
            board([line("Blue tin", .decor, id: original.id), sleep]),
            board([line("Blue tin", roomID: garage, id: original.id), sleep]),
            board([original, sleep], boxes: [carton([original.id])]),
            board([original, sleep], pickupDay: 18), board([original, sleep], first: "Updated"),
        ] {
            #expect(throws: PackingPlanError.stale) { try request.validate(against: changed) }
            #expect(throws: PackingPlanError.stale) { try single.validate(against: changed) }
            #expect(throws: MoveInputError.reference) {
                try draft.commit(to: changed, reviewedWarnings: true, context: time)
            }
        }
        let otherRoom = board([original])
        try single.validate(against: otherRoom)
        #expect(throws: PackingPlanError.stale) { try request.validate(against: otherRoom) }
    }

    @Test func aChangeOfHouseholdOrPackingResponsibilitiesVoidsTheOriginalSuggestion() throws {
        let day = CalendarDate(year: 2027, month: 1, day: 27)
        let start = board([line("Tea cup", .kitchenware)])
        let request = try PackingRequest(start, role: .household)
        let plan = BoxPlanner(start)
        let other = MoveBoard(
            move: .init(
                id: move, householdId: UUID(), originHomeId: home, destinationHomeId: destination,
                dateWindow: start.pickup, captureIntent: nil), rooms: start.rooms, items: start.items)
        #expect(throws: PackingPlanError.stale) { try request.validate(against: other) }
        #expect(throws: MoveInputError.reference) {
            try plan.commit(to: other, reviewedWarnings: true, context: time)
        }
        let task = try #require(start.packingDates.first?.taskKey)
        for role in MovePlanSelectedPacking.allKnown {
            let change = try start.record(.plan(.professional, role, .timing, offer: nil), context: time)
            let next = MoveBoard(move: start.move, rooms: start.rooms, items: start.items, events: [change])
            #expect(throws: PackingPlanError.stale) { try request.validate(against: next) }
            #expect(throws: MoveInputError.reference) {
                try plan.commit(to: next, reviewedWarnings: true, context: time)
            }
            let dates = next.schedule(today: day)
            #expect(next.packingDates.isEmpty == (role == .mover))
            #expect(dates.contains { $0.id == "supplies" } == (role != .mover))
            if role != .mover {
                let job = try #require(dates.first { $0.id == task })
                #expect(job.title == (role == .shared ? "Pack your part of Study" : "Pack Study"))
            }
        }
        let separate = board([line("Hissing battery")])
        let dates = separate.schedule(today: day)
        #expect(dates.first { $0.id == "supplies" }?.title == "Check restrictions before buying supplies")
        #expect(!dates.contains { $0.id == task })
    }

    @Test func aPreexistingLabelDoesNotConcealConflictingContents() {
        let cell = line("Battery")
        let book = line("Book", .books)
        let other = line("Bottle", notes: "Fuel")
        let box = carton([cell.id, book.id, other.id], "Keys")
        let load = board([cell, book, other], boxes: [box])
        #expect(load.boxes[0].itemIds.count == 3)
        let warning = PackingAttention(load)
        #expect(warning.lines.count == 1 && warning.lines.first?.id == .box(box.id))
        #expect(warning.lines.first?.reasons == [.chemical, .power, .essential])
        #expect(box.packingReasons(items: load.items) == warning.lines.first?.reasons)
        let camera = CartonSharing(load.items)
        #expect(camera.hiddenCount == 2)
        #expect(camera.entries.map(\.label) == ["Book"])
        #expect(camera.entries.map(\.ref) == [1])
        #expect(camera.ids == [book.id])
        #expect(load.needsPacking.isEmpty)
        let handout = CrewBriefing.text(.init(items: load.items, boxes: [box], roomsById: [:], destinationAddress: nil))
        #expect(handout.contains("Partial list"))
        for detail in ["Battery", "Fuel", "Keys", "Bottle", "Box 8", "Chemicals"] {
            #expect(!handout.contains(detail))
        }
    }

    @Test func localStepsFollowTheHouseholdsRoleAndDoNotEncourageBoxingPossibleHazards() {
        for held in [
            line("Fireworks", .kitchenware, fragile: true), line("TV", .electronics, notes: "Battery is smoking"),
            line("Teddy", high: true),
        ] {
            for role: MovePlanSelectedPacking? in [.mover, .household, .shared, nil] {
                let steps = PackingBasics.steps(for: held, role: role)
                #expect(steps.first == PackingWords().advice(held.packingReasons[0]))
                #expect(!steps.joined().contains("Pad"))
                #expect(!steps.joined().contains("Label the"))
                #expect(!steps.joined().contains("condition first"))
            }
        }
        for (item, word) in [
            (line("Mirror"), "corners"), (line("Bedside lamp"), "shade"), (line("Monitor"), "display"),
            (line("Plates"), "dividers"), (line("Guides", .books), "spines"), (line("Hutch", .furniture), "doorways"),
            (line("Coats", .clothing), "drawer"),
        ] {
            let steps = PackingBasics.steps(for: item, role: .household).joined(separator: " ")
            #expect(steps.contains(word))
            #expect(steps.contains("longest side"))
            let crew = PackingBasics.steps(for: item, role: .mover)
            #expect(crew.joined().contains("inspection"))
            #expect(!crew.joined().contains("before sealing"))
            #expect(PackingBasics.steps(for: item, role: .shared).first?.hasPrefix("Agree") == true)
            #expect(PackingBasics.steps(for: item).first?.hasPrefix("Decide") == true)
        }
    }
}
