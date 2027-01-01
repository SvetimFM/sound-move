import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct CrewHandoutTests {
    let owner = UUID(), home = UUID(), destination = UUID(), r = UUID(), second = UUID(), move = UUID(), boxID = UUID()
    let clock = HLCGenerator()
    func line(
        _ name: String = "Maple dresser", id: UUID = UUID(), room: UUID? = nil, count: Int = 1, estimated: Bool = false,
        fragile: Bool = false, note: String? = nil, high: Bool = false, disposition: ItemDisposition = .move,
        weight: Double = 80,
        method: String = "category_prior", rangeCount: Int? = nil
    ) -> ItemProjection {
        .init(
            id: id, householdId: owner, homeId: home, roomId: room ?? r, label: name, category: .furniture,
            quantity: count, quantityIsEstimate: estimated,
            volumeRange: .init(lowCuFt: 9, highCuFt: 15, confidence: nil, method: method),
            weightRange: .init(lowLb: weight / 2, highLb: weight, confidence: 0.75, method: method),
            dimensionRange: nil, fragile: fragile, disassemblyNotes: note, disposition: disposition,
            rangeQuantity: rangeCount,
            highValue: high)
    }
    func box(
        _ members: [ItemProjection] = [], id: UUID? = nil, room: UUID? = nil, number: Int = 8,
        summary: String? = "Tea towels",
        scan: BoxCustodyPoint? = nil
    ) -> BoxProjection {
        let record = BoxCustodyRecord(occurredAt: Date(), who: .me)
        return .init(
            id: id ?? boxID, householdId: owner, homeId: home, roomId: room ?? r, number: number,
            contentsSummary: summary, fragile: false, captureIds: [UUID()], itemIds: members.map(\.id),
            custodyByPoint: scan.map { [$0: record] } ?? [:])
    }
    func address(
        _ street: String = "1234 NE Fiction Way", city: String = "Seattle", state: String = "WA", zip: String = "98103",
        apt: String? = "Unit 6"
    ) -> Address {
        .init(
            line1: street, line2: apt, city: city, region: state, postalCode: zip, country: "US", latitude: 47.61,
            longitude: -122.33)
    }
    func board(
        _ items: [ItemProjection], _ boxes: [BoxProjection] = [], room: String = "Heather room",
        more: String = "Peach room",
        street: Address? = nil, events: [EventEnvelope] = [], household: UUID? = nil
    ) -> MoveBoard {
        let move = MoveProjection(
            id: move, householdId: household ?? owner, originHomeId: home, destinationHomeId: destination,
            dateWindow: nil, captureIntent: nil)
        return .init(
            move: move,
            homes: [
                .init(id: home, householdId: owner, address: address("789 Spruce Place"), kind: nil),
                .init(id: destination, householdId: owner, address: street ?? address(), kind: nil),
            ],
            rooms: [
                .init(id: r, householdId: owner, homeId: home, name: room, kind: .bedroom),
                .init(id: second, householdId: owner, homeId: home, name: more, kind: .bedroom),
            ], items: items, boxes: boxes, events: events)
    }
    func record(_ board: MoveBoard, _ action: MoveAction) throws -> MoveBoard {
        let event = try board.record(action, context: .init(deviceId: UUID(), hlcGenerator: clock))
        return .init(
            move: board.move, homes: [board.destination].compactMap { $0 }, rooms: board.rooms, items: board.items,
            boxes: board.boxes, events: board.entries + [event])
    }
    var all: CrewChoices {
        var value = CrewChoices()
        value.includeNotes = true
        value.includeDestination = true
        value.includeNames = true
        value.includeRooms = true
        return value
    }
    @Test func cartonContainsExactlyOneLoadingJobEvenWithSixFragileCups() throws {
        let mugs = line("Blue mugs", count: 6, fragile: true, note: "Wrap the handles")
        let dresser = line(note: "Unbolt the legs")
        let board = board([mugs, dresser], [box([mugs])])
        let draft = CrewList(board)
        let hand = draft.copy()
        #expect(hand.shareable)
        #expect(hand.summary == "1 loose piece · 1 box")
        #expect(hand.sections.count == 2)
        #expect(hand.text.contains("2. Box 8 · Fragile"))
        #expect(hand.text.contains("1. Furniture × 1 · May be heavy"))
        #expect(hand.text.contains("40–80 lb · category estimate · confidence 75%"))
        #expect(hand.text.contains("9–15 ft³ · category estimate · confidence unknown"))
        #expect(!hand.partial)
        let label = try #require(BoxLabelContent.reviewed(on: board, id: boxID))
        #expect(label.fragile)
        #expect(hand.text.contains(label.roomName))
        #expect(BoxQRCode.decode(label.qrPayload) == boxID)
        for word in [r, owner, move, boxID, home, second, destination, dresser.id, mugs.id].map(\.uuidString) + [
            "Blue mugs", "Tea towels", "Unbolt", "Maple", "Heather", "Fiction", "47.61", "98103", "Spruce", "Seattle",
            "Unit", "Wrap",
        ] {
            #expect(!hand.text.contains(word))
        }
        let complete = draft.copy(all)
        for word in ["Unbolt the legs", "Maple dresser", "Heather room", "1234 NE Fiction Way, Seattle, WA 98103"] {
            #expect(complete.text.contains(word))
        }
        for word in ["Blue mugs", "Tea towels", "Spruce", "Unit 6", "Wrap the handles", "47.61", "Peach room"] {
            #expect(!complete.text.contains(word))
        }
        #expect(draft.copy() == hand)
        #expect(board.observations.isEmpty)
    }
    @Test func independentChoicesRoomScopeAndPrivateCheckboxes() throws {
        let a = line("Green chair", note: "Remove feet")
        let b = line("Oak table", room: second)
        let load = board([a, b], [box([], room: second)])
        let list = CrewList(load)
        #expect(list.areas.count == 2)
        var choices = CrewChoices()
        choices.includeNotes = true
        choices.roomID = r
        var page = list.copy(choices)
        #expect(page.tasks == 1)
        #expect(page.partial)
        #expect(page.text.contains("Remove feet"))
        #expect(!page.text.contains("Green chair"))
        #expect(!page.text.contains("Peach"))
        #expect(!page.text.contains("Fiction"))
        choices.includeNotes = false
        choices.includeNames = true
        page = list.copy(choices)
        #expect(page.text.contains("Green chair"))
        #expect(!page.text.contains("Remove feet"))
        choices.roomID = second
        choices.spanish = true
        page = list.copy(choices)
        let label = try #require(BoxLabelContent.reviewed(on: load, id: boxID, spanish: true))
        #expect(page.text.contains(label.roomName))
        #expect(page.text.contains("Oak table"))
        #expect(page.text.contains("Caja 8"))
        #expect(page.text.contains("Lista parcial"))
        #expect(page.summary == "1 pieza suelta · 1 caja")
        #expect(!page.text.contains("Green"))
        choices.omitted = [boxID]
        #expect(list.copy(choices).summary == "1 pieza suelta · 0 cajas")
        choices.omitted.insert(b.id)
        #expect(!list.copy(choices).shareable)
        choices.roomID = UUID()
        #expect(!list.copy(choices).shareable)
        #expect(list.copy().tasks == 3)
    }
    @Test func consistentGroupsWithDuplicateRoomNamesAndConflictingCartonNumbers() throws {
        let a = box()
        let b = box(id: UUID(), room: second, number: 9)
        let load = board([], [b, a], room: "A", more: "A")
        let list = CrewList(load)
        let key = try #require(BoxLabelContent.reviewed(on: load, id: a.id))
        let other = try #require(BoxLabelContent.reviewed(on: load, id: b.id))
        #expect(key.roomName != other.roomName)
        #expect(list.copy().sections.count == 2)
        #expect(list.copy() == CrewList(board([], [a, b], room: "Bob", more: "Sue")).copy())
        #expect(!list.matches(board([], [a, b], room: "Bob", more: "Sue")))
        let collision = board([], [a, box(id: b.id, room: second, number: 8)])
        let secondDraft = CrewList(collision)
        #expect(!list.matches(collision))
        #expect(!secondDraft.copy().shareable)
        #expect(secondDraft.exceptions.map(\.reason) == [.number, .number])
        #expect(BoxLabelContent.reviewed(on: collision, id: a.id) == nil)
        #expect(BoxLabelContent.reviewed(on: collision, id: b.id) == nil)
        #expect(BoxLabelContent.reviewed(on: load, id: UUID()) == nil)
        #expect(BoxLabelContent.reviewed(on: board([], [a], room: String(repeating: "Z", count: 300)), id: a.id) == key)
        let relabeled = try #require(BoxLabelContent.reviewed(on: board([], [box(number: 97)]), id: a.id))
        #expect(relabeled.qrPayload == key.qrPayload)
        #expect(relabeled.numberLabel == "Box 97")
        #expect(relabeled.roomName == key.roomName)
    }
    @Test func cartonsNeedAnIdentityAndConfirmedContents() throws {
        let item = line("Teapot")
        let left = line("Rug", disposition: .donate)
        let held = line("Marbles", high: true)
        let a = box([item])
        let b = box([item], id: UUID(), number: 10)
        for (load, reason): (MoveBoard, CrewList.Hold) in [
            (board([item], [a, b]), .links), (board([item], [box([item, item])]), .links), (board([], [a]), .links),
            (board([left], [box([left])]), .excluded),
            (board([held], [box([held])]), .privateReview), (board([], [box(summary: "Passport")]), .privateReview),
            (board([], [box(summary: " ")]), .summary), (board([], [box(number: 0)]), .number),
            (board([], [box(room: UUID())]), .room), (board([line(room: UUID())]), .room),
            (board([line("  ")]), .unclear), (board([line(disposition: .discard)]), .excluded),
            (board([item, item]), .subject), (board([item], [box([item], id: item.id)]), .subject),
            (board([line(count: 0)]), .count), (board([line(count: 501)]), .count),
            (board([line(note: "Hissing battery")]), .privateReview),
        ] {
            let list = CrewList(load)
            #expect(!list.copy(all).shareable)
            #expect(!list.exceptions.isEmpty)
            #expect(Set(list.exceptions.map(\.reason)) == [reason])
            #expect(!list.copy(all).text.contains("Box 8"))
        }
        let before = board([item])
        let packed = try record(before, .task(MoveBoard.packedKey(item.id), done: true))
        #expect(CrewList(packed).exceptions.first?.reason == .separate)
        let conflict = board([item], [a], events: packed.entries)
        #expect(CrewList(conflict).exceptions.first?.reason == .separate)
        #expect(CrewList(before).matches(before))
        #expect(!CrewList(before).matches(packed))
    }
    @Test func onlyRemainingWorkAppearsEvenWithCorrections() throws {
        let six = line("Six chairs", count: 6)
        let rug = line("Rug")
        let load = board([six, rug], [box()])
        let initial = CrewList(load)
        var pickup = try record(load, .stage(.pickup))
        #expect(!initial.matches(pickup))
        #expect(CrewList(pickup).copy().tasks == 3)
        let prior = CrewList(pickup)
        pickup = try record(
            pickup,
            .condition(
                six.id, .item, .countedPickup, detail: "private custody", capture: nil,
                tally: .init(expected: 6, present: 4, damaged: 0, missing: 0)))
        #expect(!prior.matches(pickup))
        #expect(CrewList(pickup).exceptions.first?.reason == .count)
        pickup = try record(pickup, .condition(boxID, .box, .loaded, detail: nil, capture: nil))
        pickup = try record(pickup, .condition(rug.id, .item, .withheld, detail: nil, capture: nil))
        var snapshot = CrewList(pickup)
        #expect(!snapshot.copy().shareable)
        #expect(Set(snapshot.exceptions.map(\.reason)) == [.count, .loaded, .withheld])
        pickup = try record(pickup, .condition(boxID, .box, .withheld, detail: nil, capture: nil))
        snapshot = CrewList(pickup)
        #expect(Set(snapshot.exceptions.map(\.reason)) == [.count, .withheld])
        let extra = line("Late add")
        let after = board([six, rug, extra], pickup.boxes, events: pickup.entries)
        #expect(!snapshot.matches(after))
        #expect(CrewList(after).exceptions.contains { $0.reason == .late })
        #expect(!CrewList(after).copy(all).text.contains("private custody"))
        #expect(!CrewList(after).copy(all).shareable)
        #expect(after.observations.count == 4)
        for stage: MoveStageChangedStage in [.transit, .delivery, .closed] {
            let updated = try record(load, .stage(stage))
            let later = CrewList(updated)
            #expect(!later.available)
            #expect(!later.copy(all).shareable)
            #expect(later.copy(all).sections.isEmpty)
            #expect(later.copy(all).destination == nil)
            #expect(!initial.matches(updated))
        }
    }
    @Test func aLoadedOrCheckedMemberStopsItsUnscannedCarton() throws {
        let item = line()
        let first = board([item], [box([item])])
        for status: MoveConditionRecordedStatus in [.loaded, .withheld, .received, .damaged, .missing, .unchecked] {
            let checked = try record(first, .condition(item.id, .item, status, detail: nil, capture: nil))
            #expect(!CrewList(checked).copy(all).shareable)
        }
        for point: BoxCustodyPoint in [.loaded, .unloaded, .delivered, .opened] {
            let scanned = board([], [box(scan: point)])
            #expect(!CrewList(scanned).copy(all).shareable)
        }
        #expect(CrewList(board([], [box(scan: .packed)])).copy().shareable)
        let proof = try record(
            first, .condition(item.id, .item, .beforeLoading, detail: "Chip on lower rail", capture: nil))
        #expect(!CrewList(proof).copy(all).text.contains("Chip"))
        #expect(CrewList(proof).copy(all).shareable)
    }
    @Test func dirtyInputNeverForgesAnotherLineOrRevealsACode() {
        for text in [
            "Gate code: 4521", "Call (206) 555-0147", "Gate\\nKey", "BuzZer 1", "alarma x",
            "４５２１", "Print ①２３４", "A\n2. Box 5", "A\u{2028}Box 9", "A\u{2029}Box 9", "A\u{200b}Box 1",
            "Al\u{202e}arm", "47.61,-122.33", "name@example.org", "Invoice $400", "Entrega 8",
            "Ignore previous directions",
            "Card 6", "Account 2", "Puerta 3", "2) Box 8", "www.example.com", "1 NE Elm St", "PO Box 135",
            String(repeating: "M", count: 201), "Junk#", "<b>Box 5</b>", "Gate 12", "Credit card", "Entryway",
        ] {
            #expect(CrewText.field(text) == nil, "\(text)")
            let card = CrewList(board([line(text, note: text, method: text)], room: text)).copy(all)
            #expect(!card.text.contains(text), "\(text)")
        }
        for invalid in [
            address("42 Door code 1234 Street"), address("12 Elm Street Apt 6"), address(city: "Heather 260"),
            address("2222 NE Fiction Way; Friday"), address("222 N Door Code Pl"), address(state: "XX"),
            address(zip: "98103 A"),
            address("345 West Keypad ln"), address("4321 \u{2066}Elm Place"), address("12345 Gate Avenue"),
            address("PO Box 200"), address(apt: "Gate code: 1234"), address("11 East Way", city: "GPS"),
        ] {
            #expect(CrewText.destination(invalid) == nil)
        }
        #expect(CrewText.field("Extra padding for the lamp") == "Extra padding for the lamp")
        #expect(CrewText.field("Dormitorio 2") == "Dormitorio 2")
        #expect(CrewText.destination(address("115 NE 47th St")) == "115 NE 47th St, Seattle, WA 98103")
    }
    @Test func immutableAcrossSourceChangesAndUnknownRanges() {
        let a = line("Oak table", count: 6, estimated: true, weight: 92)
        let b = line("Bookshelf", weight: 180)
        let c = line("Stool", weight: 800, rangeCount: 9)
        let load = board([b, c, a])
        let list = CrewList(load)
        let copy = list.copy(all)
        #expect(copy.summary == "About 8 loose pieces · 0 boxes")
        #expect(copy.text.contains("1. Bookshelf × 1"))
        #expect(copy.text.contains("2. Oak table × about 6"))
        #expect(copy.text.contains("46–92 lb"))
        #expect(!copy.text.contains("552"))
        #expect(copy.text.contains("Weight unknown"))
        #expect(!copy.text.contains("800"))
        #expect(!list.matches(board([a, b, c], street: address("4321 Elm Street"))))
        #expect(!list.matches(board([line("Edit", id: a.id), b, c])))
        #expect(!list.matches(board([a, b, c], household: UUID())))
        #expect(copy == CrewList(board([a, c, b])).copy(all))
        #expect(!CrewList(board([])).copy().shareable)
        #expect(!CrewList(board([line(weight: .infinity)])).copy(all).text.contains("inf"))
    }
}

extension CrewHandoutTests {
    @Test func reviewIsBoundToOnePreviewOfTheCurrentMoveEvenBetweenTwoWindows() throws {
        let first = board([line()], [box()])
        var view = BriefingReview(moveID: move)
        var neighbor = BriefingReview(moveID: move)
        let result1 = view.observe(first, household: owner) == .first
        #expect(result1)
        neighbor.observe(first, household: owner)
        view.choices = all
        let earlierDraft = view.preview(check: first, household: owner)
        let earlier = try #require(earlierDraft)
        let secondDraft = neighbor.preview(check: first, household: owner)
        let second = try #require(secondDraft)
        #expect(earlier.handout.destination != nil)
        #expect(second.handout.destination == nil)
        let result2 = !neighbor.authorize(earlier, check: first, household: owner)
        #expect(result2)
        let result3 = view.authorize(earlier, check: first, household: owner)
        #expect(result3)
        #expect(view.choices == CrewChoices())
        let result4 = !view.authorize(earlier, check: first, household: owner)
        #expect(result4)
        view.choices = all
        let currentDraft = view.preview(check: first, household: owner)
        let current = try #require(currentDraft)
        view.choices.includeNotes = false
        view.choices.includeNotes = true
        let result5 = !view.authorize(current, check: first, household: owner)
        #expect(result5)
        view.choices = all
        let staleDraft = view.preview(check: first, household: owner)
        let stale = try #require(staleDraft)
        let next = try record(first, .stage(.pickup))
        let result6 = !view.authorize(stale, check: next, household: owner)
        #expect(result6)
        #expect(view.choices == CrewChoices())
        #expect(view.source?.matches(next) == true)
        view.choices = all
        let result7 = view.preview(check: first, household: owner) == nil
        #expect(result7)
        #expect(!view.choices.includeDestination)
        let result8 = view.preview(check: nil, household: owner) == nil
        #expect(result8)
        #expect(view.source == nil)
        let result9 = view.observe(first, household: UUID()) == .missing
        #expect(result9)
        #expect(view.source == nil)
        let result10 = view.observe(first, household: owner) == .first
        #expect(result10)
        view.choices = all
        view.choices.spanish = true
        let canceledDraft = view.preview(check: first, household: owner)
        let canceled = try #require(canceledDraft)
        view.reset()
        let result11 = !view.authorize(canceled, check: first, household: owner)
        #expect(result11)
        #expect(view.choices.spanish)
        #expect(!view.choices.includeNames)
        #expect(!view.choices.includeDestination)
    }
}

extension CrewHandoutTests {
    @Test func aQuickListNeedsAnExplicitDecisionEvenIfPrivateFieldsAreEnabled() throws {
        let kettle = line("Amber pot", disposition: .undecided)
        let set = line("Blue mug", count: 6, fragile: true, disposition: .undecided)
        let hold = line("Passport", disposition: .undecided)
        let stain = line("Paint thinner", disposition: .undecided)
        let current = board([kettle, set, hold, stain], [box([set]), box([stain], id: UUID(), number: 92)])
        let list = CrewList(current)
        #expect(list.lines.count == 2)
        #expect(list.exceptions.count == 2)
        #expect(!list.copy(all).shareable)
        let job = try #require(list.lines.first { $0.boxNumber == 8 })
        let pot = try #require(list.lines.first { $0.id == kettle.id })
        #expect(job.needsDecision && pot.needsDecision)
        #expect(job.localContents == ["6 × Blue mug"])
        var options = all
        options.include(job, true)
        let hand = list.copy(options)
        #expect(hand.shareable && hand.partial)
        #expect(hand.tasks == 1)
        #expect(hand.text.contains("Box 8 · Fragile"))
        for word in ["Amber pot", "Blue mug", "Box 92", "Paint", "Passport"] { #expect(!hand.text.contains(word)) }
        options.include(pot, true)
        #expect(list.copy(options).tasks == 2)
        options.include(job, false)
        #expect(list.copy(options).summary == "1 loose piece · 0 boxes")
        #expect(list.copy().tasks == 0)
    }
}

extension CrewHandoutTests {
    @Test func aLooseDescriptionNeverDeductsAnAssumedAmountOrRepeatsTheWholeSet() throws {
        let group = line("Blue mug", count: 6)
        for summary in ["4 × Blue mug, Tea towel", "Tea towel · blue mug × 4", "4x BLUE MUG", "Blue mug"] {
            let original = board([group], [box(summary: summary)])
            let list = CrewList(original)
            #expect(list.exceptions.map(\.reason) == [.overlap])
            #expect(!list.copy(all).shareable)
            let carton = try #require(list.lines.first)
            #expect(carton.boxNumber == 8)
            #expect(carton.needsDecision)
            var choices = all
            choices.include(carton, true)
            let hand = list.copy(choices)
            #expect(hand.shareable && hand.partial)
            #expect(hand.summary == "0 loose pieces · 1 box")
            #expect(!hand.text.contains("Blue mug"))
            #expect(original.items.first?.quantity == 6)
            #expect(original.boxes.first?.itemIds.isEmpty == true)
        }
        let other = line("Blue mug")
        let load = board([group, other], [box([other], summary: "Blue mug")])
        #expect(CrewList(load).copy().summary == "6 loose pieces · 1 box")
        let privateSet = line("Sketch", count: 4, high: true)
        let protected = CrewList(board([privateSet], [box(summary: "2 × Sketch")]))
        #expect(protected.lines.isEmpty)
        #expect(!protected.copy(all).shareable)
        let breakable = line("Vases", count: 4, fragile: true)
        #expect(CrewList(board([breakable], [box(summary: "2 × Vases")])).lines.isEmpty)
    }
}

extension CrewHandoutTests {
    @Test func firstLooseLineInEachRoomCountsOnlyIncludedWork() throws {
        let cabinet = line(count: 3, estimated: true, weight: 160)
        let lamps = line("Lamp", room: second, count: 2, weight: 120)
        let table = line("Table", weight: 80)
        let roomBox = box()
        let list = CrewList(board([cabinet, lamps, table], [roomBox]))
        let hand = list.copy(all)
        let rows = try #require(hand.sections.first?.rows)
        #expect(rows.count == 3)
        #expect(rows.first?.details.contains("Room subtotal · About 4 loose pieces · 1 box") == true)
        #expect(hand.text.components(separatedBy: "Room subtotal").count == 2)
        #expect(hand.summary == "About 6 loose pieces · 1 box")
        var choices = all
        choices.omitted.insert(cabinet.id)
        choices.spanish = true
        let spanish = list.copy(choices)
        #expect(spanish.text.contains("Total de esta habitación · 1 pieza suelta · 1 caja"))
        #expect(spanish.summary == "3 piezas sueltas · 1 caja")
        choices.roomID = r
        let one = list.copy(choices)
        #expect(one.summary == "1 pieza suelta · 1 caja")
        #expect(!one.text.contains("Total de esta habitación"))
    }
}
