import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct StatedFigureTests {
    private struct Plan: Decodable {
        struct Record: Decodable {
            let volume: String
            let weight: String
            func read() throws -> ShipmentReading? {
                try .parse(volume: volume, weight: weight)
            }
            var mask: Int { (volume.isEmpty ? 0 : 1) + (weight.isEmpty ? 0 : 2) }
        }
        struct Row: Decodable {
            let id: String
            let offer: Record
            let request: Record
            let change: String?
            let gap: String
        }
        let comparisons: [Row]
        let invalidBoth: [String]
        let invalidVolume: [String]
    }

    @Test func bothFiguresAreOptionalAndOnlyAMatchingBasisHasADifference() throws {
        let plan = try VectorFixtures.decode(Plan.self, fromVector: "shipment-figures.json")
        var seen = Set<Int>()
        for row in plan.comparisons {
            let pair = try StatedFigures(original: row.offer.read(), reported: row.request.read())
            #expect(pair.change == row.change, "\(row.id)")
            #expect(pair.missing.rawValue == row.gap, "\(row.id)")
            #expect((pair.missing.explanation == nil) == (row.gap == "none"))
            #expect((pair.missing.question == nil) == (row.gap == "none"))
            let explanation = pair.missing.explanation ?? ""
            let question = pair.missing.question ?? ""
            if row.gap.hasSuffix("Weight") {
                #expect(explanation.contains("volume alone") && question.contains("pounds"))
            }
            if row.gap.hasSuffix("Volume") {
                #expect(explanation.contains("weight alone") && question.contains("cubic feet"))
            }
            if row.gap.hasPrefix("offer") { #expect(question.contains("offer")) }
            if row.gap.hasPrefix("request") { #expect(question.contains("request")) }
            seen.insert(row.offer.mask * 4 + row.request.mask)
        }
        #expect(seen == Set(0..<16))
        for raw in plan.invalidBoth {
            #expect(throws: MeasurementError.invalid) { try ShipmentReading.parse(volume: raw, weight: "10") }
            #expect(throws: MeasurementError.invalid) { try ShipmentReading.parse(volume: "10", weight: raw) }
        }
        for raw in plan.invalidVolume {
            #expect(throws: MeasurementError.invalid) { try ShipmentReading.parse(volume: raw, weight: "") }
            let valid = try #require(try ShipmentReading.parse(volume: "", weight: raw))
            #expect(valid.weight == Double(raw.replacingOccurrences(of: ",", with: "")))
        }
    }

    private func stated(_ volume: Double?, _ pounds: Double?) -> MoveMeasurementRecorded {
        MoveMeasurementRecorded(
            type: "move.measurement_recorded", moveId: UUID(), entryId: UUID(),
            volumeCuFt: volume, weightLb: pounds)
    }

    @Test func oneUnusableSyncedFigureCannotEraseOrRoundTheOther() throws {
        for wrong in [0.0, -1, 0.002, 120.235, 2_000_000.01, Double.nan, Double.infinity] {
            let badVolume = stated(wrong, 0.29)
            let badWeight = stated(0.29, wrong)
            #expect(ShipmentReading(badVolume)?.label == "0.29 lb")
            #expect(ShipmentReading(badWeight)?.label == "0.29 ft³")
            #expect(ShipmentReading.correctionNotice(badVolume)?.contains("volume") == true)
            #expect(ShipmentReading.correctionNotice(badWeight)?.contains("weight") == true)
            #expect(ShipmentReading(stated(wrong, wrong)) == nil)
            #expect(ShipmentReading(stated(wrong, nil)) == nil)
        }
        #expect(ShipmentReading.correctionNotice(stated(0.29, 1_000_000.91)) == nil)
        #expect(ShipmentReading.correctionNotice(stated(nil, nil)) == nil)
        #expect(ShipmentReading(stated(nil, nil)) == nil)
        #expect(ShipmentReading(stated(1_500_000, 1_500_000))?.label == "1,500,000 lb")
    }
}
