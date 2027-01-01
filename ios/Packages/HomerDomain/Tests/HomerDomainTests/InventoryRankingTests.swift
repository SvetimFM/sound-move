import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(
    id: UUID = UUID(), lowCuFt: Double, highCuFt: Double, roomId: UUID, category: ItemCategory = .furniture, label: String = "Item",
) -> ItemProjection {
    ItemProjection(
        id: id, householdId: UUID(), homeId: UUID(), roomId: roomId, label: label, category: category,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: lowCuFt, highCuFt: highCuFt, confidence: 0.6, method: "inventory_from_capture"),
        weightRange: WeightRange(lowLb: 10, highLb: 20, confidence: 0.6, method: "inventory_from_capture"),
        dimensionRange: nil, fragile: false, disassemblyNotes: nil,
    )
}

private func room(id: UUID = UUID(), kind: RoomKind) -> RoomProjection {
    RoomProjection(id: id, householdId: UUID(), homeId: UUID(), name: "Room", kind: kind)
}

// --- ordering -------------------------------------------------------------------------------------

/// Distinct categories, so the duplicate boost never kicks in - isolates plain volume-midpoint
/// ordering from every other rule this type applies.
@Test func rankOrdersPlainItemsByVolumeMidpointAlone() {
    let livingRoom = room(kind: .living)
    let small = item(lowCuFt: 2, highCuFt: 4, roomId: livingRoom.id, category: .books) // midpoint 3
    let large = item(lowCuFt: 40, highCuFt: 60, roomId: livingRoom.id, category: .furniture) // midpoint 50
    let medium = item(lowCuFt: 10, highCuFt: 20, roomId: livingRoom.id, category: .decor) // midpoint 15

    let ranked = InventoryRanking.rank(items: [small, large, medium], roomsById: [livingRoom.id: livingRoom])
    #expect(ranked.map(\.item.id) == [large.id, medium.id, small.id])
}

/// Different categories (and so no duplicate-boost difference) and identical volume: nothing but
/// the id tie-break can explain the order.
@Test func rankBreaksTiesByItemIdForDeterminism() {
    let livingRoom = room(kind: .living)
    let idA = UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!
    let idB = UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!
    let first = item(id: idB, lowCuFt: 10, highCuFt: 10, roomId: livingRoom.id, category: .decor)
    let second = item(id: idA, lowCuFt: 10, highCuFt: 10, roomId: livingRoom.id, category: .books)

    let ranked = InventoryRanking.rank(items: [first, second], roomsById: [livingRoom.id: livingRoom])
    #expect(ranked.map(\.item.id) == [idA, idB])
}

/// The brief's literal "volume midpoint times quantity" would double-count here, since
/// `volumeRange` already covers the whole quantity (schemas/events/ItemAdded.schema.json) - a
/// regression test for that deviation (documented in InventoryRanking.swift and the PR).
@Test func rankDoesNotMultiplyVolumeMidpointByQuantityAgain() {
    let livingRoom = room(kind: .living)
    var manyBoxes = item(lowCuFt: 10, highCuFt: 20, roomId: livingRoom.id, category: .boxes, label: "Moving boxes") // midpoint 15
    manyBoxes = ItemProjection(
        id: manyBoxes.id, householdId: manyBoxes.householdId, homeId: manyBoxes.homeId, roomId: manyBoxes.roomId,
        label: manyBoxes.label, category: manyBoxes.category, quantity: 20, quantityIsEstimate: true,
        volumeRange: manyBoxes.volumeRange, weightRange: manyBoxes.weightRange, dimensionRange: nil, fragile: false,
        disassemblyNotes: nil,
    )
    let sofa = item(lowCuFt: 25, highCuFt: 35, roomId: livingRoom.id, category: .furniture, label: "Sofa") // midpoint 30

    // If quantity (20) were multiplied back in, the boxes' effective impact (15 x 20 = 300)
    // would dwarf the sofa's (30) and rank first. It must instead rank below the sofa, by its
    // own midpoint (15) alone.
    let ranked = InventoryRanking.rank(items: [manyBoxes, sofa], roomsById: [livingRoom.id: livingRoom])
    #expect(ranked.map(\.item.id) == [sofa.id, manyBoxes.id])
}

// --- boost rules -----------------------------------------------------------------------------------

@Test func garageOrStorageRoomBoostsAnItemAboveAnEqualSizedOneElsewhere() {
    let garage = room(kind: .garage)
    let living = room(kind: .living)
    let shelving = item(lowCuFt: 20, highCuFt: 30, roomId: garage.id, label: "Garage shelving")
    let diningTable = item(lowCuFt: 20, highCuFt: 30, roomId: living.id, label: "Dining table")

    let ranked = InventoryRanking.rank(items: [diningTable, shelving], roomsById: [garage.id: garage, living.id: living])
    #expect(ranked.first?.item.id == shelving.id)
    #expect(ranked.first?.isInGarageOrStorageRoom == true)
}

@Test func storageRoomAlsoCountsAsLowPriority() {
    let storageRoom = room(kind: .storage)
    let box = item(lowCuFt: 10, highCuFt: 10, roomId: storageRoom.id)
    let ranked = InventoryRanking.rank(items: [box], roomsById: [storageRoom.id: storageRoom])
    #expect(ranked.first?.isInGarageOrStorageRoom == true)
}

@Test func secondItemOfACategoryIsFlaggedADuplicateNotTheFirst() {
    let living = room(kind: .living)
    let sofaA = item(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!, lowCuFt: 30, highCuFt: 30, roomId: living.id, category: .furniture)
    let sofaB = item(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!, lowCuFt: 30, highCuFt: 30, roomId: living.id, category: .furniture)

    let ranked = InventoryRanking.rank(items: [sofaA, sofaB], roomsById: [living.id: living])
    let rankedA = ranked.first { $0.item.id == sofaA.id }
    let rankedB = ranked.first { $0.item.id == sofaB.id }
    #expect(rankedA?.isDuplicateCategory == false)
    #expect(rankedB?.isDuplicateCategory == true)
    // The duplicate outranks the original despite an identical volume.
    #expect(ranked.first?.item.id == sofaB.id)
}

@Test func differentKindsOfFurnitureAreNotDuplicatesOfEachOther() {
    let living = room(kind: .living)
    let sofa = item(lowCuFt: 90, highCuFt: 110, roomId: living.id, category: .furniture, label: "Sectional sofa")
    let mattress = item(lowCuFt: 45, highCuFt: 60, roomId: living.id, category: .furniture, label: "Guest mattress")
    let table = item(lowCuFt: 45, highCuFt: 60, roomId: living.id, category: .furniture, label: "Dining table")
    let ranked = InventoryRanking.rank(items: [sofa, mattress, table], roomsById: [living.id: living])
    #expect(ranked.allSatisfy { !$0.isDuplicateCategory })
}

@Test func aSecondSofaWithADifferentDescriptionIsStillADuplicate() {
    let living = room(kind: .living)
    let first = item(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!, lowCuFt: 90, highCuFt: 110, roomId: living.id, category: .furniture, label: "Sectional sofa")
    let second = item(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!, lowCuFt: 40, highCuFt: 50, roomId: living.id, category: .furniture, label: "Sofas")
    let ranked = InventoryRanking.rank(items: [first, second], roomsById: [living.id: living])
    #expect(ranked.first { $0.item.id == first.id }?.isDuplicateCategory == false)
    #expect(ranked.first { $0.item.id == second.id }?.isDuplicateCategory == true)
}

@Test func boxesAreNeverDuplicates() {
    let living = room(kind: .living)
    let a = item(lowCuFt: 3, highCuFt: 4, roomId: living.id, category: .boxes, label: "Moving boxes, medium")
    let b = item(lowCuFt: 3, highCuFt: 4, roomId: living.id, category: .boxes, label: "Moving boxes, medium")
    let ranked = InventoryRanking.rank(items: [a, b], roomsById: [living.id: living])
    #expect(ranked.allSatisfy { !$0.isDuplicateCategory })
}

@Test(arguments: [("Sectional sofa", "sofa"), ("Sofas", "sofa"), ("Glass", "glass"), ("Box of books", "book"), ("123", nil)] as [(String, String?)])
func headNounIsTheLastWordWithoutAPluralS(label: String, expected: String?) {
    #expect(InventoryRanking.headNoun(label) == expected)
}

@Test func aLoneCategoryIsNeverFlaggedADuplicate() {
    let living = room(kind: .living)
    let onlySofa = item(lowCuFt: 30, highCuFt: 30, roomId: living.id, category: .furniture)
    let ranked = InventoryRanking.rank(items: [onlySofa], roomsById: [living.id: living])
    #expect(ranked.first?.isDuplicateCategory == false)
}

/// Distinct categories, so the duplicate boost never kicks in - isolates the guest/spare rule
/// from the duplicate rule.
@Test func guestOrSpareLabelsAreBoosted() {
    let living = room(kind: .living)
    let guestMattress = item(lowCuFt: 20, highCuFt: 20, roomId: living.id, category: .furniture, label: "Guest mattress")
    let spareChair = item(lowCuFt: 20, highCuFt: 20, roomId: living.id, category: .decor, label: "Spare dining chair")
    let diningTable = item(lowCuFt: 20, highCuFt: 20, roomId: living.id, category: .outdoor, label: "Dining table")

    let ranked = InventoryRanking.rank(items: [diningTable, guestMattress, spareChair], roomsById: [living.id: living])
    #expect(ranked.first { $0.item.id == guestMattress.id }?.isLikelyGuestOrSpare == true)
    #expect(ranked.first { $0.item.id == spareChair.id }?.isLikelyGuestOrSpare == true)
    #expect(ranked.first { $0.item.id == diningTable.id }?.isLikelyGuestOrSpare == false)
    // Both boosted items outrank the identically-sized, unboosted one.
    #expect(ranked.last?.item.id == diningTable.id)
}

@Test func guestMatchIsCaseInsensitive() {
    let living = room(kind: .living)
    let item1 = item(lowCuFt: 10, highCuFt: 10, roomId: living.id, label: "GUEST bed frame")
    let ranked = InventoryRanking.rank(items: [item1], roomsById: [living.id: living])
    #expect(ranked.first?.isLikelyGuestOrSpare == true)
}

@Test func boostsCompoundForAnItemThatMatchesMoreThanOneRule() {
    let garage = room(kind: .garage)
    let living = room(kind: .living)
    // Three items, identical volume, each in its own category (no duplicate boost in play), so
    // only the garage and guest/spare boosts can explain any difference in rank.
    let doubleBoost = item(lowCuFt: 20, highCuFt: 20, roomId: garage.id, category: .decor, label: "Spare shelving") // garage x guest/spare
    let singleBoost = item(lowCuFt: 20, highCuFt: 20, roomId: living.id, category: .furniture, label: "Spare ottoman") // guest/spare only
    let noBoost = item(lowCuFt: 20, highCuFt: 20, roomId: living.id, category: .outdoor, label: "Patio chair") // neither

    let ranked = InventoryRanking.rank(items: [noBoost, singleBoost, doubleBoost], roomsById: [garage.id: garage, living.id: living])
    #expect(ranked.map(\.item.id) == [doubleBoost.id, singleBoost.id, noBoost.id])
}
