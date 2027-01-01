import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private typealias Record = InventoryDuplicateDetection.ConfirmedInventoryRecord
private typealias SeenCapture = InventoryDuplicateDetection.SeenCapture

private let box = BoundingBox(x: 0.1, y: 0.2, width: 0.3, height: 0.4)

// --- fix round 1 item 7: "Already in your inventory" --------------------------------------------

@Test func matchesOnSameCategoryAndEqualLabelIgnoringCaseAndWhitespace() {
    let existing = [Record(category: .furniture, label: "Blue sofa", seenIn: [])]
    #expect(InventoryDuplicateDetection.isAlreadyInInventory(label: "  blue SOFA ", category: .furniture, seenIn: [], existing: existing))
}

@Test func doesNotMatchADifferentLabelInTheSameCategory() {
    let existing = [Record(category: .furniture, label: "Blue sofa", seenIn: [])]
    #expect(!InventoryDuplicateDetection.isAlreadyInInventory(label: "Wooden dresser", category: .furniture, seenIn: [], existing: existing))
}

@Test func doesNotMatchTheSameLabelInADifferentCategory() {
    let existing = [Record(category: .furniture, label: "Box", seenIn: [])]
    #expect(!InventoryDuplicateDetection.isAlreadyInInventory(label: "Box", category: .boxes, seenIn: [], existing: existing))
}

@Test func matchesOnACaptureAndBoundingBoxOverlapEvenWithADifferentLabel() {
    let captureId = UUID()
    let existing = [Record(category: .furniture, label: "Blue sofa", seenIn: [SeenCapture(captureId: captureId, boundingBox: box)])]
    let overlapping = BoundingBox(x: 0.12, y: 0.22, width: 0.3, height: 0.4)
    #expect(
        InventoryDuplicateDetection.isAlreadyInInventory(
            label: "Sofa (re-scanned)", category: .furniture, seenIn: [SeenCapture(captureId: captureId, boundingBox: overlapping)], existing: existing,
        )
    )
}

@Test func doesNotMatchTheSameCaptureWithANonOverlappingBox() {
    let captureId = UUID()
    let existing = [Record(category: .furniture, label: "Blue sofa", seenIn: [SeenCapture(captureId: captureId, boundingBox: box)])]
    let elsewhereInTheSamePhoto = BoundingBox(x: 0.7, y: 0.7, width: 0.2, height: 0.2)
    #expect(
        !InventoryDuplicateDetection.isAlreadyInInventory(
            label: "Different item", category: .furniture, seenIn: [SeenCapture(captureId: captureId, boundingBox: elsewhereInTheSamePhoto)], existing: existing,
        )
    )
}

@Test func doesNotMatchAnOverlappingBoxInADifferentCapture() {
    let existing = [Record(category: .furniture, label: "Blue sofa", seenIn: [SeenCapture(captureId: UUID(), boundingBox: box)])]
    #expect(
        !InventoryDuplicateDetection.isAlreadyInInventory(
            label: "Different item", category: .furniture, seenIn: [SeenCapture(captureId: UUID(), boundingBox: box)], existing: existing,
        )
    )
}

@Test func anEmptyExistingListNeverMatches() {
    #expect(!InventoryDuplicateDetection.isAlreadyInInventory(label: "Blue sofa", category: .furniture, seenIn: [], existing: []))
}

// --- overlapRatio (IoU) ---------------------------------------------------------------------------

@Test func overlapRatioIsOneForIdenticalBoxes() {
    // Floating-point, not exact arithmetic (the intersection is computed via addition then
    // subtraction of the same values, which IEEE754 doesn't guarantee round-trips bit-exactly) -
    // a tight tolerance, not `==`, is the correct check here.
    #expect(abs(InventoryDuplicateDetection.overlapRatio(box, box) - 1.0) < 0.0001)
}

@Test func overlapRatioIsZeroForDisjointBoxes() {
    let other = BoundingBox(x: 0.8, y: 0.8, width: 0.1, height: 0.1)
    #expect(InventoryDuplicateDetection.overlapRatio(box, other) == 0.0)
}

@Test func overlapRatioIsZeroWhenEitherBoxIsNil() {
    #expect(InventoryDuplicateDetection.overlapRatio(nil, box) == 0.0)
    #expect(InventoryDuplicateDetection.overlapRatio(box, nil) == 0.0)
}

// --- RoomPlan 1: "deduplicated against photo-derived candidates in the same room" --------------
// (docs/briefs/roomplan-1-capture-per-room.md) - duplicateOfMeasured, used when AppEnvironment.
// findItems builds a fresh batch of photo candidates alongside this room's still-pending
// RoomPlan-measured ones.

private typealias Measured = InventoryDuplicateDetection.MeasuredCandidate

@Test func duplicateOfMeasuredMatchesOnSameCategoryAndEqualLabelIgnoringCaseAndWhitespace() {
    let measuredId = UUID()
    let measured = [Measured(id: measuredId, category: .furniture, label: "Sofa")]
    #expect(InventoryDuplicateDetection.duplicateOfMeasured(label: "  SOFA ", category: .furniture, measured: measured) == measuredId)
}

// Fix round 1 finding 1 (correctness review): exact-label matching almost never fires between
// RoomPlan's own generic labels ("Sofa") and the model's descriptive photo labels ("Gray
// sectional sofa"), so room totals double-counted. `duplicateOfMeasured` now matches cross-
// source on same category plus a shared whole word (in either direction), or on category alone
// when exactly one pending measured candidate of that category exists.

@Test func duplicateOfMeasuredMatchesAGenericRoomPlanLabelAgainstADescriptivePhotoLabel() {
    let measuredId = UUID()
    let measured = [Measured(id: measuredId, category: .furniture, label: "Sofa")]
    #expect(InventoryDuplicateDetection.duplicateOfMeasured(label: "Gray sectional sofa", category: .furniture, measured: measured) == measuredId)
}

@Test func duplicateOfMeasuredMatchesTheSameWordOverlapInTheOppositeDirection() {
    // The measured candidate's own label was edited (or RoomPlan's mapping produced something
    // more specific) to be the *longer*, more descriptive one; the fresh photo candidate is the
    // generic one this time. The word-overlap check doesn't care which side is which.
    let measuredId = UUID()
    let measured = [Measured(id: measuredId, category: .furniture, label: "Gray sectional sofa")]
    #expect(InventoryDuplicateDetection.duplicateOfMeasured(label: "Sofa", category: .furniture, measured: measured) == measuredId)
}

@Test func duplicateOfMeasuredFallsBackToCategoryOnlyWithExactlyOnePendingCandidateOfThatCategory() {
    // "White laundry unit" shares no word with "Washer dryer", but it's the only appliance
    // RoomPlan measured in this room, so there is nothing else it could plausibly be.
    let measuredId = UUID()
    let measured = [Measured(id: measuredId, category: .appliance, label: "Washer dryer")]
    #expect(InventoryDuplicateDetection.duplicateOfMeasured(label: "White laundry unit", category: .appliance, measured: measured) == measuredId)
}

/// Negative pair, same category, no word overlap, but *ambiguous*: two different pending
/// measured furniture candidates ("Bed", "Table") and a photo candidate ("Recliner") that
/// doesn't plausibly name either one. Unlike the single-candidate fallback above, matching on
/// category alone here would be a guess about *which* one - so this must return `nil`, not pick
/// either arbitrarily.
@Test func duplicateOfMeasuredReturnsNilWhenCategoryOnlyFallbackWouldBeAmbiguous() {
    let measured = [
        Measured(id: UUID(), category: .furniture, label: "Bed"),
        Measured(id: UUID(), category: .furniture, label: "Table"),
    ]
    #expect(InventoryDuplicateDetection.duplicateOfMeasured(label: "Recliner", category: .furniture, measured: measured) == nil)
}

@Test func duplicateOfMeasuredReturnsNilForTheSameLabelInADifferentCategory() {
    let measured = [Measured(id: UUID(), category: .furniture, label: "Box")]
    #expect(InventoryDuplicateDetection.duplicateOfMeasured(label: "Box", category: .boxes, measured: measured) == nil)
}

@Test func duplicateOfMeasuredReturnsNilWhenThereAreNoMeasuredCandidates() {
    #expect(InventoryDuplicateDetection.duplicateOfMeasured(label: "Sofa", category: .furniture, measured: []) == nil)
}

@Test func duplicateOfMeasuredReturnsTheFirstMatchWhenMoreThanOneMeasuredCandidateQualifies() {
    let firstId = UUID()
    let measured = [
        Measured(id: firstId, category: .furniture, label: "Sofa"),
        Measured(id: UUID(), category: .furniture, label: "Sofa"),
    ]
    #expect(InventoryDuplicateDetection.duplicateOfMeasured(label: "Sofa", category: .furniture, measured: measured) == firstId)
}
