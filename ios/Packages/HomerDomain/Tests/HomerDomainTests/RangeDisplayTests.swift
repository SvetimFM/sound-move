import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

@Suite struct RangeDisplayTests {
    @Test func exactHundredthsDoNotGainOrLoseABoundary() {
        var changes = 0
        var inward = 0
        for cent in 0...100_000 {
            let x = Double(cent) / 100
            if InventoryPrecision.edge(x, upper: true) != x || InventoryPrecision.edge(x, upper: false) != x {
                changes += 1
            }
            let fine = x + (cent.isMultiple(of: 2) ? 0.00001 : 0.00999)
            if InventoryPrecision.edge(fine, upper: true) < fine || InventoryPrecision.edge(fine, upper: false) > fine {
                inward += 1
            }
        }
        #expect(changes == 0)
        #expect(inward == 0)
        #expect(InventoryPrecision.range(0.29, 0.29) == "0.29")
        #expect(InventoryPrecision.range(0.289, 0.291) == "0.28–0.3")
        #expect(InventoryPrecision.range(0.161, 0.164) == "0.16–0.17")
        #expect(InventoryPrecision.range(0.001, 0.003) == "0–0.01")
        #expect(InventoryPrecision.range(999.999, 1000.001) == "999.99–1,000.01")
        #expect(InventoryPrecision.range(0, Double.nan) == "Unknown")
        #expect(InventoryPrecision.range(1, 0.1) == "Unknown")
        #expect(InventoryPrecision.range(-1, 0.1) == "Unknown")
    }

    @Test func theLocalBookTableHasDecimalBoundsWithoutChangingHistoricalProducts() {
        let row = InventoryLine("Libro", quantity: 247, size: .book)
        #expect(row.volume.highCuFt == 0.14 * 247)
        #expect(row.weight.lowLb == 0.4 * 247)
        let volume = InventoryPrecision.recorded(row.volume, count: 247)
        let weight = InventoryPrecision.recorded(row.weight, count: 247)
        #expect(volume.lowCuFt == 7.41 && volume.highCuFt == 34.58)
        #expect(weight.lowLb == 98.8 && weight.highLb == 741)
        #expect(InventoryPrecision.recorded(row.volume, count: 246) == row.volume)
        let near = VolumeRange(
            lowCuFt: row.volume.lowCuFt.nextUp, highCuFt: row.volume.highCuFt,
            confidence: 0.3, method: "packed_size_v1")
        #expect(InventoryPrecision.recorded(near, count: 247) == near)
        let scan = VolumeRange(
            lowCuFt: row.volume.lowCuFt, highCuFt: row.volume.highCuFt,
            confidence: 0.95, method: "measured")
        #expect(InventoryPrecision.recorded(scan, count: 247) == scan)
        #expect(InventoryPrecision.range(volume.lowCuFt, volume.highCuFt) == "7.41–34.58")
    }

    @Test func groupsAndTotalsUseRecordedDecimalsOnce() {
        for n in [1, 2, 3, 7, 19, 100, 500] {
            let line = InventoryLine("Shirts", quantity: n, size: .clothing)
            let space = InventoryPrecision.recorded(line.volume, count: n)
            let pounds = InventoryPrecision.recorded(line.weight, count: n)
            #expect(space.lowCuFt == Double(10 * n) / 100)
            #expect(space.highCuFt == Double(60 * n) / 100)
            #expect(pounds.lowLb == Double(20 * n) / 100)
            #expect(pounds.highLb == Double(300 * n) / 100)
        }
        #expect(InventoryPrecision.sum([0.1, 0.2]) == 0.3)
        #expect(InventoryPrecision.sum([0.29, 0.01]) == 0.3)
        #expect(InventoryPrecision.sum(Array(repeating: 0.29, count: 2000)) == 580)
        let fields = [0.001, 4.897, 0.002, 495.1]
        for i in fields.indices {
            let test = Array(fields[i...]) + Array(fields[..<i])
            #expect(InventoryPrecision.sum(test) == 500)
        }
        #expect(InventoryPrecision.sum([Double.leastNonzeroMagnitude]) > 0)
    }
}

extension CrewHandoutTests {
    @Test func theLoadTheDriverSeesAgreesWithTheLimitAtTheBoundary() throws {
        let groups = (1...10).map { n in
            ItemProjection(
                id: UUID(), householdId: owner, homeId: home, roomId: r,
                label: "Towel \(n)", category: .clothing, quantity: 5, quantityIsEstimate: false,
                volumeRange: .init(lowCuFt: 0.29, highCuFt: 0.75, confidence: 0.29, method: "household_review"),
                weightRange: .init(lowLb: 0.1, highLb: 0.29, confidence: 0.75, method: "household_review"),
                dimensionRange: nil, fragile: false, disassemblyNotes: nil, disposition: .move)
        }
        let move = board(groups)
        let band = try #require(InventoryBand(move.moving))
        #expect(band == InventoryBand(Array(groups.reversed())))
        #expect(band.range == "2.9–7.5 ft³ · 1–2.9 lb")
        #expect(band.range == move.transportSize)
        #expect(band.basis.contains("29%"))
        #expect(CrewList(move).copy().text.contains("0.1–0.29 lb"))
        let equipment = try Equipment.custom(volume: "10", payload: "2.90")
        let check = EquipmentSizing(move).result(for: equipment)
        #expect(check.byVolume == 1...1 && check.byWeight == 1...1)
        let carton = Carton(id: UUID(), roomId: r, style: .small, contents: groups)
        #expect(carton.highVolume == 7.5 && carton.highLb == 2.9)
    }
}
