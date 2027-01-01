import Foundation
import HomerContracts

public enum MeasurementError: LocalizedError {
    case invalid, empty
    public var errorDescription: String? {
        switch self {
        case .invalid:
            "Use a positive number with up to two decimal places. Enter cubic feet or pounds in their own fields."
        case .empty: "Enter at least one figure from the mover."
        }
    }
}

/// A number someone stated. This is never inferred from price, an item count
/// or a photo, and does not imply a measured or contractually billable load.
public struct ShipmentReading: Sendable, Hashable {
    public let volume: Double?
    public let weight: Double?

    public static func parse(volume: String, weight: String) throws -> ShipmentReading? {
        func value(_ raw: String, maximum: Double) throws -> Double? {
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if s.isEmpty { return nil }
            guard
                s.range(
                    of: #"^(?:[0-9]{1,7}|[0-9]{1,3}(?:,[0-9]{3}){1,2})(?:\.[0-9]{1,2})?$"#,
                    options: .regularExpression) != nil,
                let v = Double(s.replacingOccurrences(of: ",", with: "")),
                (0.01...maximum).contains(v)
            else { throw MeasurementError.invalid }
            return v
        }
        let v = try value(volume, maximum: 1_000_000)
        let w = try value(weight, maximum: 2_000_000)
        return v == nil && w == nil ? nil : .init(volume: v, weight: w)
    }

    // Only the explicit, revision-bound correction path may use this.
    static let withdrawn = ShipmentReading(volume: nil, weight: nil)

    private init(volume: Double?, weight: Double?) {
        self.volume = volume
        self.weight = weight
    }

    init?(_ row: MoveMeasurementRecorded) {
        guard row.type == "move.measurement_recorded" else { return nil }
        let space = Self.supported(row.volumeCuFt, maximum: 1_000_000)
        let pounds = Self.supported(row.weightLb, maximum: 2_000_000)
        guard space != nil || pounds != nil else { return nil }
        self.init(volume: space, weight: pounds)
    }

    public static func number(_ value: Double) -> String {
        value.formatted(.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(0...2)))
    }

    public var label: String {
        [volume.map { Self.number($0) + " ft³" }, weight.map { Self.number($0) + " lb" }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    public func change(since earlier: ShipmentReading) -> String? {
        func difference(_ first: Double?, _ last: Double?, unit: String) -> String? {
            guard let first, let last else { return nil }
            let amount = ((last * 100).rounded() - (first * 100).rounded()) / 100
            return (amount > 0 ? "+" : "") + Self.number(amount) + " " + unit
        }
        let values = [difference(earlier.volume, volume, unit: "ft³"), difference(earlier.weight, weight, unit: "lb")]
            .compactMap { $0 }
        return values.isEmpty ? nil : values.joined(separator: " · ")
    }
}

/// A range sum of inventory lines. Quantities already belong to each range.
/// Never add a carton a second time for its listed contents.
public struct InventoryBand: Sendable, Equatable {
    public let count: Int
    public let volume: InventoryVolumeTotal
    public let weight: InventoryWeightTotal
    public let confidence: Double?
    private let includesSize: Bool
    public let method = "Sum of recorded line ranges"

    public init?(_ lines: [ItemProjection]) { self.init(ShipmentInventory(lines)) }

    init?(_ inventory: ShipmentInventory) {
        guard let space = inventory.volume.bounds, let pounds = inventory.weight.bounds else { return nil }
        self.volume = .init(lowCuFt: space.lowerBound, highCuFt: space.upperBound)
        self.weight = .init(lowLb: pounds.lowerBound, highLb: pounds.upperBound)
        count = inventory.lines
        includesSize = inventory.volume.includesSize
        if let v = inventory.volume.confidence, let w = inventory.weight.confidence {
            confidence = min(v, w)
        } else {
            confidence = nil
        }
    }

    public var range: String {
        let v = InventoryPrecision.range(volume.lowCuFt, volume.highCuFt)
        let w = InventoryPrecision.range(weight.lowLb, weight.highLb)
        return "\(v) ft³ · \(w) lb"
    }

    public var basis: String {
        let label =
            confidence.map { "Lowest input confidence \(InventoryEstimate.inputLevel($0, includesSize: includesSize))" } ?? "Input confidence incomplete"
        return "\(method) · \(count) \(count == 1 ? "line" : "lines") · \(label)"
    }
}

/// B12. Compare the order of the household records, never backdate a snapshot
/// to an assumed signing date. Reported values and estimates remain distinct.
public struct ShipmentComparison: Sendable, Equatable {
    public let charge: Charge
    public let offer: Offer?
    public let original: ShipmentReading?
    public let reported: ShipmentReading?
    private let version: ShipmentVersion
    public var moveID: UUID { version.request.moveID }
    public var householdID: UUID { version.request.householdID }
    public private(set) var history: ShipmentHistory?
    public private(set) var unavailable: String?

    /// Preserve the original all-or-nothing API for callers comparing a
    /// combined load. A resident can still inspect a complete single unit.
    public var before: InventoryBand? { history.flatMap { InventoryBand($0.earlier) } }
    public var after: InventoryBand? { history.flatMap { InventoryBand($0.later) } }
    public var additions: InventoryBand? { history.flatMap { InventoryBand($0.included) } }
    public var setAside: InventoryBand? { history.flatMap { InventoryBand($0.setAside) } }
    public var quantityEdits: Int { history?.changedCounts ?? 0 }

    public var figures: StatedFigures { .init(original: original, reported: reported) }
    public var change: String? { figures.change }

    public var timing: String? {
        guard let offer else { return "No linked terms. Today’s selected company may be different." }
        if offer.occurredAt > charge.occurredAt {
            return "The offer is dated after the request. Check which terms applied at the time."
        }
        if offer.value.kind != .agreed { return "The linked offer is an estimate. Check which terms you agreed to." }
        return nil
    }

    public init(board: MoveBoard, chargeID: UUID, history: [EventEnvelope]) throws {
        guard let row = board.charges.first(where: { $0.id == chargeID && $0.value.kind == .extraRequested }),
            let request = board.entries.first(where: { $0.streamId == row.id }),
            let version = ShipmentVersion(board, charge: row)
        else { throw MoveInputError.reference }
        self.version = version
        charge = row
        offer = board.offers.first { $0.id == row.value.offerId }
        original = offer.flatMap { board.reading(for: $0.id) }
        reported = board.reading(for: row.id)
        guard let offer, version.terms != nil, let terms = board.entries.first(where: { $0.streamId == offer.id })
        else {
            unavailable = "No linked estimate or agreement. Keep a copy and ask for the basis of the charge."
            return
        }
        guard !offer.fromGuide, !charge.fromGuide, EventOrder.isOrderedBefore(terms, request) else {
            unavailable = "The record doesn’t establish when the inventory was saved relative to these two entries."
            return
        }

        let activeIDs = Set(board.items.map(\.id))
        let ordered = EventOrder.sorted(
            history.filter {
                $0.householdId == board.move.householdId && $0.streamType == .item && activeIDs.contains($0.streamId)
            })
        var earlier: [UUID: ItemProjection] = [:]
        var later = earlier
        var now = earlier
        var seen = Set<UUID>()
        for e in ordered where seen.insert(e.id).inserted {
            let id = e.streamId
            if case .itemAdded(let item) = e.event {
                guard item.homeId == board.move.originHomeId && item.itemId == id else { continue }
            }
            now[id] = ItemProjector.reduce(now[id], applying: e)
            if EventOrder.isOrderedBefore(e, request) {
                later[id] = now[id]
                if EventOrder.isOrderedBefore(e, terms) { earlier[id] = now[id] }
            }
        }
        guard now.count == board.items.count, board.items.allSatisfy({ now[$0.id] == $0 }) else {
            unavailable = "Inventory history is incomplete. Check again when the household finishes syncing."
            return
        }
        guard let timeline = ShipmentHistory(earlier: earlier, later: later) else {
            unavailable =
                "No moving inventory was on file when these terms were recorded. Later entries do not prove an addition."
            return
        }
        self.history = timeline
        unavailable = timeline.limitation
    }

    public var note: String {
        "Ranges sum the surviving lines marked to move or undecided, in the order saved. Each group counts once. Separately listed cartons, padding and gaps are excluded. Saving an offer doesn’t establish when it was signed."
    }

    public func current(on board: MoveBoard) -> Bool {
        version == ShipmentVersion(board, charge: charge)
    }

    /// A late household event can change a range in the past without
    /// changing today's items. The store re-reads both before composing.
    public func sameEvidence(as other: Self) -> Bool {
        version == other.version && history == other.history && unavailable == other.unavailable
    }

    public func requestText(_ board: MoveBoard, includeRanges: Bool) -> String {
        guard current(on: board) else { return "" }
        return board.itemizationRequest(charge, comparison: includeRanges ? history?.draft ?? [] : [])
    }
}

extension MoveBoard {
    public func reading(for entryID: UUID) -> ShipmentReading? {
        measurements[entryID].flatMap { ShipmentReading($0.value) }
    }
}
