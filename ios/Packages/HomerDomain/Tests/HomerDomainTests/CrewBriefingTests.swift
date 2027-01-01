import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(
    label: String, highLb: Double, fragile: Bool = false, disassemblyNotes: String? = nil, disposition: ItemDisposition = .move,
) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), label: label, category: .furniture,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: 5, highCuFt: 10, confidence: 0.6, method: "category_prior"),
        weightRange: WeightRange(lowLb: highLb / 2, highLb: highLb, confidence: 0.6, method: "category_prior"),
        dimensionRange: nil, fragile: fragile, disassemblyNotes: disassemblyNotes, disposition: disposition,
    )
}

private func box(number: Int, roomId: UUID) -> BoxProjection {
    BoxProjection(id: UUID(), householdId: UUID(), homeId: UUID(), roomId: roomId, number: number, contentsSummary: "contents", fragile: false, captureIds: [], itemIds: [])
}

private func room(name: String) -> (UUID, RoomProjection) {
    let id = UUID()
    return (id, RoomProjection(id: id, householdId: UUID(), homeId: UUID(), name: name, kind: .other))
}

private let destinationAddress = Address(
    line1: "742 Evergreen Terrace", line2: nil, city: "Springfield", region: "OR",
    postalCode: "97403", country: "US", latitude: nil, longitude: nil,
)

// --- heavyItems ------------------------------------------------------------------------------------

@Test func heavyItemsIncludesAnythingAtOrAboveTheThresholdOrFragile() {
    let heavy = item(label: "Dresser", highLb: 90)
    let light = item(label: "Lamp", highLb: 8)
    let fragileLight = item(label: "Mirror", highLb: 10, fragile: true)
    let result = CrewBriefing.heavyItems([heavy, light, fragileLight])
    #expect(result.map(\.label) == ["Dresser", "Mirror"])
}

@Test func heavyItemsExcludesItemsNotMoving() {
    let heavyButDonated = item(label: "Old safe", highLb: 300, disposition: .donate)
    #expect(CrewBriefing.heavyItems([heavyButDonated]).isEmpty)
}

// --- boxCountsByRoomName ----------------------------------------------------------------------------

@Test func boxCountsByRoomNameSortsAlphabetically() {
    let (bedroomId, bedroom) = room(name: "Bedroom")
    let (kitchenId, kitchen) = room(name: "Kitchen")
    let boxes = [box(number: 1, roomId: kitchenId), box(number: 2, roomId: kitchenId), box(number: 1, roomId: bedroomId)]
    let counts = CrewBriefing.boxCountsByRoomName(boxes, roomsById: [bedroomId: bedroom, kitchenId: kitchen])
    #expect(counts.map(\.roomName) == ["Bedroom", "Kitchen"])
    #expect(counts.map(\.count) == [1, 2])
}

// --- text: privacy exit criteria -------------------------------------------------------------------

@Test func textNeverIncludesTheStreetAddressByDefault() {
    let input = CrewBriefing.Input(items: [], boxes: [], roomsById: [:], destinationAddress: destinationAddress)
    let text = CrewBriefing.text(input)
    #expect(!text.contains("742 Evergreen Terrace"))
    #expect(!text.contains("Springfield"))
}

@Test func textIncludesTheStreetAddressOnlyWhenExplicitlyAllowed() {
    let input = CrewBriefing.Input(items: [], boxes: [], roomsById: [:], destinationAddress: destinationAddress, includeStreetAddress: true, includeNotes: true)
    let text = CrewBriefing.text(input)
    #expect(text.contains("742 Evergreen Terrace"))
}

@Test func textOmitsTheAddressLineWhenAllowedButNoAddressIsKnown() {
    let input = CrewBriefing.Input(items: [], boxes: [], roomsById: [:], destinationAddress: nil, includeStreetAddress: true)
    let text = CrewBriefing.text(input)
    #expect(!text.contains("Destination:"))
}

/// SECURITY_BAR item 10's negative test: a disassembly note containing what reads as an access
/// code must never reach the shared briefing text verbatim.
@Test func textRedactsClassELookingTextInsideDisassemblyNotes() {
    let heavy = item(label: "Shed", highLb: 90, disassemblyNotes: "Gate code: 4521, then unbolt the legs")
    let input = CrewBriefing.Input(items: [heavy], boxes: [], roomsById: [:], destinationAddress: nil, includeNotes: true)
    let text = CrewBriefing.text(input)
    #expect(!text.contains("4521"))
    #expect(text.contains("[REDACTED]"))
}

@Test func textNeverIncludesClassEEvenWhenAddressSharingIsAllowed() {
    let heavy = item(label: "Shed", highLb: 90, disassemblyNotes: "Alarm code 9876 by the door")
    let input = CrewBriefing.Input(items: [heavy], boxes: [], roomsById: [:], destinationAddress: destinationAddress, includeStreetAddress: true, includeNotes: true)
    let text = CrewBriefing.text(input)
    #expect(!text.contains("9876"))
}

@Test func textListsBoxCountsAndLoadOrder() {
    let (kitchenId, kitchen) = room(name: "Kitchen")
    let heavy = item(label: "Dresser", highLb: 120)
    let input = CrewBriefing.Input(items: [heavy], boxes: [box(number: 1, roomId: kitchenId)], roomsById: [kitchenId: kitchen], destinationAddress: nil, includeNames: true, includeRooms: true)
    let text = CrewBriefing.text(input)
    #expect(text.contains("Dresser"))
    let code = RoomMarker(id: kitchenId, room: kitchen).code
    #expect(text.contains("Kitchen · \(code) · 1 box"))
    #expect(text.contains("1. Dresser"))
    #expect(text.contains("2. Box 1"))
}

@Test func textHandlesEmptyInventoryWithoutCrashing() {
    let input = CrewBriefing.Input(items: [], boxes: [], roomsById: [:], destinationAddress: nil)
    let text = CrewBriefing.text(input)
    #expect(text.contains("Crew briefing"))
}
