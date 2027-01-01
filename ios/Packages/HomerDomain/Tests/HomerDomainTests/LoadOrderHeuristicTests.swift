import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(label: String, highLb: Double, highCuFt: Double = 10, disposition: ItemDisposition = .move) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), label: label, category: .furniture,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: highCuFt / 2, highCuFt: highCuFt, confidence: 0.6, method: "category_prior"),
        weightRange: WeightRange(lowLb: highLb / 2, highLb: highLb, confidence: 0.6, method: "category_prior"),
        dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: disposition,
    )
}

private func box(number: Int, roomId: UUID) -> BoxProjection {
    BoxProjection(id: UUID(), householdId: UUID(), homeId: UUID(), roomId: roomId, number: number, contentsSummary: nil, fragile: false, captureIds: [], itemIds: [])
}

private func room(name: String) -> (UUID, RoomProjection) {
    let id = UUID()
    return (id, RoomProjection(id: id, householdId: UUID(), homeId: UUID(), name: name, kind: .other))
}

@Test func heaviestItemsComeBeforeLighterOnes() {
    let sofa = item(label: "Sofa", highLb: 200)
    let lamp = item(label: "Lamp", highLb: 8)
    let order = LoadOrderHeuristic.order(items: [lamp, sofa], boxes: [], roomsById: [:])
    #expect(order.map(\.displayLabel) == ["Sofa", "Lamp"])
}

@Test func tiedWeightBreaksOnLargerVolume() {
    let bulky = item(label: "Wardrobe box", highLb: 50, highCuFt: 40)
    let compact = item(label: "Dense crate", highLb: 50, highCuFt: 10)
    let order = LoadOrderHeuristic.order(items: [compact, bulky], boxes: [], roomsById: [:])
    #expect(order.map(\.displayLabel) == ["Wardrobe box", "Dense crate"])
}

@Test func everyItemSortsBeforeEveryBox() {
    let (roomId, roomProjection) = room(name: "Kitchen")
    let order = LoadOrderHeuristic.order(items: [item(label: "Sofa", highLb: 5)], boxes: [box(number: 1, roomId: roomId)], roomsById: [roomId: roomProjection])
    guard case .item = order[0], case .box = order[1] else {
        Issue.record("expected item first, box second")
        return
    }
}

@Test func boxesGroupByDestinationRoomNameAlphabeticallyThenByNumber() {
    let (bedroomId, bedroom) = room(name: "Bedroom")
    let (kitchenId, kitchen) = room(name: "Kitchen")
    let boxes = [box(number: 2, roomId: bedroomId), box(number: 1, roomId: kitchenId), box(number: 1, roomId: bedroomId)]
    let order = LoadOrderHeuristic.order(items: [], boxes: boxes, roomsById: [bedroomId: bedroom, kitchenId: kitchen])
    #expect(order.map(\.displayLabel) == ["Box 1", "Box 2", "Box 1"])
}

@Test func onlyMovingItemsAreOrdered() {
    let keeper = item(label: "Sofa", highLb: 100, disposition: .move)
    let donated = item(label: "Old chair", highLb: 300, disposition: .donate)
    let order = LoadOrderHeuristic.order(items: [keeper, donated], boxes: [], roomsById: [:])
    #expect(order.map(\.displayLabel) == ["Sofa"])
}

@Test func emptyInputsProduceAnEmptyOrder() {
    #expect(LoadOrderHeuristic.order(items: [], boxes: [], roomsById: [:]).isEmpty)
}
