import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(
    fragile: Bool = false, disassemblyNotes: String? = nil, lowCuFt: Double = 1, highCuFt: Double = 2,
) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), label: "Item", category: .other,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: lowCuFt, highCuFt: highCuFt, confidence: 0.5, method: "test"),
        weightRange: WeightRange(lowLb: 1, highLb: 2, confidence: 0.5, method: "test"),
        dimensionRange: nil, fragile: fragile, disassemblyNotes: disassemblyNotes,
    )
}

@Test func plainSmallSturdyItemIsNotTricky() {
    #expect(PackingTrickyItems.isTricky(item()) == false)
}

@Test func aFragileItemIsTricky() {
    #expect(PackingTrickyItems.isTricky(item(fragile: true)))
}

@Test func anItemWithDisassemblyNotesIsTricky() {
    #expect(PackingTrickyItems.isTricky(item(disassemblyNotes: "Legs detach.")))
}

@Test func anItemWithEmptyDisassemblyNotesIsNotTrickyOnThatBasisAlone() {
    #expect(PackingTrickyItems.isTricky(item(disassemblyNotes: "")) == false)
}

@Test func aLargeItemAtTheThresholdIsTricky() {
    #expect(PackingTrickyItems.isTricky(item(lowCuFt: 10, highCuFt: PackingTrickyItems.largeVolumeThresholdCuFt)))
}

@Test func anItemJustUnderTheLargeThresholdIsNotTrickyOnVolumeAlone() {
    #expect(PackingTrickyItems.isTricky(item(lowCuFt: 1, highCuFt: PackingTrickyItems.largeVolumeThresholdCuFt - 0.01)) == false)
}

@Test func trickyFiltersAndPreservesOrder() {
    let fragileItem = item(fragile: true)
    let plainItem = item()
    let largeItem = item(lowCuFt: 20, highCuFt: 25)
    let result = PackingTrickyItems.tricky(in: [plainItem, fragileItem, largeItem])
    #expect(result == [fragileItem, largeItem])
}
