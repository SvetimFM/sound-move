import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

private func sofa(confidence: RoomPlanObjectConfidence = .high) -> RoomPlanObject {
    RoomPlanObject(category: .sofa, widthFt: 7.0, lengthFt: 3.0, heightFt: 3.0, confidence: confidence)
}

/// A capture id for tests that don't care which one - every real `.measured` candidate sets
/// `sourceCaptureId` (security review fix round 1, L2), so `buildMeasured` requires one.
private let anyCaptureId = UUID()

// --- InventoryCandidateFactory.buildMeasured (docs/briefs/roomplan-1-capture-per-room.md: ------
// "candidate creation with measured volumes") -----------------------------------------------------

struct RoomPlanMeasuredCandidateTests {
    @Test func buildMeasuredProducesAMeasuredVolumeCenteredOnTheRawMeasurement() {
        let id = UUID()
        let candidate = InventoryCandidateFactory.buildMeasured(id: id, object: sofa(), sourceCaptureId: anyCaptureId)

        #expect(candidate.id == id)
        #expect(candidate.origin == .measured)
        #expect(candidate.status == .pending)
        #expect(candidate.category == .furniture)
        #expect(candidate.quantity == 1)
        #expect(candidate.volume.method == "measured")
        #expect(candidate.weight.method == "roomplan_category_estimate")
        #expect(candidate.weight.confidence == nil)
        #expect(candidate.volume.confidence == 0.95)
        #expect(candidate.dimensionRange?.confidence == 0.95)
        #expect(abs(candidate.weight.lowLb - 189) < 0.0001)
        #expect(abs(candidate.weight.highLb - 504) < 0.0001)
        #expect(candidate.reviewedWeight == candidate.weight)
        #expect(candidate.groupEstimates.last?.contains("estimated from size and category · confidence unknown") == true)
        #expect(candidate.dimensionRange?.method == "measured")
        #expect(candidate.sourceCaptureId == anyCaptureId)

        let measuredCuFt = 7.0 * 3.0 * 3.0
        #expect(candidate.volume.lowCuFt < measuredCuFt)
        #expect(candidate.volume.highCuFt > measuredCuFt)
        #expect(candidate.volume.lowCuFt <= candidate.volume.highCuFt)
    }

    @Test func buildMeasuredIsAlwaysPlausibleAndStructurallyValidWithNoSeenIn() {
        let candidate = InventoryCandidateFactory.buildMeasured(id: UUID(), object: sofa(), sourceCaptureId: anyCaptureId)
        #expect(candidate.plausible)
        #expect(candidate.implausibilityReason == nil)
        #expect(candidate.structurallyValid)
        #expect(candidate.seenIn.isEmpty)
        #expect(candidate.fragile == false)
    }

    @Test func buildMeasuredMapsConfidenceFromRoomPlansOwnLowMediumHigh() {
        let high = InventoryCandidateFactory.buildMeasured(id: UUID(), object: sofa(confidence: .high), sourceCaptureId: anyCaptureId)
        let medium = InventoryCandidateFactory.buildMeasured(id: UUID(), object: sofa(confidence: .medium), sourceCaptureId: anyCaptureId)
        let low = InventoryCandidateFactory.buildMeasured(id: UUID(), object: sofa(confidence: .low), sourceCaptureId: anyCaptureId)
        #expect(high.confidence > medium.confidence)
        #expect(medium.confidence > low.confidence)
        #expect(high.confidence >= 0.9)
        #expect(high.weight == medium.weight && medium.weight == low.weight)
        #expect(high.weight.confidence == nil && low.weight.confidence == nil)
        #expect(high.volume.confidence != low.volume.confidence)
        #expect(high.dimensionRange?.confidence != low.dimensionRange?.confidence)
    }

    @Test func buildMeasuredScalesWeightWithTheMeasuredVolumeWithinOneCategory() {
        let small = InventoryCandidateFactory.buildMeasured(
            id: UUID(), object: RoomPlanObject(category: .chair, widthFt: 2, lengthFt: 2, heightFt: 2, confidence: .high), sourceCaptureId: anyCaptureId,
        )
        let large = InventoryCandidateFactory.buildMeasured(
            id: UUID(), object: RoomPlanObject(category: .chair, widthFt: 4, lengthFt: 4, heightFt: 4, confidence: .high), sourceCaptureId: anyCaptureId,
        )
        #expect(large.weight.lowLb > small.weight.lowLb)
        #expect(large.weight.highLb > small.weight.highLb)
    }

    @Test func buildMeasuredGivesARoomPlanObjectCategoryAReadableDefaultLabel() {
        let washerDryer = InventoryCandidateFactory.buildMeasured(
            id: UUID(), object: RoomPlanObject(category: .washerDryer, widthFt: 2, lengthFt: 2, heightFt: 3, confidence: .high), sourceCaptureId: anyCaptureId,
        )
        #expect(washerDryer.label == "Washer dryer")
        #expect(washerDryer.category == .appliance)
    }

    @Test func buildMeasuredMapsAnUnknownCategoryToOtherWithoutCrashing() {
        let candidate = InventoryCandidateFactory.buildMeasured(
            id: UUID(), object: RoomPlanObject(category: .other, widthFt: 1, lengthFt: 1, heightFt: 1, confidence: .low), sourceCaptureId: anyCaptureId,
        )
        #expect(candidate.category == .other)
        #expect(candidate.label == "Other")
    }

    @Test func buildMeasuredPassesThroughDuplicateAndAlreadyInInventoryFlags() {
        let duplicateId = UUID()
        let candidate = InventoryCandidateFactory.buildMeasured(
            id: UUID(), object: sofa(), sourceCaptureId: anyCaptureId, duplicateOfCandidateIds: [duplicateId], alreadyInInventory: true,
        )
        #expect(candidate.duplicateOfCandidateIds == [duplicateId])
        #expect(candidate.alreadyInInventory)
    }

    // RoomPlan 1's own provenance rules: a `.measured` candidate cites the RoomPlan capture via
    // `Extractor(kind: .rule)`, never `.model`, and `Provenance.confidence` stays nil (the
    // convention for rule-extracted facts) even though the candidate's own VolumeRange carries a
    // real numeric confidence.
    @Test func measuredCandidateProvenanceCitesTheRoomPlanCaptureAsARuleExtractor() {
        let roomPlanCaptureId = UUID()
        let candidate = InventoryCandidateFactory.buildMeasured(id: UUID(), object: sofa(), sourceCaptureId: roomPlanCaptureId)
        let proposal = InventoryProposal(
            id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), task: "inventory_from_capture",
            model: "unused", runId: UUID(), roomNotes: nil, images: [], candidates: [candidate], createdAt: Date(),
            roomPlanCaptureId: roomPlanCaptureId,
        )

        let provenance = InventoryProvenanceBuilder.provenance(for: candidate, proposal: proposal)
        #expect(provenance.count == 1)
        #expect(provenance[0].source.kind == .capture)
        #expect(provenance[0].source.id == roomPlanCaptureId.uuidString)
        #expect(provenance[0].extractor.kind == .rule)
        #expect(provenance[0].extractor.model == nil)
        #expect(provenance[0].confidence == nil)
    }

    @Test func measuredCandidateProvenanceIsEmptyWhenTheCandidateHasNoSourceCaptureId() {
        // Not expected for a real `.measured` candidate (every real one sets it) - this is the
        // fail-closed path: no source to validate means no provenance, never a fabricated one.
        let measuredOriginNoSource = InventoryProposal.Candidate(
            id: UUID(), label: "Sofa", category: .furniture, quantity: 1, quantityIsEstimate: false,
            volume: VolumeRange(lowCuFt: 20, highCuFt: 30, confidence: 0.9, method: "measured"),
            weight: WeightRange(lowLb: 80, highLb: 120, confidence: 0.9, method: "measured"),
            dimensionRange: nil, seenIn: [], fragile: false, disassemblyNotes: nil, confidence: 0.9,
            plausible: true, implausibilityReason: nil, duplicateOfCandidateIds: [],
            status: .pending, committedItemId: nil, origin: .measured, sourceCaptureId: nil,
        )
        let proposal = InventoryProposal(
            id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), task: "inventory_from_capture",
            model: "unused", runId: UUID(), roomNotes: nil, images: [], candidates: [measuredOriginNoSource], createdAt: Date(),
            roomPlanCaptureId: UUID(),
        )
        #expect(InventoryProvenanceBuilder.provenance(for: measuredOriginNoSource, proposal: proposal).isEmpty)
    }

    /// Security review fix round 1, L2(b) - misattribution: a candidate carried forward from an
    /// *older* scan must keep citing its own `sourceCaptureId`, never whatever RoomPlan capture
    /// happens to be this proposal's current one (a newer scan from another household device,
    /// say) at the moment the proposal was built.
    @Test func measuredCandidateProvenanceCitesItsOwnSourceCaptureEvenWhenTheProposalsCurrentScanDiffers() {
        let olderScanCaptureId = UUID()
        let newerScanCaptureId = UUID()
        let candidateFromOlderScan = InventoryCandidateFactory.buildMeasured(id: UUID(), object: sofa(), sourceCaptureId: olderScanCaptureId)
        let proposal = InventoryProposal(
            id: UUID(), householdId: UUID(), homeId: UUID(), roomId: UUID(), task: "inventory_from_capture",
            model: "unused", runId: UUID(), roomNotes: nil, images: [], candidates: [candidateFromOlderScan], createdAt: Date(),
            roomPlanCaptureId: newerScanCaptureId,
        )

        let provenance = InventoryProvenanceBuilder.provenance(for: candidateFromOlderScan, proposal: proposal)
        #expect(provenance.count == 1)
        #expect(provenance[0].source.id == olderScanCaptureId.uuidString)
    }
}

// --- RoomPlanWeightPriors / RoomPlanCategoryMapping ---------------------------------------------

struct RoomPlanWeightPriorsTests {
    @Test func everyItemCategoryHasADensityEntry() {
        for category: ItemCategory in [
            .furniture, .appliance, .electronics, .boxes, .decor, .kitchenware, .books, .clothing,
            .outdoor, .fitness, .tools, .other,
        ] {
            guard let density = RoomPlanWeightPriors.density(for: category) else {
                Issue.record("no density entry for \(category)")
                continue
            }
            #expect(density.lowLbPerCuFt <= density.highLbPerCuFt)
            #expect(density.lowLbPerCuFt > 0)
        }
    }

    @Test func categoryMappingCoversEveryKnownRoomPlanCategory() {
        let known: [RoomPlanObjectCategory] = [
            .storage, .refrigerator, .stove, .bed, .sink, .washerDryer, .toilet, .bathtub, .oven,
            .dishwasher, .table, .sofa, .chair, .fireplace, .television, .stairs, .other,
        ]
        for category in known {
            // Never crashes, and never maps into a category with no density entry.
            let itemCategory = RoomPlanCategoryMapping.itemCategory(for: category)
            #expect(RoomPlanWeightPriors.density(for: itemCategory) != nil)
        }
    }

    @Test func anUnrecognizedRoomPlanCategoryMapsToOther() {
        #expect(RoomPlanCategoryMapping.itemCategory(for: .unrecognized("future_category")) == .other)
    }
}
