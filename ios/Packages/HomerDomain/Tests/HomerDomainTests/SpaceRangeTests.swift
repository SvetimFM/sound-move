import Foundation
import HomerContracts
import Testing

@testable import HomerDomain

struct SpaceExamples: Decodable {
    let capacities: [[Double]]
    let boundaries: [Boundary]
    let lists: [Groups]
    struct Boundary: Decodable {
        let bedrooms: Int
        let low, high: Double
        let category: String
        let percent: Int
    }
    struct Groups: Decodable {
        let bands: [[Double]]
        let counts: [Int]
        let group: String
    }
    static func load() throws -> Self {
        try VectorFixtures.decode(Self.self, fromVector: "space-at-home.json")
    }
}

struct SpaceHome {
    let owner = UUID(), origin = UUID(), destination = UUID(), trip = UUID()
    let living = UUID(), garage = UUID(), bedroom = UUID()
    let clock = HLCGenerator(), phone = UUID()
    var context: CommandContext { .init(deviceId: phone, hlcGenerator: clock) }

    func item(
        _ label: String, _ low: Double, _ high: Double, id: UUID = UUID(), room: UUID? = nil,
        count: Int = 1, rangeCount: Int? = nil, approximate: Bool = false, category: ItemCategory = .furniture,
        plan: ItemDisposition = .undecided, fragile: Bool = false, valuable: Bool = false, notes: String? = nil,
        weightMissing: Bool = false
    ) -> ItemProjection {
        .init(
            id: id, householdId: owner, homeId: origin, roomId: room ?? living, label: label, category: category,
            quantity: count, quantityIsEstimate: approximate,
            volumeRange: .init(lowCuFt: low, highCuFt: high, confidence: 0.6, method: "heuristic"),
            weightRange: .init(lowLb: 0, highLb: weightMissing ? 0 : 50, confidence: 0.6, method: "heuristic"),
            dimensionRange: nil, fragile: fragile, disassemblyNotes: notes, disposition: plan,
            rangeQuantity: rangeCount, highValue: valuable)
    }

    func box(_ number: Int, _ items: [ItemProjection]) -> BoxProjection {
        .init(
            id: UUID(), householdId: owner, homeId: origin, roomId: living, number: number, contentsSummary: nil,
            fragile: false,
            captureIds: [], itemIds: items.map(\.id))
    }

    func board(
        _ items: [ItemProjection], band: HomeSizeBand? = .studio, boxes: [BoxProjection] = [],
        events: [EventEnvelope] = [], id: UUID? = nil
    ) -> MoveBoard {
        let move = MoveProjection(
            id: id ?? trip, householdId: owner, originHomeId: origin, destinationHomeId: destination,
            dateWindow: nil, captureIntent: .haveInventory)
        let places: [(UUID, String, RoomKind)] = [
            (living, "Front", .living), (bedroom, "Front", .bedroom), (garage, "Garage", .garage),
        ]
        let rooms = places.map { RoomProjection(id: $0.0, householdId: owner, homeId: origin, name: $0.1, kind: $0.2) }
        let address = Address(
            line1: "121 Private Place", line2: nil, city: "Seattle", region: "WA", postalCode: "", country: "US",
            latitude: nil, longitude: nil)
        let size = band.map {
            HomeSizeInfo(
                bedrooms: $0.bedrooms, floorArea: $0.floorArea, hasGarage: true, hasBasement: true, hasStorageUnit: true
            )
        }
        let homes = [
            HomeProjection(id: origin, householdId: owner, address: address, kind: nil),
            HomeProjection(id: destination, householdId: owner, address: address, kind: nil, size: size),
        ]
        return MoveBoard(move: move, homes: homes, rooms: rooms, items: items, boxes: boxes, events: events)
    }
}

@Suite struct SpaceRangeTests {
    let home = SpaceHome()
    func evaluate(_ list: [ItemProjection], _ volume: VolumeRange?) -> FitEvaluator.Result {
        FitEvaluator.evaluate(
            confirmedItems: list, totalRoomsCount: 3, destinationCapacity: volume,
            roomIDs: [home.bedroom, home.garage, home.living])
    }

    @Test func sameHomeBandsAndAllThresholdsAsTheGuide() throws {
        let book = try SpaceExamples.load()
        #expect(book.capacities.count == 6 && book.boundaries.count == 26)
        for (n, range) in book.capacities.enumerated() {
            let space = HomeCapacityEstimator.comfortableCapacity(bedrooms: n)
            #expect([space.lowCuFt, space.highCuFt] == range)
            #expect(space.confidence == 0.5 && space.method == "heuristic")
        }
        for row in book.boundaries {
            let capacity = HomeCapacityEstimator.comfortableCapacity(bedrooms: row.bedrooms)
            // The contract limits a single group to 2,000 ft³. A home can hold more.
            let parts = row.high > 2000 ? 2 : 1
            let list = (0..<parts).map { _ in
                home.item("Whole group", row.low / Double(parts), row.high / Double(parts), count: 12 / parts)
            }
            guard case .assessed(let result) = evaluate(list, capacity) else {
                Issue.record("Missing result for \(row)")
                continue
            }
            #expect(String(describing: result.verdict) == row.category)
            #expect(result.percentOfCapacity == row.percent)
            #expect(result.belongings.lowCuFt == row.low && result.belongings.highCuFt == row.high)
            #expect(result.partialInventoryCaption == "Based on 1 of 3 rooms")
            #expect(!result.headline.contains("Over by 0–"))
            if row.percent == 0 { #expect(result.headline.contains("less than 1%")) }
        }
    }

    @Test func anExactSharedEndpointAndASmallExcessAreDifferent() throws {
        let capacity = HomeCapacityEstimator.comfortableCapacity(bedrooms: 0)
        func result(_ low: Double, _ high: Double) -> String {
            guard case .assessed(let value) = evaluate([home.item("Line", low, high)], capacity) else { return "" }
            return value.headline
        }
        #expect(result(250, 250) == "At capacity or up to 100 ft³ over")
        #expect(result(250, 299.001) == "At capacity or up to 149.01 ft³ over")
        #expect(result(250.01, 250.09) == "Over by 0.01–100.09 ft³")
        #expect(result(250.00001, 250.001) == "Over by up to 100.01 ft³")
        let fixed = VolumeRange(lowCuFt: 250, highCuFt: 250, confidence: nil, method: nil)
        guard case .assessed(let fine) = evaluate([home.item("Line", 250.001, 250.005)], fixed) else {
            Issue.record("Missing fixed comparison")
            return
        }
        #expect(fine.headline == "Over by less than 0.01 ft³")
    }

    @Test func volumesAndRoomsMustReferToTheCurrentList() {
        let capacity = HomeCapacityEstimator.comfortableCapacity(bedrooms: 0)
        let ok = home.item("Sofa", 35, 50, weightMissing: true)
        let stale = home.item("Six chairs", 25, 60, count: 6, rangeCount: 5)
        let unknown = home.item("Books", 0, 0)
        let oversized = home.item("One group", 2000, 3000, count: 12)
        for invalid in [stale, unknown, oversized] {
            #expect(evaluate([ok, invalid], capacity) == .reviewSizes)
        }
        for bounds in [[0.0, 0.0], [-1, 1], [2, 1], [0, Double.infinity], [1, Double.nan]] {
            let bad = VolumeRange(lowCuFt: bounds[0], highCuFt: bounds[1], confidence: nil, method: nil)
            #expect(evaluate([ok], bad) == .destinationSizeUnknown)
        }
        #expect(evaluate([ok], nil) == .destinationSizeUnknown)
        let orphan = home.item("Lamp", 4, 5, room: UUID())
        let leaving = home.item("Chair", 9, 16, room: home.garage, plan: .donate)
        guard case .assessed(let report) = evaluate([ok, orphan, leaving], capacity) else {
            Issue.record("Usable volumes should stand on their own")
            return
        }
        #expect(report.belongings.highCuFt == 55 && report.roomsWithItemsCount == 2)
        #expect(report.partialInventoryCaption == "Based on 2 of 3 rooms")
    }

    @Test func rankingNeedsARealWordAndACurrentGroup() {
        let transparent = home.item("Transparent crate", 40, 55)
        let giant = home.item("Large chair", 600, 700, count: 6, rangeCount: 3)
        let guest = home.item("GUEST-room bed", 30, 42)
        let order = InventoryRanking.rank(items: [giant, guest, transparent], roomsById: [:])
        #expect(order.last?.id == giant.id)
        #expect(order.filter(\.isLikelyGuestOrSpare).map(\.id) == [guest.id])
    }
}
