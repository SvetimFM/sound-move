import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct RoomPlanScaleTests {
    @Test func B3069AllPositiveWidthsWithSixDifferentSetsOfSides() throws {
        let id = UUID()
        var checked = 0
        for x in 1...1_000 {
            for (y, z, kind, light, heavy) in [
                (10, 10, RoomPlanObjectCategory.chair, 3, 8), (20, 30, .table, 3, 8),
                (19, 21, .bed, 3, 8), (15, 43, .television, 4, 10),
                (31, 58, .washerDryer, 5, 12), (999, 1_000, .other, 3, 8),
            ] {
                let size = RoomPlanObject(
                    category: kind, widthFt: Double(x) / 10, lengthFt: Double(y) / 10,
                    heightFt: Double(z) / 10, confidence: .high)
                let estimate = InventoryCandidateFactory.buildMeasured(id: id, object: size, sourceCaptureId: id)
                let dimension = try #require(estimate.dimensionRange)
                // Use integers throughout the oracle, including with raw
                // mapper inputs larger than an inventory row may accept.
                let units = x * y * z
                let span = max(x, y, z) * 12
                let expected = [
                    Double(units * 92) / 100_000, Double(units * 108) / 100_000,
                    Double(units * light) / 1_000, Double(units * heavy) / 1_000,
                    Double(span * 92) / 1_000, Double(span * 108) / 1_000,
                ]
                let actual = [
                    estimate.volume.lowCuFt, estimate.volume.highCuFt,
                    estimate.weight.lowLb, estimate.weight.highLb,
                    dimension.lowIn, dimension.highIn,
                ]
                try #require(actual == expected)
                checked += 1
            }
        }
        #expect(checked == 6_000)
    }

    @Test func B3069OtherPrecisionUsesAllSuppliedDigits() throws {
        // Never round someone else's finer size to the local scanner's
        // precision, even when the value differs by just one step.
        for width in [Double(6).nextDown, Double(6).nextUp, 6.0004, 6.0499, 6.05, 6.09001, 6.111_111, 100.0001] {
            let size = RoomPlanObject(
                category: .sofa, widthFt: width, lengthFt: 2, heightFt: 3, confidence: .medium)
            let candidate = InventoryCandidateFactory.buildMeasured(id: UUID(), object: size, sourceCaptureId: UUID())
            let volume = width * 2 * 3
            let low = volume * 0.92
            let high = volume * 1.08
            #expect(candidate.volume.lowCuFt == low && candidate.volume.highCuFt == high)
            #expect(candidate.weight.highLb == (low + high) / 2 * 8)
            #expect(candidate.dimensionRange?.lowIn == width * 12 * 0.92)
            #expect(candidate.weight.confidence == nil && candidate.weight.method == "roomplan_category_estimate")
        }
    }
}
