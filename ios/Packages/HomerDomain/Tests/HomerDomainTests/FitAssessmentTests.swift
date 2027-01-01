import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(
    lowCuFt: Double, highCuFt: Double, roomId: UUID = UUID(), category: ItemCategory = .furniture,
    disposition: ItemDisposition = .undecided, label: String = "Item",
) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: roomId, label: label, category: category,
        quantity: 1, quantityIsEstimate: false,
        volumeRange: VolumeRange(lowCuFt: lowCuFt, highCuFt: highCuFt, confidence: 0.6, method: "inventory_from_capture"),
        weightRange: WeightRange(lowLb: 10, highLb: 20, confidence: 0.6, method: "inventory_from_capture"),
        dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: disposition,
    )
}

// --- destination size / inventory presence -----------------------------------------------------

@Test func evaluateReturnsDestinationSizeUnknownWhenCapacityIsNil() {
    let result = FitEvaluator.evaluate(confirmedItems: [item(lowCuFt: 10, highCuFt: 20)], totalRoomsCount: 1, destinationCapacity: nil)
    #expect(result == .destinationSizeUnknown)
}

@Test func evaluateReturnsNoInventoryYetWhenThereAreNoMovingItems() {
    let capacity = VolumeRange(lowCuFt: 100, highCuFt: 200, confidence: 0.5, method: "heuristic")
    #expect(FitEvaluator.evaluate(confirmedItems: [], totalRoomsCount: 2, destinationCapacity: capacity) == .noInventoryYet)

    // Every item set aside (nothing left moving) is the same as no inventory for this purpose.
    let allSetAside = [item(lowCuFt: 10, highCuFt: 20, disposition: .donate)]
    #expect(FitEvaluator.evaluate(confirmedItems: allSetAside, totalRoomsCount: 1, destinationCapacity: capacity) == .noInventoryYet)
}

// --- verdicts at the boundaries ------------------------------------------------------------------

@Test func verdictIsComfortableWhenBelongingsHighExactlyMeetsCapacityLow() throws {
    let capacity = VolumeRange(lowCuFt: 100, highCuFt: 200, confidence: 0.5, method: "heuristic")
    let items = [item(lowCuFt: 40, highCuFt: 100)]
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.verdict == .comfortable)
}

@Test func verdictIsTightJustPastTheComfortableBoundary() throws {
    let capacity = VolumeRange(lowCuFt: 100, highCuFt: 200, confidence: 0.5, method: "heuristic")
    let items = [item(lowCuFt: 40, highCuFt: 100.0001)]
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.verdict == .tight)
}

@Test func verdictIsOverWhenBelongingsLowExactlyMeetsCapacityHigh() throws {
    let capacity = VolumeRange(lowCuFt: 100, highCuFt: 200, confidence: 0.5, method: "heuristic")
    let items = [item(lowCuFt: 200, highCuFt: 260)]
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.verdict == .over)
    #expect(assessment.excessLowCuFt == 0)
    #expect(assessment.excessHighCuFt == 160)
}

@Test func verdictIsTightJustShortOfTheOverBoundary() throws {
    let capacity = VolumeRange(lowCuFt: 100, highCuFt: 200, confidence: 0.5, method: "heuristic")
    let items = [item(lowCuFt: 199.9999, highCuFt: 260)]
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.verdict == .tight)
}

@Test func percentOfCapacityUsesBothMidpoints() throws {
    let capacity = VolumeRange(lowCuFt: 150, highCuFt: 250, confidence: 0.5, method: "heuristic") // midpoint 200
    let items = [item(lowCuFt: 270, highCuFt: 330)] // midpoint 300 -> 150%
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.percentOfCapacity == 150)
}

// --- partial inventory ("Based on 3 of 6 rooms") -------------------------------------------------

@Test func partialInventoryCaptionNamesScannedAndTotalRooms() throws {
    let capacity = VolumeRange(lowCuFt: 100, highCuFt: 200, confidence: 0.5, method: "heuristic")
    let roomA = UUID()
    let roomB = UUID()
    let items = [item(lowCuFt: 10, highCuFt: 20, roomId: roomA), item(lowCuFt: 5, highCuFt: 10, roomId: roomB)]
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 6, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.roomsWithItemsCount == 2)
    #expect(assessment.totalRoomsCount == 6)
    #expect(assessment.partialInventoryCaption == "Based on 2 of 6 rooms")
}

@Test func partialInventoryCaptionIsNilOnceEveryRoomHasBeenScanned() throws {
    let capacity = VolumeRange(lowCuFt: 100, highCuFt: 200, confidence: 0.5, method: "heuristic")
    let roomId = UUID()
    let items = [item(lowCuFt: 10, highCuFt: 20, roomId: roomId)]
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.partialInventoryCaption == nil)
}

// --- disposition effects on totals ---------------------------------------------------------------

@Test func setAsideItemsAreExcludedFromBelongingsButRoomCoverageStillCountsThem() throws {
    let capacity = VolumeRange(lowCuFt: 10, highCuFt: 20, confidence: 0.5, method: "heuristic")
    let roomId = UUID()
    let items = [
        item(lowCuFt: 50, highCuFt: 80, roomId: roomId, disposition: .move),
        item(lowCuFt: 40, highCuFt: 60, roomId: roomId, disposition: .donate), // set aside: excluded from belongings
    ]
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.belongings.lowCuFt == 50)
    #expect(assessment.belongings.highCuFt == 80)
    // The room was still scanned, even though one of its items was set aside.
    #expect(assessment.roomsWithItemsCount == 1)
}

@Test func undecidedCountsTheSameAsMoveForBelongings() throws {
    let capacity = VolumeRange(lowCuFt: 10, highCuFt: 20, confidence: 0.5, method: "heuristic")
    let withMove = [item(lowCuFt: 30, highCuFt: 40, disposition: .move)]
    let withUndecided = [item(lowCuFt: 30, highCuFt: 40, disposition: .undecided)]
    guard case .assessed(let moveAssessment) = FitEvaluator.evaluate(confirmedItems: withMove, totalRoomsCount: 1, destinationCapacity: capacity),
        case .assessed(let undecidedAssessment) = FitEvaluator.evaluate(confirmedItems: withUndecided, totalRoomsCount: 1, destinationCapacity: capacity)
    else {
        Issue.record("expected both to assess")
        return
    }
    #expect(moveAssessment.belongings == undecidedAssessment.belongings)
}

// --- headline copy ---------------------------------------------------------------------------

@Test func headlineNamesThePercentageForComfortableAndTight() throws {
    let capacity = VolumeRange(lowCuFt: 150, highCuFt: 250, confidence: 0.5, method: "heuristic") // midpoint 200
    let comfortableItems = [item(lowCuFt: 60, highCuFt: 100)] // high (100) <= capacity low (150)
    guard case .assessed(let comfortable) = FitEvaluator.evaluate(confirmedItems: comfortableItems, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(comfortable.headline.contains("Fits comfortably"))
    #expect(comfortable.headline.contains("\(comfortable.percentOfCapacity)%"))
}

@Test func headlineNamesTheExcessRangeWhenOver() throws {
    let capacity = VolumeRange(lowCuFt: 100, highCuFt: 200, confidence: 0.5, method: "heuristic")
    let items = [item(lowCuFt: 220, highCuFt: 260)]
    guard case .assessed(let assessment) = FitEvaluator.evaluate(confirmedItems: items, totalRoomsCount: 1, destinationCapacity: capacity) else {
        Issue.record("expected an assessment")
        return
    }
    #expect(assessment.verdict == .over)
    #expect(assessment.headline == "Over by 20\u{2013}160 ft\u{00B3}")
}

// --- InventoryTotals.movingItems/setAsideItems: the running totals the screen shows live --------

@Test func movingItemsIncludesMoveAndUndecidedOnly() {
    let items = [
        item(lowCuFt: 1, highCuFt: 2, disposition: .move),
        item(lowCuFt: 1, highCuFt: 2, disposition: .undecided),
        item(lowCuFt: 1, highCuFt: 2, disposition: .sell),
        item(lowCuFt: 1, highCuFt: 2, disposition: .donate),
        item(lowCuFt: 1, highCuFt: 2, disposition: .storage),
        item(lowCuFt: 1, highCuFt: 2, disposition: .discard),
    ]
    #expect(InventoryTotals.movingItems(items).count == 2)
    #expect(InventoryTotals.setAsideItems(items).count == 4)
}

@Test func freedVolumeTracksWhateverIsCurrentlySetAside() {
    let sofa = item(lowCuFt: 70, highCuFt: 90, disposition: .donate)
    let lamp = item(lowCuFt: 3, highCuFt: 5, disposition: .move)
    let freed = InventoryTotals.totalVolume(InventoryTotals.setAsideItems([sofa, lamp]))
    #expect(freed?.lowCuFt == 70)
    #expect(freed?.highCuFt == 90)
}
