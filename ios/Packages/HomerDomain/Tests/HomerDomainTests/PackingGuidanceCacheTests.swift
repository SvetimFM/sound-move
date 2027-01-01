import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func item(
    label: String = "Framed mirror", category: ItemCategory = .decor, quantity: Int = 1, fragile: Bool = true,
    disassemblyNotes: String? = nil, dimensionRange: DimensionRange? = nil,
    volumeRange: VolumeRange = VolumeRange(lowCuFt: 2, highCuFt: 4, confidence: 0.6, method: "category_prior"),
    weightRange: WeightRange = WeightRange(lowLb: 10, highLb: 25, confidence: 0.6, method: "category_prior"),
) -> ItemProjection {
    ItemProjection(
        id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), label: label, category: category,
        quantity: quantity, quantityIsEstimate: false, volumeRange: volumeRange, weightRange: weightRange,
        dimensionRange: dimensionRange, fragile: fragile, disassemblyNotes: disassemblyNotes,
    )
}

private let sampleActions: [GuidanceCard] = [.guidanceNoteAction(GuidanceNoteAction(type: "note", text: "Nothing unusual."))]

@Test func fingerprintIsEqualForTwoItemsWithTheSameRelevantFacts() {
    let a = item()
    let b = item() // a fresh UUID each time, but every fact the prompt reads is identical
    #expect(PackingGuidanceFingerprint(item: a) == PackingGuidanceFingerprint(item: b))
}

@Test func fingerprintChangesWhenTheLabelChanges() {
    let a = item(label: "Framed mirror")
    let b = item(label: "Unframed mirror")
    #expect(PackingGuidanceFingerprint(item: a) != PackingGuidanceFingerprint(item: b))
}

@Test func fingerprintChangesWhenFragileChanges() {
    let a = item(fragile: true)
    let b = item(fragile: false)
    #expect(PackingGuidanceFingerprint(item: a) != PackingGuidanceFingerprint(item: b))
}

@Test func fingerprintChangesWhenDisassemblyNotesChange() {
    let a = item(disassemblyNotes: nil)
    let b = item(disassemblyNotes: "Legs detach.")
    #expect(PackingGuidanceFingerprint(item: a) != PackingGuidanceFingerprint(item: b))
}

@Test func fingerprintChangesWhenAMeasuredRangeChanges() {
    let a = item(volumeRange: VolumeRange(lowCuFt: 2, highCuFt: 4, confidence: 0.6, method: "category_prior"))
    let b = item(volumeRange: VolumeRange(lowCuFt: 3, highCuFt: 5, confidence: 0.6, method: "category_prior"))
    #expect(PackingGuidanceFingerprint(item: a) != PackingGuidanceFingerprint(item: b))
}

@Test func fingerprintIsUnaffectedByTheItemsOwnIdentity() {
    // The item's `id` is never read by the prompt (packages/ai/src/tasks/packing-guidance.ts's
    // buildUserPrompt) - two items that are otherwise identical fingerprint the same even though
    // ItemProjection.id (checked via Hashable equality on the whole struct) always differs.
    let a = item()
    let b = item()
    #expect(a.id != b.id)
    #expect(PackingGuidanceFingerprint(item: a) == PackingGuidanceFingerprint(item: b))
}

@Test func decisionRegeneratesWhenNothingIsCachedYet() {
    let decision = PackingGuidanceCachePolicy.decision(for: item(), cached: nil)
    #expect(decision == .regenerate)
}

@Test func decisionReusesTheCachedCardsWhenTheItemHasNotChanged() {
    let original = item()
    let cached = PackingGuidanceCacheEntry(fingerprint: PackingGuidanceFingerprint(item: original), actions: sampleActions, generatedAt: Date())

    let decision = PackingGuidanceCachePolicy.decision(for: original, cached: cached)

    #expect(decision == .reuse(sampleActions))
}

@Test func decisionRegeneratesWhenTheItemHasChangedSinceItWasCached() {
    let original = item(label: "Framed mirror")
    let cached = PackingGuidanceCacheEntry(fingerprint: PackingGuidanceFingerprint(item: original), actions: sampleActions, generatedAt: Date())

    let changed = item(label: "Framed mirror", disassemblyNotes: "Frame now detaches from its stand.")
    let decision = PackingGuidanceCachePolicy.decision(for: changed, cached: cached)

    #expect(decision == .regenerate)
}
