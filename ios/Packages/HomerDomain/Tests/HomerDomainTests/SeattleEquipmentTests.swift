import Foundation
import HomerContracts
import Testing
@testable import HomerDomain

private struct Load {
    let move = MoveProjection(id: UUID(), householdId: UUID(), originHomeId: UUID(), destinationHomeId: UUID(),
                              dateWindow: nil, captureIntent: .quickEstimate)
    let room = UUID()
    var items: [ItemProjection] = []
    var boxes: [BoxProjection] = []
    var board: MoveBoard { .init(move: move, items: items, boxes: boxes) }

    @discardableResult mutating func insert(_ name: String = "Books", _ low: Double = 10, _ high: Double = 20, _ lowLb: Double = 10,
        _ highLb: Double = 30, count: Int = 25, disposition: ItemDisposition = .undecided,
        side: Double? = nil, fragile: Bool = false, valuable: Bool = false) -> UUID {
        let id = UUID()
        items.append(.init(id: id, householdId: move.householdId, homeId: move.originHomeId, roomId: room,
            label: name, category: .books, quantity: count, quantityIsEstimate: false,
            volumeRange: .init(lowCuFt: low, highCuFt: high, confidence: 0.5, method: "test"),
            weightRange: .init(lowLb: lowLb, highLb: highLb, confidence: 0.3, method: "test"),
            dimensionRange: side.map { .init(lowIn: $0, highIn: $0, confidence: nil, method: "test") },
            fragile: fragile, disassemblyNotes: nil, disposition: disposition, highValue: valuable))
        return id
    }
    mutating func box(_ ids: [UUID], _ summary: String?) {
        boxes.append(.init(id: UUID(), householdId: move.householdId, homeId: move.originHomeId, roomId: room, number: boxes.count + 1,
                           contentsSummary: summary, fragile: false, captureIds: [], itemIds: ids, custodyByPoint: [:]))
    }
}

@Suite struct SeattleEquipmentTests {
    @Test func knownExamplesAreSourcedAndEstimatesUseBothLimits() throws {
        #expect(Set(Equipment.examples.map(\.id)).count == 10)
        for model in Equipment.examples {
            #expect(model.checked != nil && !model.references.isEmpty)
            #expect(model.references.allSatisfy { $0.scheme == "https" })
            #expect(model.capacity != nil && model.payload != nil)
        }
        let pods = Equipment.examples.filter { $0.id.hasPrefix("pod-") }
        #expect(pods.allSatisfy { $0.approximate && $0.references.count == 2 })
        #expect(pods.map(\.capacity) == [292.5,603.75,813.75])
        #expect(pods.map(\.payload) == [5200,4700,4200])
        var load = Load()
        load.insert("Furniture", 350, 420, 500, 600)
        load.insert("Set aside", 1_900, 2_000, 4_500, 5_000, disposition: .donate)
        let plan = EquipmentSizing(load.board)
        #expect(plan.band?.volume.highCuFt == 420 && plan.band?.weight.highLb == 600)
        #expect(plan.undecided == 1 && plan.band?.confidence == 0.3)
        let container = try #require(plan.suggestions.first { $0.id == "ubox" })
        #expect(container.byWeight == 1...1 && container.byVolume == 2...3)
        #expect(container.summary == "2–3 containers")
        #expect(plan.guidance.contains("15 ft"))
    }

    @Test func exactlyAtAMarginAndOneHundredthOverIt() throws {
        let unit = try Equipment.custom(volume: "100", payload: "1,000")
        var load = Load()
        load.insert("Chairs", 75, 75, 1_000, 1_000)
        let first = EquipmentSizing(load.board).result(for: unit)
        #expect(first.units == 1...1)
        load.insert("Letter", 0.01, 0.01, 0.01, 0.01)
        let second = EquipmentSizing(load.board).result(for: unit)
        #expect(second.byVolume == 1...2)
        #expect(second.byWeight == 2...2)
        #expect(second.units == 2...2)
        var other = Load()
        other.insert("Books", 85, 85, 20, 40, disposition: .move)
        #expect(EquipmentSizing(other.board).result(for: unit).units == 1...2)
        other.insert("Extra", 0.01, 0.01)
        #expect(EquipmentSizing(other.board).result(for: unit).units == 2...2)
    }

    @Test func aLargerTruckCanHaveLessPayload() throws {
        var load = Load()
        load.insert("Books A", 40, 50, 3000, 3100)
        load.insert("Books B", 40, 50, 3000, 3100)
        let comparison = EquipmentSizing(load.board)
        let smaller = try #require(comparison.suggestions.first { $0.id == "truck-15" })
        let larger = try #require(comparison.suggestions.first { $0.id == "truck-20" })
        #expect(smaller.units == 1...1)
        #expect(larger.byVolume == 1...1)
        #expect(larger.byWeight == 2...2 && larger.summary == "2 loads")
        #expect(comparison.guidance.contains("15 ft"))
    }

    @Test func oneHugeObjectCannotBeSplitAcrossLoadsByArithmetic() throws {
        var load = Load()
        load.insert("Carved panel", 10, 15, 1990, 2010, count: 1, side: 100)
        let row = try #require(EquipmentSizing(load.board).suggestions.first { $0.id == "ubox" })
        #expect(row.checkWeight == ["Carved panel"] && row.checkLength == ["Carved panel"])
        #expect(row.byWeight == 1...2 && row.units == nil)
        #expect(row.summary.contains("Weigh"))
        var long = Load()
        long.insert("Beam", 3, 4, 10, 12, count: 1, side: 420)
        #expect(EquipmentSizing(long.board).suggestions.allSatisfy { $0.units == nil && $0.summary.contains("Measure") })
    }

    @Test func missingCapacityAndIncompleteOrUnlinkedInventoryCannotReturnAnAllClear() throws {
        var load = Load()
        #expect(EquipmentSizing(load.board).suggestions.allSatisfy { $0.units == nil })
        let id = load.insert("Books", 5, 9, 9, 13, count: 1)
        let plan = EquipmentSizing(load.board)
        let absent = try Equipment.custom(volume: "50", payload: "")
        #expect(plan.result(for: absent).byWeight == nil && plan.result(for: absent).units == nil)
        #expect(throws: MeasurementError.invalid) { try Equipment.custom(volume: "-1", payload: "10") }
        load.box([id], "Books")
        #expect(EquipmentSizing(load.board).boxesToReview == 0)
        load.box([], "Other belongings")
        let partial = EquipmentSizing(load.board)
        #expect(partial.guidance.contains("Partial") && partial.boxesToReview == 1)
        #expect(partial.band?.volume.highCuFt == 9)
        load.insert("Unknown", 0, 0, 0, 0)
        let unknown = EquipmentSizing(load.board)
        #expect(unknown.band == nil && unknown.unmeasured == ["Unknown"])
        #expect(unknown.suggestions.allSatisfy { $0.units == nil })
        var mixed = Load()
        let key = mixed.insert("Lamp", count: 1)
        mixed.box([key], "Lamp, other possessions")
        #expect(EquipmentSizing(mixed.board).boxesToReview == 1)
    }

    @Test func riskQuestionsMatchProductsAndOnlyMovingLines() {
        var load = Load()
        load.insert("Two paintings", count: 2, fragile: true, valuable: true)
        load.insert("Glass", count: 1)
        load.insert("Jewelry", count: 1)
        load.insert("Antiques", count: 1, disposition: .sell, fragile: true, valuable: true)
        load.insert("Cart", count: 1)
        let expected: [CoverageProduct: Set<String>] = [
            .unknown: ["unknown"], .safeMove: ["theft", "cashValue"], .safeMovePlus: ["theft", "cashValue"],
            .safeHaul: ["storage", "excluded"], .safeLoad: ["labor", "excluded"], .pods: ["custody", "excluded"],
            .podsOnly: ["container"], .penske: ["handling"]
        ]
        for product in CoverageProduct.allCases {
            let review = CoverageReview(product, board: load.board)
            let flags = Set(review.questions.map(\.id))
            #expect(flags == (expected[product] ?? []).union(["valuable", "fragile"]))
            #expect(!review.questions.flatMap(\.affected).contains("Antiques"))
            #expect(!review.questions.flatMap(\.affected).contains("Cart"))
            if product != .unknown {
                #expect(product.reference?.sources.first?.scheme == "https")
                #expect(product.reference?.limit.isEmpty == false)
                #expect(product.reference?.deductible.isEmpty == false)
            }
        }
        let ubox = CoverageReview(.safeHaul, board: load.board)
        #expect(ubox.questions.first?.affected == ["Jewelry", "Two paintings"])
        #expect(CoverageReview(.pods, board: load.board).questions.first?.affected == ["Jewelry"])
        #expect(CoverageReview(.safeLoad, board: load.board).questions.first?.affected.contains("Glass") == true)
    }

    @Test func protectionNeedsAnExactProductVendorAndService() {
        func product(_ name: String?, _ vendor: String = "U-Haul", _ kind: ReservationTermsKind = .truck) -> CoverageProduct {
            .identify(.init(vendor: vendor, kind: kind, equipment: nil, fromCity: nil, toCity: nil, startWindow: nil,
                            endWindow: nil, coverage: name, hours: nil, workers: nil, total: nil))
        }
        #expect(product(nil) == .unknown && product("No Safemove") == .unknown)
        #expect(product("Safemove Plus DECLINED") == .unknown && product("Safemove", "Other") == .unknown)
        #expect(product("Safemove", "U-Haul", .trailer) == .unknown)
        #expect(product("SafeMove") == .safeMove && product("SafeMove Plus®") == .safeMovePlus)
        #expect(product("Safeload", "Moving Help", .labor) == .safeLoad)
        #expect(product("Safehaul", "U-Box", .container) == .safeHaul)
        #expect(product("COO", "PODS", .container) == .podsOnly)
        #expect(product("Contents Protection Option", "PODS", .container) == .pods)
        #expect(product("CAI", "Penske") == .penske)
    }
}
