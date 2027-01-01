import Foundation
import HomerContracts

/// Published US examples. Sources are kept next to each value and surfaced on device.
/// All payloads refer to cargo. Towing, route access and loading safety need separate checks.
public struct Equipment: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        case truck = "Trucks", container = "Portable containers", trailer = "Cargo trailers", custom = "Your equipment"
    }
    public let id: String
    public let name: String
    public let family: Kind
    public let capacity: Double?
    public let payload: Double?
    public let longSideIn: Double?
    public let door: String?
    public let approximate: Bool
    public let references: [URL]
    public var checked: String? { references.isEmpty ? nil : "Dec 26, 2026" }
    public let note: String

    init(id: String, name: String, family: Kind, capacity: Double?, payload: Double?, longSideIn: Double? = nil,
         door: String? = nil, approximate: Bool = false, urls: [String] = [], note: String = "") {
        self.id = id
        self.name = name
        self.family = family
        func valid(_ n: Double?) -> Double? {
            guard let n, n.isFinite, n > 0, n <= 2_000_000 else { return nil }
            return n
        }
        self.capacity = valid(capacity)
        self.payload = valid(payload)
        self.longSideIn = valid(longSideIn)
        self.door = door
        self.approximate = approximate
        references = urls.compactMap { URL(string: $0) }
        self.note = note
    }

    public static func custom(volume: String, payload: String) throws -> Self {
        let values = try ShipmentReading.parse(volume: volume, weight: payload)
        return .init(id: "custom", name: "Your equipment", family: .custom,
                     capacity: values?.volume, payload: values?.weight, approximate: true,
                     note: "Based on the limits you entered. Confirm the rating and openings on the actual equipment.")
    }

    public var usable: InventoryVolumeTotal? {
        capacity.map { .init(lowCuFt: $0 * 0.75, highCuFt: $0 * 0.85) }
    }

    static func truck(_ feet: Int, _ volume: Double, _ lb: Double, _ length: Double, _ opening: String) -> Self {
        .init(id: "truck-\(feet)", name: "U-Haul \(feet) ft", family: .truck, capacity: volume, payload: lb,
              longSideIn: length, door: opening,
              urls: ["https://www.uhaul.com/Truck-Rentals/\(feet)ft-Moving-Truck/"],
              note: feet == 10 ? "This example has no loading ramp." :
                  "The stated length includes a section over the cab. Confirm the usable floor length.")
    }

    static func pods(_ size: Int, _ length: Double, _ width: Double, _ height: Double, _ lb: Double) -> Self {
        .init(id: "pod-\(size)", name: "PODS \(size) ft", family: .container,
              capacity: length * width * height, payload: lb, longSideIn: max(length, width, height) * 12,
              approximate: true, urls: ["https://www.pods.com/faqs/containers-and-storage", "https://www.pods.com/portable-container-sizes"],
              note: "Approximate interior \(ShipmentReading.number(length)) × \(ShipmentReading.number(width)) × \(ShipmentReading.number(height)) ft. Ask which model and routes are available.")
    }

    public static let examples: [Equipment] = [
        .truck(10, 402, 2850, 119, "71 × 67 in"),
        .truck(15, 764, 6385, 180, "87 × 77 in"),
        .truck(20, 1016, 5700, 233, "87 × 77 in"),
        .truck(26, 1682, 12859, 314, "93 × 82 in"),
        .init(id: "ubox", name: "U-Haul U-Box", family: .container, capacity: 257, payload: 2000,
              longSideIn: 91.5, approximate: true, urls: ["https://www.uhaul.com/UBox/Dimensions/"],
              note: "Uses the advertised capacity. The shortest listed model is 91.5 inches long. Confirm the model and inside dimensions."),
        .pods(8, 6.5, 6, 7.5, 5200),
        .pods(12, 11.5, 7, 7.5, 4700),
        .pods(16, 15.5, 7, 7.5, 4200),
        .init(id: "trailer-5", name: "U-Haul 5 × 8 ft", family: .trailer, capacity: 208, payload: 1800,
              longSideIn: 97, door: "47 × 58 in", urls: ["https://www.uhaul.com/Trailers/5x8-Cargo-Trailer-Rental/AV/"],
              note: "Have the rental company check the tow vehicle, hitch and actual load together."),
        .init(id: "trailer-6", name: "U-Haul 6 × 12 ft", family: .trailer, capacity: 396, payload: 2480,
              longSideIn: 139, door: "64 × 61 in", urls: ["https://www.uhaul.com/Trailers/6x12-Cargo-Trailer-Rental/RV/"],
              note: "Have the rental company check the tow vehicle, hitch and actual load together.")
    ]
}

public struct EquipmentResult: Identifiable, Sendable, Equatable {
    public var id: String { model.id }
    public let model: Equipment
    public let byVolume: ClosedRange<Int>?
    public let byWeight: ClosedRange<Int>?
    public let checkLength: [String]
    public let checkWeight: [String]
    public var units: ClosedRange<Int>? {
        guard let v = byVolume, let w = byWeight, checkWeight.isEmpty, checkLength.isEmpty else { return nil }
        return max(v.lowerBound, w.lowerBound)...max(v.upperBound, w.upperBound)
    }
    public var summary: String {
        if !checkWeight.isEmpty { return "Weigh individual pieces before choosing" }
        if !checkLength.isEmpty { return "Measure long pieces before choosing" }
        if model.capacity == nil || model.payload == nil { return "Check both capacity and payload" }
        guard let units else { return "Needs a current inventory" }
        let number = Self.count(units)
        if model.family == .container { return units.upperBound == 1 ? "1 container" : "\(number) containers" }
        return units.upperBound == 1 ? "1 load" : "\(number) loads"
    }
    public static func count(_ units: ClosedRange<Int>) -> String {
        units.lowerBound == units.upperBound ? String(units.lowerBound) : "\(units.lowerBound)–\(units.upperBound)"
    }

    init(model: Equipment, band: InventoryBand?, items: [ItemProjection]) {
        self.model = model
        func loads(_ low: Double, _ high: Double, perLow: Double, perHigh: Double) -> ClosedRange<Int>? {
            guard perLow > 0, perHigh >= perLow, low >= 0, high >= low, high > 0,
                  high / perLow <= 1_000_000_000 else { return nil }
            // Round up both bounds. Never round a usable capacity up to a display value
            // before computing the count, even at the edge of a payload limit.
            return max(1, Int(ceil(low / perHigh)))...max(1, Int(ceil(high / perLow)))
        }
        if let band, let range = model.usable {
            byVolume = loads(band.volume.lowCuFt, band.volume.highCuFt, perLow: range.lowCuFt, perHigh: range.highCuFt)
        } else { byVolume = nil }
        if let band, let payload = model.payload {
            byWeight = loads(band.weight.lowLb, band.weight.highLb, perLow: payload, perHigh: payload)
        } else { byWeight = nil }
        checkLength = items.compactMap { line in
            guard let length = model.longSideIn, let d = line.dimensionRange, d.highIn > length else { return nil }
            return line.label
        }
        checkWeight = items.compactMap { line in
            // Do not infer equal weights for a group. A conservative check also catches
            // groups whose *average* would exceed the rating.
            guard let payload = model.payload, let weight = line.currentWeight,
                  weight.highLb > payload * Double(line.quantity) else { return nil }
            return line.label
        }
    }
}

/// Lower bound uses the smaller load and 85% usable space. Upper bound allows 75%.
/// The larger of volume and payload requirements governs each end independently.
public struct EquipmentSizing: Sendable {
    public let band: InventoryBand?
    public let suggestions: [EquipmentResult]
    public let unmeasured: [String]
    public let missingRooms: Int
    public let boxesToReview: Int
    public let undecided: Int
    public let unknownDimensions: Int
    private let items: [ItemProjection]
    public static let method = "Sum the ranges for moving and undecided lines. Assume 75–85% of the listed volume is usable after gaps and padding. Round up loads by space and by weight, then take the larger count at each end. The calculation assumes you can split the load evenly."
    public static let limits = "Low planning confidence. Check the actual cargo, packaging weight, openings, clearances and rated limits before booking. Missing dimensions and mixed groups can change the result."

    public init(_ board: MoveBoard, models: [Equipment] = Equipment.examples) {
        let lines = board.moving
        items = lines
        unmeasured = lines.filter(\.needsSizing).map(\.label)
        let rooms = Set(board.items.map(\.roomId))
        missingRooms = board.rooms.filter { !rooms.contains($0.id) }.count
        let known = Dictionary(lines.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let packed = Dictionary(grouping: board.boxes.flatMap(\.itemIds), by: { $0 })
        boxesToReview = board.boxes.filter { box in
            let contents = box.itemIds.compactMap { known[$0] }
            guard !contents.isEmpty, contents.count == box.itemIds.count,
                  box.itemIds.allSatisfy({ packed[$0]?.count == 1 }) else { return true }
            // Extra descriptions are not inventory. Count only linked lines. Any unrecognized
            // summary (including a truncated label) needs a human check for omitted contents.
            guard let label = box.contentsSummary, !label.isEmpty else { return false }
            let manual = contents.map { $0.quantity == 1 ? $0.label : "\($0.quantity) × \($0.label)" }.joined(separator: ", ")
            let grouped = contents.map { $0.quantity == 1 ? $0.label : "\($0.label) × \($0.quantity)" }.joined(separator: ", ")
            return label != manual && !CartonStyle.allCases.contains { label == $0.rawValue + " · " + grouped }
        }.count
        undecided = lines.filter { $0.disposition == .undecided }.count
        unknownDimensions = lines.filter { $0.dimensionRange == nil }.count
        let total = unmeasured.isEmpty ? InventoryBand(lines) : nil
        band = total
        suggestions = models.map { EquipmentResult(model: $0, band: total, items: lines) }
    }

    public func result(for custom: Equipment) -> EquipmentResult {
        EquipmentResult(model: custom, band: band, items: items)
    }

    public var guidance: String {
        if !unmeasured.isEmpty { return "Update sizes in Rooms before comparing." }
        if band == nil { return "Add moving items to estimate loads." }
        if missingRooms > 0 || boxesToReview > 0 { return "Partial list. Check empty rooms and unlisted box contents before choosing equipment." }
        let trucks = suggestions.filter { $0.model.family == .truck && $0.units != nil }.sorted {
            ($0.model.capacity ?? .infinity, $0.id) < ($1.model.capacity ?? .infinity, $1.id)
        }
        guard let first = trucks.first(where: { $0.units?.lowerBound == 1 }) else {
            return "Review multiple loads, individual sizes or another model."
        }
        guard let conservative = trucks.first(where: { $0.units?.upperBound == 1 }) else {
            return "One \(first.model.name) truck may take the low estimate. Compare multiple loads for the upper estimate."
        }
        if first.id == conservative.id { return "Compare a \(first.model.name) truck for one load." }
        return "For one load, compare \(first.model.name) at the low end and \(conservative.model.name) at the high end."
    }
}
