import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func room(id: UUID = UUID(), name: String = "Room", kind: RoomKind) -> RoomProjection {
    RoomProjection(id: id, householdId: UUID(), homeId: UUID(), name: name, kind: kind)
}

private func item(roomId: UUID, category: ItemCategory = .other) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: roomId, label: "Item", category: category,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: 1, highCuFt: 2, confidence: 0.5, method: "test"),
        weightRange: WeightRange(lowLb: 1, highLb: 2, confidence: 0.5, method: "test"),
        dimensionRange: nil, fragile: false, disassemblyNotes: nil,
    )
}

private let today = CalendarDate(year: 2026, month: 10, day: 1)
private let moveDateWindow = DateWindow(earliestOn: CalendarDate(year: 2026, month: 10, day: 31), latestOn: CalendarDate(year: 2026, month: 11, day: 2), flexibility: .flexible)

@Test func timelineIsEmptyWhenNoMoveDateIsSetYet() {
    let garage = room(kind: .garage)
    let entries = PackingTimelineBuilder.build(rooms: [garage], movingItems: [item(roomId: garage.id)], moveDateWindow: nil, today: today)
    #expect(entries.isEmpty)
}

@Test func timelineIsEmptyWhenNoRoomHasAnyMovingItem() {
    let garage = room(kind: .garage)
    let entries = PackingTimelineBuilder.build(rooms: [garage], movingItems: [], moveDateWindow: moveDateWindow, today: today)
    #expect(entries.isEmpty)
}

@Test func timelineOnlyIncludesRoomsThatActuallyHaveMovingItems() {
    let garage = room(kind: .garage)
    let kitchen = room(kind: .kitchen)
    let entries = PackingTimelineBuilder.build(
        rooms: [garage, kitchen], movingItems: [item(roomId: garage.id)], moveDateWindow: moveDateWindow, today: today,
    )
    #expect(entries.map(\.roomKind) == [.garage])
}

@Test func timelineOrdersRarelyUsedRoomsFirstAndKitchenAndBathroomLast() {
    let bathroom = room(kind: .bathroom)
    let kitchen = room(kind: .kitchen)
    let garage = room(kind: .garage)
    let bedroom = room(kind: .bedroom)
    let rooms = [bathroom, kitchen, garage, bedroom]
    let items = rooms.map { item(roomId: $0.id) }

    let entries = PackingTimelineBuilder.build(rooms: rooms, movingItems: items, moveDateWindow: moveDateWindow, today: today)

    #expect(entries.map(\.roomKind) == [.garage, .bedroom, .kitchen, .bathroom])
}

@Test func timelineDatesAreNonDecreasingInPackingOrderAndWithinTheWindow() {
    let rooms = [room(kind: .storage), room(kind: .office), room(kind: .living), room(kind: .kitchen), room(kind: .bathroom)]
    let items = rooms.map { item(roomId: $0.id) }

    let entries = PackingTimelineBuilder.build(rooms: rooms, movingItems: items, moveDateWindow: moveDateWindow, today: today)

    #expect(entries.count == rooms.count)
    for index in 1..<entries.count {
        #expect(CalendarDateMath.daysBetween(entries[index - 1].startByOn, entries[index].startByOn) >= 0)
    }
    for entry in entries {
        #expect(CalendarDateMath.daysBetween(today, entry.startByOn) >= 0)
        #expect(CalendarDateMath.daysBetween(entry.startByOn, moveDateWindow.earliestOn) >= 0)
    }
}

@Test func theLastRoomInPackingOrderIsScheduledAtOrNearTheMoveDate() {
    let rooms = [room(kind: .storage), room(kind: .bathroom)]
    let items = rooms.map { item(roomId: $0.id) }

    let entries = PackingTimelineBuilder.build(rooms: rooms, movingItems: items, moveDateWindow: moveDateWindow, today: today)

    #expect(entries.last?.roomKind == .bathroom)
    #expect(entries.last?.startByOn == moveDateWindow.earliestOn)
}

@Test func aSingleRoomIsScheduledAtTheMoveDateItself() {
    let garage = room(kind: .garage)
    let entries = PackingTimelineBuilder.build(rooms: [garage], movingItems: [item(roomId: garage.id)], moveDateWindow: moveDateWindow, today: today)
    #expect(entries.count == 1)
    #expect(entries[0].startByOn == moveDateWindow.earliestOn)
}

@Test func twoRoomsOfTheSameKindBreakTiesDeterministicallyByName() {
    let bedroomA = room(name: "Primary bedroom", kind: .bedroom)
    let bedroomB = room(name: "Guest bedroom", kind: .bedroom)
    let rooms = [bedroomA, bedroomB]
    let items = rooms.map { item(roomId: $0.id) }

    let entries = PackingTimelineBuilder.build(rooms: rooms, movingItems: items, moveDateWindow: moveDateWindow, today: today)

    #expect(entries.map(\.roomName) == ["Guest bedroom", "Primary bedroom"])
}

@Test func movingDaySameAsTodayStillProducesAnEntryRatherThanCrashing() {
    let garage = room(kind: .garage)
    let sameDay = DateWindow(earliestOn: today, latestOn: today, flexibility: .exact)
    let entries = PackingTimelineBuilder.build(rooms: [garage], movingItems: [item(roomId: garage.id)], moveDateWindow: sameDay, today: today)
    #expect(entries.count == 1)
    #expect(entries[0].startByOn == today)
}

@Test func aMoveDateAlreadyInThePastClampsEveryEntryToToday() {
    let garage = room(kind: .garage)
    let bathroom = room(kind: .bathroom)
    let rooms = [garage, bathroom]
    let items = rooms.map { item(roomId: $0.id) }
    let pastDate = CalendarDate(year: 2026, month: 9, day: 1)
    let pastWindow = DateWindow(earliestOn: pastDate, latestOn: pastDate, flexibility: .exact)

    let entries = PackingTimelineBuilder.build(rooms: rooms, movingItems: items, moveDateWindow: pastWindow, today: today)

    #expect(entries.count == 2)
    for entry in entries {
        #expect(entry.startByOn == today)
    }
}
