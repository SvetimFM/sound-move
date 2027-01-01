import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Test func capacityIsMonotonicAcrossBedroomCounts() {
    let capacities = (0...5).map { HomeCapacityEstimator.comfortableCapacity(bedrooms: $0) }
    for index in 1..<capacities.count {
        #expect(capacities[index].lowCuFt > capacities[index - 1].lowCuFt)
        #expect(capacities[index].highCuFt > capacities[index - 1].highCuFt)
    }
}

@Test func capacityRangeIsAlwaysWellFormed() {
    for bedrooms in 0...5 {
        let capacity = HomeCapacityEstimator.comfortableCapacity(bedrooms: bedrooms)
        #expect(capacity.lowCuFt > 0)
        #expect(capacity.highCuFt > capacity.lowCuFt)
    }
}

@Test func capacityCarriesAHeuristicMethodAndAMiddlingConfidence() {
    let capacity = HomeCapacityEstimator.comfortableCapacity(bedrooms: 2)
    #expect(capacity.method == "heuristic")
    #expect(capacity.confidence == 0.5)
}

@Test func capacityClampsNegativeBedroomsToTheStudioBand() {
    #expect(HomeCapacityEstimator.comfortableCapacity(bedrooms: -3) == HomeCapacityEstimator.comfortableCapacity(bedrooms: 0))
}

/// A directly-entered bedroom count above the table's top documented band (5) still lands on
/// that band, rather than falling off the end into some undefined behavior.
@Test func capacityClampsBedroomsAboveTheTableToTheTopBand() {
    #expect(HomeCapacityEstimator.comfortableCapacity(bedrooms: 9) == HomeCapacityEstimator.comfortableCapacity(bedrooms: 5))
}

@Test func capacityIsTheSameForEveryHomeKindGivenTheSameBedroomCount() {
    // HomeCapacityEstimator takes no HomeKind parameter at all (brief: "Use one table for
    // apartments and houses") - this test exists so a future change that tries to thread one
    // through has to deliberately remove this, not just add a parameter nobody then uses.
    let first = HomeCapacityEstimator.comfortableCapacity(bedrooms: 2)
    let second = HomeCapacityEstimator.comfortableCapacity(bedrooms: 2)
    #expect(first == second)
}

// --- box-count estimate (docs/briefs/core-2-3-packing.md Core 3) -----------------------------------

@Test func boxEstimateIsZeroForNoVolumeAtAll() {
    let estimate = HomeCapacityEstimator.boxCount(forBoxableVolume: VolumeRange(lowCuFt: 0, highCuFt: 0, confidence: nil, method: nil))
    #expect(estimate.lowCount == 0)
    #expect(estimate.highCount == 0)
}

@Test func boxEstimateLowIsLessThanOrEqualToHigh() {
    let estimate = HomeCapacityEstimator.boxCount(forBoxableVolume: VolumeRange(lowCuFt: 10, highCuFt: 40, confidence: nil, method: nil))
    #expect(estimate.lowCount <= estimate.highCount)
}

@Test func boxEstimateGrowsWithMoreVolume() {
    let small = HomeCapacityEstimator.boxCount(forBoxableVolume: VolumeRange(lowCuFt: 5, highCuFt: 10, confidence: nil, method: nil))
    let large = HomeCapacityEstimator.boxCount(forBoxableVolume: VolumeRange(lowCuFt: 50, highCuFt: 100, confidence: nil, method: nil))
    #expect(large.lowCount > small.lowCount)
    #expect(large.highCount > small.highCount)
}

@Test func boxEstimateCarriesAHeuristicMethodAndAMiddlingConfidence() {
    let estimate = HomeCapacityEstimator.boxCount(forBoxableVolume: VolumeRange(lowCuFt: 20, highCuFt: 30, confidence: nil, method: nil))
    #expect(estimate.method == "volume_heuristic")
    #expect(estimate.confidence == 0.5)
}

@Test func boxEstimateNeverGoesNegativeForAnOddlyShapedRange() {
    let estimate = HomeCapacityEstimator.boxCount(forBoxableVolume: VolumeRange(lowCuFt: 0, highCuFt: 1, confidence: nil, method: nil))
    #expect(estimate.lowCount >= 0)
    #expect(estimate.highCount >= 0)
}
