import Foundation
import HomerContracts

/// A change of source label alone does not change an estimate.
/// The score for an absent unit is always absent as well.
struct ShipmentAmounts: Equatable, Sendable {
    private struct Bounds: Equatable, Sendable {
        let low: Double
        let high: Double
        let confidence: Double?
    }

    private let space: Bounds?
    private let pounds: Bounds?

    init(_ item: ItemProjection) {
        space = item.currentVolume.map { Bounds(low: $0.lowCuFt, high: $0.highCuFt, confidence: $0.confidence) }
        pounds = item.currentWeight.map { Bounds(low: $0.lowLb, high: $0.highLb, confidence: $0.confidence) }
    }
}

/// One boundary in the saved history. Absence in one unit cannot fill,
/// invalidate or improve the other. An empty list has no zero-like total.
public struct ShipmentInventory: Equatable, Sendable {
    public enum Unit: String, CaseIterable, Identifiable, Sendable {
        case volume = "ft³"
        case weight = "lb"
        public var id: String { rawValue }
        public var title: String { self == .volume ? "Volume" : "Weight" }
    }

    public struct Estimate: Equatable, Sendable, Identifiable {
        public let unit: Unit
        public var id: Unit { unit }
        public let recorded: Int
        public let lines: Int
        public let bounds: ClosedRange<Double>?
        public let confidence: Double?
        let includesSize: Bool
        public var missing: Int { lines - recorded }

        fileprivate init(_ unit: Unit, lines: Int, scores: [Double?], low: Double?, high: Double?,
                         includesSize: Bool = false) {
            self.includesSize = includesSize
            self.unit = unit
            self.lines = lines
            self.recorded = scores.count
            guard lines > 0, lines == recorded, let low, let high, low >= 0, high >= low, high.isFinite else {
                self.bounds = nil
                self.confidence = nil
                return
            }
            self.bounds = low...high
            let known = scores.compactMap { $0 }
            self.confidence = known.count == lines ? known.min() : nil
        }

        public var range: String? {
            guard let bounds else { return nil }
            return "\(InventoryPrecision.range(bounds.lowerBound, bounds.upperBound)) \(unit.rawValue)"
        }

        public var detail: String {
            if lines == 0 { return "No moving lines at this point." }
            if bounds == nil {
                return "Missing for \(missing) of \(lines) \(lines == 1 ? "line" : "lines"). No total shown."
            }
            guard let confidence else { return "Input confidence incomplete" }
            return "Lowest input confidence \(InventoryEstimate.inputLevel(confidence, includesSize: includesSize))"
        }
    }

    public let lines: Int
    public let approximate: Int
    public let undecided: Int
    public let volume: Estimate
    public let weight: Estimate
    public var estimates: [Estimate] { [volume, weight] }

    init(_ items: [ItemProjection]) {
        lines = items.count
        approximate = items.filter(\.quantityIsEstimate).count
        undecided = items.filter { $0.disposition == .undecided }.count
        let volumes = items.compactMap(\.currentVolume)
        let weights = items.compactMap(\.currentWeight)
        let space = InventoryTotals.volume(ranges: volumes, lines: lines)
        let pounds = InventoryTotals.weight(ranges: weights, lines: lines)
        volume = .init(
            .volume, lines: items.count, scores: volumes.map(\.confidence),
            low: space?.lowCuFt, high: space?.highCuFt, includesSize: volumes.contains(where: InventoryEstimate.recordedSize))
        weight = .init(
            .weight, lines: items.count, scores: weights.map(\.confidence),
            low: pounds?.lowLb, high: pounds?.highLb)
    }

    public var description: String {
        guard lines > 0 else { return "No moving lines on file" }
        var facts = ["\(lines) \(lines == 1 ? "line" : "lines")"]
        if undecided > 0 { facts.append("\(undecided) still undecided") }
        if approximate > 0 { facts.append("\(approximate) estimated \(approximate == 1 ? "count" : "counts")") }
        return facts.joined(separator: " · ")
    }

    fileprivate func totals(in units: [Unit]) -> String? {
        guard !units.isEmpty else { return nil }
        let ranges = estimates.filter { units.contains($0.unit) }.compactMap(\.range)
        return ranges.count == units.count ? ranges.joined(separator: " · ") : nil
    }
}

/// The two points refer to saving entries, never backdated signing or
/// pickup times. Retain counts and numeric estimates, not names or notes.
public struct ShipmentHistory: Equatable, Sendable {
    public let earlier: ShipmentInventory
    public let later: ShipmentInventory
    public let included: ShipmentInventory
    public let setAside: ShipmentInventory
    public let firstListed: Int
    public let reclassified: Int
    public let changedCounts: Int
    public let changedSizing: Int

    init?(earlier: [UUID: ItemProjection], later: [UUID: ItemProjection]) {
        func moving(_ item: ItemProjection) -> Bool {
            item.disposition == .move || item.disposition == .undecided
        }
        let first = earlier.filter { moving($0.value) }
        guard !first.isEmpty else { return nil }
        let last = later.filter { moving($0.value) }
        let added = last.values.filter { first[$0.id] == nil }
        self.earlier = ShipmentInventory(Array(first.values))
        self.later = ShipmentInventory(Array(last.values))
        included = ShipmentInventory(added)
        setAside = ShipmentInventory(first.values.filter { last[$0.id] == nil })
        firstListed = added.filter { earlier[$0.id] == nil }.count
        reclassified = added.count - firstListed
        var counts = 0
        var sizes = 0
        for (id, before) in first {
            guard let after = last[id] else { continue }
            if before.quantity != after.quantity || before.quantityIsEstimate != after.quantityIsEstimate {
                counts += 1
            } else if ShipmentAmounts(before) != ShipmentAmounts(after) {
                sizes += 1
            }
        }
        changedCounts = counts
        changedSizing = sizes
    }

    public var revisions: [String] {
        var notes: [String] = []
        if firstListed > 0 {
            notes.append(
                "\(firstListed) \(firstListed == 1 ? "line was" : "lines were") first recorded after the offer.")
        }
        if reclassified > 0 {
            notes.append(
                "\(reclassified) existing \(reclassified == 1 ? "line was" : "lines were") marked to move or undecided after the offer."
            )
        }
        if changedCounts > 0 {
            notes.append(
                "The quantity or count certainty changed on \(changedCounts) \(changedCounts == 1 ? "line" : "lines") already moving."
            )
        }
        if changedSizing > 0 {
            notes.append(
                "The size or weight estimate changed on \(changedSizing) \(changedSizing == 1 ? "line" : "lines") with the same count."
            )
        }
        return notes
    }

    public var sharedUnits: [ShipmentInventory.Unit] {
        earlier.estimates.compactMap { lhs in
            lhs.bounds != nil && later.estimates.contains(where: { $0.unit == lhs.unit && $0.bounds != nil })
                ? lhs.unit : nil
        }
    }

    public var limitation: String? {
        if later.lines == 0 {
            return "No moving lines remained on file when the request was logged. An empty list is not a measurement."
        }
        if sharedUnits.count == 2 { return nil }
        let cue = changedCounts > 0 ? "Check the quantity and size on the changed lines. " : ""
        switch sharedUnits.first {
        case .volume: return cue + "Only the volume totals can be compared. Some weights were missing."
        case .weight: return cue + "Only the weight totals can be compared. Some volumes were missing."
        case nil: return cue + "Neither unit has a complete total at both points. Check the original lists."
        }
    }

    public var draftLabel: String? {
        switch sharedUnits.count {
        case 2: return "Include weight and volume estimates"
        case 1: return sharedUnits.first == .weight ? "Include weight estimates only" : "Include volume estimates only"
        default: return nil
        }
    }

    public var draft: [String] {
        let units = sharedUnits
        guard let first = earlier.totals(in: units), let last = later.totals(in: units) else { return [] }
        var parts = [
            "For comparison, my household list estimated \(first) when I recorded the terms and \(last) when I logged the additional request. These rough inventory estimates exclude separately listed cartons, padding and gaps. They are not scale or truck measurements."
        ]
        if earlier.undecided > 0 || later.undecided > 0 {
            parts.append("The list includes items I was still deciding about.")
        }
        if earlier.approximate > 0 || later.approximate > 0 { parts.append("Some item counts were estimates.") }
        if let additions = included.totals(in: units) {
            parts.append("Newly included lines were estimated at \(additions).")
        }
        if reclassified > 0 {
            parts.append("Some of those lines were already listed with a different moving decision.")
        }
        if let removed = setAside.totals(in: units) {
            parts.append("Lines set aside between these entries were estimated at \(removed).")
        }
        if changedCounts > 0 || changedSizing > 0 {
            parts.append(
                "Some lines already on my list had revised counts or estimates. Please distinguish corrections from extra items."
            )
        }
        parts.append("Please reconcile the items and measurements with the original list and document any adjustments.")
        return parts
    }
}
