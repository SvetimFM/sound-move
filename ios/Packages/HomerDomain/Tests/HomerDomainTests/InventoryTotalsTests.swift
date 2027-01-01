import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(lowCuFt: Double, highCuFt: Double, lowLb: Double, highLb: Double) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), label: "Item", category: .furniture,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: lowCuFt, highCuFt: highCuFt, confidence: 0.6, method: "inventory_from_capture"),
        weightRange: WeightRange(lowLb: lowLb, highLb: highLb, confidence: 0.6, method: "inventory_from_capture"),
        dimensionRange: nil, fragile: false, disassemblyNotes: nil,
    )
}

@Test func totalVolumeIsNilForAnEmptyList() {
    #expect(InventoryTotals.totalVolume([]) == nil)
}

@Test func incompleteGroupsDoNotEnterTotalsFitOrPriceRatios() {
    let complete = item(lowCuFt: 1, highCuFt: 3, lowLb: 2, highLb: 15)
    let noVolume = item(lowCuFt: 0, highCuFt: 0, lowLb: 1, highLb: 15)
    let noWeight = item(lowCuFt: 1, highCuFt: 2, lowLb: 0, highLb: 0)
    #expect(InventoryTotals.totalVolume([complete,noVolume]) == nil)
    #expect(InventoryTotals.totalWeight([complete,noWeight]) == nil)
    #expect(InventoryTotals.totalWeight([complete,noVolume])?.highLb == 30)
    #expect(InventoryTotals.totalVolume([complete,noWeight])?.highCuFt == 5)
    #expect(noVolume.inventorySummary.volumeRange == nil && noVolume.inventorySummary.weightRange != nil)
    #expect(noWeight.inventorySummary.weightRange == nil && noWeight.inventorySummary.volumeRange != nil)
    #expect(InventoryBand([complete,noVolume]) == nil)
    #expect(InventoryBand([complete,noWeight]) == nil)
    let capacity = VolumeRange(lowCuFt: 95, highCuFt: 155, confidence: 0.6, method: "heuristic")
    #expect(FitEvaluator.evaluate(confirmedItems:[complete,noVolume],totalRoomsCount:1,destinationCapacity:capacity) == .reviewSizes)
    let invalid = item(lowCuFt: 2,highCuFt: 1,lowLb: 0,highLb: .infinity)
    #expect(InventoryTotals.totalVolume([invalid]) == nil && InventoryTotals.totalWeight([invalid]) == nil)
}

@Test func totalWeightIsNilForAnEmptyList() {
    #expect(InventoryTotals.totalWeight([]) == nil)
}

@Test func totalVolumeSumsLowAndHighSeparately() {
    let items = [
        item(lowCuFt: 30, highCuFt: 45, lowLb: 100, highLb: 180),
        item(lowCuFt: 12, highCuFt: 24, lowLb: 60, highLb: 180),
        item(lowCuFt: 3, highCuFt: 5, lowLb: 8, highLb: 15),
    ]
    let total = InventoryTotals.totalVolume(items)
    #expect(total?.lowCuFt == 45)
    #expect(total?.highCuFt == 74)
}

@Test func totalWeightSumsLowAndHighSeparately() {
    let items = [
        item(lowCuFt: 30, highCuFt: 45, lowLb: 100, highLb: 180),
        item(lowCuFt: 12, highCuFt: 24, lowLb: 60, highLb: 180),
    ]
    let total = InventoryTotals.totalWeight(items)
    #expect(total?.lowLb == 160)
    #expect(total?.highLb == 360)
}

// --- RoomPlan 1: "room and move totals use the measured volumes" -------------------------------

private func measuredItem(lowCuFt: Double, highCuFt: Double) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), label: "Sofa", category: .furniture,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: lowCuFt, highCuFt: highCuFt, confidence: 0.95, method: "measured"),
        weightRange: WeightRange(lowLb: 100, highLb: 180, confidence: 0.95, method: "measured"),
        dimensionRange: nil, fragile: false, disassemblyNotes: nil,
    )
}

/// `InventoryTotals` sums every confirmed item's own `volumeRange` regardless of method - a
/// measured item's range (method "measured", from `InventoryCandidateFactory.buildMeasured`) is
/// summed exactly like a model-estimated one (method "inventory_from_capture"), so a room with a
/// mix of both gets one honest total, not two separate numbers.
@Test func totalVolumeIncludesMeasuredItemsAlongsideEstimatedOnes() {
    let items = [
        item(lowCuFt: 12, highCuFt: 24, lowLb: 60, highLb: 180), // model-estimated
        measuredItem(lowCuFt: 54, highCuFt: 63), // RoomPlan-measured
    ]
    let total = InventoryTotals.totalVolume(items)
    #expect(total?.lowCuFt == 66)
    #expect(total?.highCuFt == 87)
}

@Test func totalVolumeOfOnlyMeasuredItemsIsTheirOwnSum() {
    let items = [measuredItem(lowCuFt: 54, highCuFt: 63), measuredItem(lowCuFt: 2, highCuFt: 4)]
    let total = InventoryTotals.totalVolume(items)
    #expect(total?.lowCuFt == 56)
    #expect(total?.highCuFt == 67)
}

// --- ItemProjection.inventorySummary: the adapter 1d's wiring reads ---------------------------

@Test func inventorySummaryAdaptsEveryFieldTheMatcherNeeds() {
    let one = item(lowCuFt: 30, highCuFt: 45, lowLb: 100, highLb: 180)
    let summary = one.inventorySummary
    #expect(summary.label == one.label)
    #expect(summary.category == one.category)
    #expect(summary.quantity == one.quantity)
    #expect(summary.volumeRange == one.volumeRange)
    #expect(summary.weightRange == one.weightRange)
}
