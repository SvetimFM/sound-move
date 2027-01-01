import HomerContracts
import Testing

@testable import HomerDomain

private func check(_ description: String, passed: Bool, reason: String? = nil, itemIndices: [Int]) -> InventoryCheck {
    InventoryCheck(description: description, passed: passed, reason: reason, itemIndices: itemIndices)
}

@Test func everyItemDefaultsToCleanWhenTheReportSaysNothingAboutIt() {
    let report = InventoryVerificationReport(structuralChecks: [], plausibilityChecks: [], duplicateFlags: [])
    let flags = InventoryVerificationFlags.flagsByItemIndex(report: report, itemCount: 3)
    #expect(flags.count == 3)
    for index in 0..<3 {
        #expect(flags[index] == .clean)
    }
}

@Test func aFailedPlausibilityCheckMarksOnlyItsOwnItemImplausible() {
    let report = InventoryVerificationReport(
        structuralChecks: [],
        plausibilityChecks: [
            check("item 0 ('Blue sofa', furniture): plausibility vs 'sofa' prior (x1)", passed: true, itemIndices: [0]),
            check(
                "item 1 ('Tiny lamp', decor): plausibility vs 'decor' prior (x1)", passed: false,
                reason: "weight 400-500 lb does not overlap the typical 1-10 lb (1-10 lb x1)", itemIndices: [1],
            ),
        ],
        duplicateFlags: [],
    )
    let flags = InventoryVerificationFlags.flagsByItemIndex(report: report, itemCount: 2)
    #expect(flags[0]?.plausible == true)
    #expect(flags[1]?.plausible == false)
    #expect(flags[1]?.implausibilityReason?.contains("400-500 lb") == true)
}

@Test func aDuplicateFlagMarksBothItemsOfThePair() {
    let report = InventoryVerificationReport(
        structuralChecks: [],
        plausibilityChecks: [],
        duplicateFlags: [
            check(
                "item 1 ('Blue sofa') and item 3 ('Blue sofa') may be the same object", passed: false,
                reason: "both are category 'furniture', seen in image 0 and image 1 respectively - check whether this is one item counted twice",
                itemIndices: [1, 3],
            )
        ],
    )
    let flags = InventoryVerificationFlags.flagsByItemIndex(report: report, itemCount: 4)
    #expect(flags[1]?.duplicateOfIndices == [3])
    #expect(flags[3]?.duplicateOfIndices == [1])
    #expect(flags[0]?.duplicateOfIndices.isEmpty == true)
    #expect(flags[2]?.duplicateOfIndices.isEmpty == true)
}

@Test func anOutOfRangeItemIndexIsSkippedRatherThanThrowing() {
    let report = InventoryVerificationReport(
        structuralChecks: [], plausibilityChecks: [check("room overall looks cluttered", passed: false, reason: "clutter", itemIndices: [99])],
        duplicateFlags: [],
    )
    let flags = InventoryVerificationFlags.flagsByItemIndex(report: report, itemCount: 2)
    #expect(flags[0] == .clean)
    #expect(flags[1] == .clean)
}

// Fix round 1 item 3: "items that fail any structural check aren't eligible for Confirm all".
@Test func aFailedStructuralCheckMarksOnlyItsOwnItemStructurallyInvalid() {
    let report = InventoryVerificationReport(
        structuralChecks: [
            check("item 0 ('Blue sofa'): weight range", passed: true, itemIndices: [0]),
            check("item 1 ('Lamp'): image reference", passed: false, reason: "seenInImageIndex 9 is out of range for the 2 image(s) sent", itemIndices: [1]),
        ],
        plausibilityChecks: [], duplicateFlags: [],
    )
    let flags = InventoryVerificationFlags.flagsByItemIndex(report: report, itemCount: 2)
    #expect(flags[0]?.structurallyValid == true)
    #expect(flags[1]?.structurallyValid == false)
}

// Fix round 1 item 4 ("structured duplicate pairs"): this is the exact scenario that broke the
// old description-parsing approach - item 0's own *label* contains the literal substring
// " and item 7", which `duplicatePair(fromDescription:)` (removed) would have matched as the
// description's real second index (7) instead of the genuine pair (0, 2). Reading `itemIndices`
// instead is immune to this, regardless of what either label says.
@Test func aDuplicateFlagResolvesCorrectlyEvenWhenAnItemsOwnLabelContainsAndItemNText() {
    let report = InventoryVerificationReport(
        structuralChecks: [],
        plausibilityChecks: [],
        duplicateFlags: [
            check(
                "item 0 ('Sofa and item 7 units, blue') and item 2 ('Sofa') may be the same object", passed: false,
                reason: "both are category 'furniture', seen in image 0 and image 1 respectively - check whether this is one item counted twice",
                itemIndices: [0, 2],
            )
        ],
    )
    let flags = InventoryVerificationFlags.flagsByItemIndex(report: report, itemCount: 3)
    #expect(flags[0]?.duplicateOfIndices == [2])
    #expect(flags[2]?.duplicateOfIndices == [0])
    #expect(flags[1]?.duplicateOfIndices.isEmpty == true)
}
