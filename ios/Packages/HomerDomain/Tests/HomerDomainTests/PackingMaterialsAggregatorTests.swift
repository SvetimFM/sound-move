import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(category: ItemCategory, lowCuFt: Double, highCuFt: Double) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), label: "Item", category: category,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: lowCuFt, highCuFt: highCuFt, confidence: 0.5, method: "test"),
        weightRange: WeightRange(lowLb: 1, highLb: 2, confidence: 0.5, method: "test"),
        dimensionRange: nil, fragile: false, disassemblyNotes: nil,
    )
}

private func materials(_ name: String, low: Int, high: Int) -> GuidanceCard {
    .guidanceMaterialsAction(
        GuidanceMaterialsAction(
            type: "materials", name: name,
            quantity: QuantityRange(lowCount: low, highCount: high, confidence: 0.6, method: "model_estimate"),
            reason: "test",
        ),
    )
}

@Test func boxableVolumeExcludesFurnitureAppliancesAndAlreadyBoxedItems() {
    let items = [
        item(category: .furniture, lowCuFt: 30, highCuFt: 50),
        item(category: .appliance, lowCuFt: 20, highCuFt: 30),
        item(category: .boxes, lowCuFt: 5, highCuFt: 10),
        item(category: .decor, lowCuFt: 2, highCuFt: 4),
    ]
    let volume = PackingMaterialsAggregator.boxableVolume(items)
    #expect(volume?.lowCuFt == 2)
    #expect(volume?.highCuFt == 4)
}

@Test func boxableVolumeIsNilWhenEverythingIsNonBoxable() {
    let items = [item(category: .furniture, lowCuFt: 30, highCuFt: 50)]
    #expect(PackingMaterialsAggregator.boxableVolume(items) == nil)
}

@Test func boxableVolumeIsNilForAnEmptyItemList() {
    #expect(PackingMaterialsAggregator.boxableVolume([]) == nil)
}

@Test func checklistSumsMaterialsWithTheSameNameAcrossItems() {
    let actions = [materials("Packing paper", low: 1, high: 2), materials("Packing paper", low: 2, high: 3)]
    let checklist = PackingMaterialsAggregator.checklist(guidanceActions: actions, movingItems: [])
    let paper = checklist.first { $0.name == "Packing paper" }
    #expect(paper?.lowCount == 3)
    #expect(paper?.highCount == 5)
}

@Test func checklistKeepsDistinctMaterialNamesSeparate() {
    let actions = [materials("Packing paper", low: 1, high: 2), materials("Bubble wrap", low: 1, high: 1)]
    let checklist = PackingMaterialsAggregator.checklist(guidanceActions: actions, movingItems: [])
    #expect(Set(checklist.map(\.name)) == Set(["Packing paper", "Bubble wrap"]))
}

@Test func checklistIgnoresNonMaterialsCards() {
    let actions: [GuidanceCard] = [
        .guidanceNoteAction(GuidanceNoteAction(type: "note", text: "Fine.")),
        .guidanceWarningAction(GuidanceWarningAction(type: "warning", text: "Careful.")),
    ]
    let checklist = PackingMaterialsAggregator.checklist(guidanceActions: actions, movingItems: [])
    #expect(checklist.isEmpty)
}

@Test func checklistAppendsTheBoxCountEstimateWhenThereIsBoxableVolume() {
    let items = [item(category: .decor, lowCuFt: 10, highCuFt: 20)]
    let checklist = PackingMaterialsAggregator.checklist(guidanceActions: [], movingItems: items)
    #expect(checklist.map(\.name) == [HomeCapacityEstimator.mediumBoxLabel])
    #expect(checklist[0].lowCount > 0)
}

@Test func checklistOmitsTheBoxCountEstimateWhenThereIsNoBoxableVolume() {
    let checklist = PackingMaterialsAggregator.checklist(guidanceActions: [], movingItems: [])
    #expect(checklist.isEmpty)
}

@Test func checklistCombinesSummedMaterialsAndTheBoxEstimateInOnePass() {
    let actions = [materials("Packing paper", low: 1, high: 2)]
    let items = [item(category: .decor, lowCuFt: 10, highCuFt: 20)]
    let checklist = PackingMaterialsAggregator.checklist(guidanceActions: actions, movingItems: items)
    #expect(checklist.count == 2)
    #expect(checklist.contains { $0.name == "Packing paper" })
    #expect(checklist.contains { $0.name == HomeCapacityEstimator.mediumBoxLabel })
}

@Test func malformedMaterialRowsCannotInflateOrOverflowAValidShoppingList() {
    let entries = PackingMaterialsAggregator.checklist(guidanceActions: [
        materials("Paper", low: 1, high: 4), materials("Paper", low: 3, high: 6),
        materials("Paper", low: .max, high: .max), materials("Tape", low: 3, high: 2),
        materials("   ", low: 1, high: 3), materials("Cloth", low: -1, high: 2)
    ], movingItems: [])
    #expect(entries == [.init(name: "Paper", lowCount: 4, highCount: 10)])
    for value in [Double.infinity, .nan, .greatestFiniteMagnitude] {
        let estimate = HomeCapacityEstimator.boxCount(forBoxableVolume:
            .init(lowCuFt: value, highCuFt: value, confidence: nil, method: nil))
        #expect(estimate.highCount == 0)
    }
}

@Test func theVolumeHeuristicAndASimilarlyNamedMaterialHaveDistinctIdentities() {
    let items = [item(category: .decor, lowCuFt: 10, highCuFt: 20)]
    let boxes = materials(HomeCapacityEstimator.mediumBoxLabel, low: 2, high: 5)
    let both = PackingMaterialsAggregator.checklist(guidanceActions: [boxes], movingItems: items)
    #expect(both.map(\.isVolumeEstimate) == [false, true])
    #expect(Set(both.map(\.id)).count == 2)
    #expect(both.first?.lowCount == 2 && both.first?.highCount == 5)
}

@Test func invalidMetadataOrPrivateInstructionsCannotEnterTheShoppingList() {
    func card(_ method: String = "estimate", confidence: Double? = 0.5, reason: String = "Separate plates", type: String = "materials") -> GuidanceCard {
        .guidanceMaterialsAction(.init(type: type, name: "Packing paper",
            quantity: .init(lowCount: 2, highCount: 4, confidence: confidence, method: method), reason: reason))
    }
    let cards = [card(), card(confidence: .nan), card(confidence: 2), card(reason: "Enter gate code 1234"),
                 card("contact@example.org"), card(type: "warning"), materials("Wire payment", low: 1, high: 8)]
    let good = PackingMaterialsAggregator.checklist(guidanceActions: cards, movingItems: [])
    #expect(good == [.init(name: "Packing paper", lowCount: 2, highCount: 4)])
    for (low, high) in [(20.0, 10.0), (-10, 1), (-1, -1)] {
        let estimate = HomeCapacityEstimator.boxCount(forBoxableVolume:
            .init(lowCuFt: low, highCuFt: high, confidence: nil, method: nil))
        #expect(estimate.highCount == 0)
    }
}

extension PackingSelectionTests {
    @Test func onlyLooseOrdinaryItemsCountTowardAHouseholdShoppingEstimate() throws {
        let cups = line("Cups", .kitchenware), lamp = line("Lamp", .decor)
        let b = board([cups, lamp, line("Wallet")], boxes: [carton([cups.id])])
        #expect(b.unpackedForSupplies == [lamp])
        let hero = materials("Medium boxes", low: 3, high: 5)
        let list = b.supplies(cached: [hero])
        #expect(list == board([lamp]).supplies(cached: [hero]))
        #expect(Set(list.map(\.id)).count == list.count)
        let shared = PackingSupply.shoppingList(list, practice: false)
        #expect(shared.contains("Estimates may overlap") && shared.contains("Volume estimate"))
        #expect(shared.contains("Item guidance") && !shared.contains(lamp.label))
        let rehearsal = PackingSupply.shoppingList(list, practice: true)
        #expect(rehearsal.contains("Practice suggestions") && !rehearsal.contains("Item guidance"))
        #expect(PackingSupply.shoppingList([], practice: false).isEmpty)
        #expect(board([cups], boxes: [carton([cups.id])]).supplies(cached: []).isEmpty)
    }
}
