import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Test func guidanceCopyMatchesTheBriefsOwnExample() {
    let guidance = WalkthroughSession.GuidanceEntry(
        id: "g1", kind: .zoomIn, target: "the bookshelf", reason: "I can see books but can't count them",
        priority: .high, outcome: .pending, frameReference: nil, keyframeId: nil, stepIndex: 0,
    )
    #expect(WalkthroughGuidanceCopy.line(for: guidance) == "Zoom in on the bookshelf \u{00B7} I can see books but can't count them")
}

@Test func itemChipTextMarksAnEstimatedQuantityWithATilde() {
    let estimated = WalkthroughSession.ProposedItem(
        ref: "a", label: "medium boxes of books", category: .boxes, quantity: 6, quantityIsEstimate: true,
        volume: VolumeRange(lowCuFt: 1, highCuFt: 2, confidence: 0.5, method: "test"),
        weight: WeightRange(lowLb: 1, highLb: 2, confidence: 0.5, method: "test"), dimensionRange: nil,
        fragile: false, disassemblyNotes: nil, confidence: 0.6, basis: .seen, basisReason: nil,
        frameReference: nil, keyframeId: nil, stepIndex: 0,
    )
    #expect(WalkthroughItemChipCopy.chipText(for: estimated) == "\u{2713} ~6 medium boxes of books")

    let exact = WalkthroughSession.ProposedItem(
        ref: "b", label: "Sectional sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
        volume: estimated.volume, weight: estimated.weight, dimensionRange: nil, fragile: false,
        disassemblyNotes: nil, confidence: 0.9, basis: .seen, basisReason: nil, frameReference: nil,
        keyframeId: nil, stepIndex: 0,
    )
    #expect(WalkthroughItemChipCopy.chipText(for: exact) == "\u{2713} Sectional sofa")
}

@Test func coverageLineJoinsCoverageAndRemainingAreas() {
    let status = WalkthroughStep.RoomStatus(coverage: .mostlyCovered, remainingAreas: ["closet", "under the bed"], summary: "ignored here")
    #expect(WalkthroughCoverageCopy.line(for: status) == "Mostly covered \u{00B7} still to check: closet, under the bed")
}

@Test func coverageLineDropsTheRemainingAreasClauseWhenThereAreNone() {
    let status = WalkthroughStep.RoomStatus(coverage: .complete, remainingAreas: [], summary: "ignored here")
    #expect(WalkthroughCoverageCopy.line(for: status) == "Covered")
}

@Test func coverageLineIsNilWithNoStatusYet() {
    #expect(WalkthroughCoverageCopy.line(for: nil) == nil)
}
