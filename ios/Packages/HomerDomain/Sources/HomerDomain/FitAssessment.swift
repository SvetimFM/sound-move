import Foundation
import HomerContracts

/// The house-size comparison is an estimate of total volume only.
/// If the largest load fits even at the low end, mark it comfortable.
/// Treat a load starting at the high end as at risk of running over.
/// The shared endpoint can still fit exactly. Call out that distinction.
public enum FitVerdict: Hashable, Sendable {
    case comfortable
    case tight
    case over
}

/// The result of comparing moving belongings against a destination's capacity - the "Will it
/// fit?" card and the "Make everything fit" screen's live verdict both read this.
public struct FitAssessment: Hashable, Sendable {
    public let verdict: FitVerdict
    public let belongings: InventoryVolumeTotal
    public let capacity: VolumeRange
    /// Belongings' midpoint as a percentage of capacity's midpoint, rounded to the nearest whole
    /// percent (for example 148 for "about 148% of comfortable capacity").
    public let percentOfCapacity: Int
    /// How much belongings exceed capacity by, as a range (`low` can be negative when the ranges
    /// overlap - `tight` - meaning the most optimistic comparison already fits). Always read
    /// alongside `verdict`; `over` has a nonnegative lower bound.
    public let excessLowCuFt: Double
    public let excessHighCuFt: Double
    public let roomsWithItemsCount: Int
    public let totalRoomsCount: Int

    public init(
        verdict: FitVerdict, belongings: InventoryVolumeTotal, capacity: VolumeRange, percentOfCapacity: Int,
        excessLowCuFt: Double, excessHighCuFt: Double, roomsWithItemsCount: Int, totalRoomsCount: Int,
    ) {
        self.verdict = verdict
        self.belongings = belongings
        self.capacity = capacity
        self.percentOfCapacity = percentOfCapacity
        self.excessLowCuFt = excessLowCuFt
        self.excessHighCuFt = excessHighCuFt
        self.roomsWithItemsCount = roomsWithItemsCount
        self.totalRoomsCount = totalRoomsCount
    }

    /// "Based on 3 of 6 rooms" (brief: "keep the copy honest when the inventory is still
    /// partial"). `nil` once every room with items accounts for every room in the home (or there
    /// are no rooms at all to compare against yet), so the UI shows nothing rather than a
    /// vacuous "Based on 0 of 0 rooms".
    public var partialInventoryCaption: String? {
        guard totalRoomsCount > 0, roomsWithItemsCount < totalRoomsCount else { return nil }
        return "Based on \(roomsWithItemsCount) of \(totalRoomsCount) room\(totalRoomsCount == 1 ? "" : "s")"
    }

    public var share: String {
        percentOfCapacity == 0 && belongings.highCuFt > 0 ? "less than 1%" : "about \(percentOfCapacity)%"
    }

    public var headline: String {
        switch verdict {
        case .comfortable:
            return "Fits comfortably by volume · \(share) of estimated capacity"
        case .tight:
            return "It may be tight · \(share) of estimated capacity"
        case .over:
            guard excessLowCuFt >= 0, excessHighCuFt >= excessLowCuFt, excessHighCuFt.isFinite else {
                return "Check the capacity range"
            }
            let top = ShipmentReading.number(InventoryPrecision.edge(excessHighCuFt, upper: true))
            if excessLowCuFt == 0 {
                return excessHighCuFt == 0 ? "At the upper capacity estimate" : "At capacity or up to \(top) ft³ over"
            }
            if excessHighCuFt < 0.01 { return "Over by less than 0.01 ft³" }
            if excessLowCuFt < 0.01 { return "Over by up to \(top) ft³" }
            return "Over by \(InventoryPrecision.range(excessLowCuFt, excessHighCuFt)) ft³"
        }
    }
}

/// Builds a `FitAssessment` from the origin home's confirmed items and the destination's
/// capacity - never guessing when either input is missing (CLAUDE.md invariant 7; brief:
/// "Without a destination size, say so and offer the card. Never guess silently").
public enum FitEvaluator {
    public enum Result: Hashable, Sendable {
        /// A real comparison, with something to show.
        case assessed(FitAssessment)
        /// The destination has no `home.size_set` yet - show the "How big is the new place?"
        /// card instead of fabricating a capacity.
        case destinationSizeUnknown
        /// Nothing has been confirmed into the inventory yet - there is nothing to compare.
        case noInventoryYet
        /// Belongings are listed, but at least one moving line has no usable size.
        case reviewSizes
    }

    /// - Parameters:
    ///   - confirmedItems: every confirmed item in the origin home, any disposition - used both
    ///     for "what's moving" (filtered inside) and for how many distinct rooms have been
    ///     represented so far (unfiltered: a room with only sold/donated items has still been scanned).
    ///   - totalRoomsCount: every room the origin home has, scanned or not.
    ///   - destinationCapacity: `HomeCapacityEstimator.comfortableCapacity(bedrooms:)` for the
    ///     destination home, or `nil` when it has no `home.size_set` yet.
    public static func evaluate(
        confirmedItems: [ItemProjection],
        totalRoomsCount: Int,
        destinationCapacity: VolumeRange?, roomIDs: Set<UUID>? = nil,
    ) -> Result {
        guard let destinationCapacity, InventoryEstimate.usable(destinationCapacity) else {
            return .destinationSizeUnknown
        }
        let movingItems = InventoryTotals.movingItems(confirmedItems)
        guard !movingItems.isEmpty else { return .noInventoryYet }
        guard let belongings = InventoryTotals.totalVolume(movingItems) else { return .reviewSizes }

        let listed = Set(confirmedItems.map(\.roomId))
        let roomsWithItemsCount = roomIDs.map { listed.intersection($0).count } ?? listed.count
        let verdict = Self.verdict(belongings: belongings, capacity: destinationCapacity)
        let belongingsMidpoint = (belongings.lowCuFt + belongings.highCuFt) / 2
        let capacityMidpoint = (destinationCapacity.lowCuFt + destinationCapacity.highCuFt) / 2
        guard capacityMidpoint > 0,
            let percent = Int(exactly: (belongingsMidpoint * 100 / capacityMidpoint).rounded())
        else { return .reviewSizes }

        return .assessed(
            FitAssessment(
                verdict: verdict, belongings: belongings, capacity: destinationCapacity, percentOfCapacity: percent,
                excessLowCuFt: difference(belongings.lowCuFt, destinationCapacity.highCuFt),
                excessHighCuFt: difference(belongings.highCuFt, destinationCapacity.lowCuFt),
                roomsWithItemsCount: roomsWithItemsCount, totalRoomsCount: totalRoomsCount,
            )
        )
    }

    /// Keep e.g. 250.01 less 250 at one hundredth. Subtracting doubles
    /// first can turn this into a display interval starting at zero.
    private static func difference(_ amount: Double, _ limit: Double) -> Double {
        let locale = Locale(identifier: "en_US_POSIX")
        if let a = Decimal(string: String(amount), locale: locale),
            let b = Decimal(string: String(limit), locale: locale),
            let result = Double(NSDecimalNumber(decimal: a - b).stringValue),
            (result > 0 && amount > limit) || (result < 0 && amount < limit) || (result == 0 && amount == limit)
        {
            return result
        }
        return amount - limit
    }

    private static func verdict(belongings: InventoryVolumeTotal, capacity: VolumeRange) -> FitVerdict {
        if belongings.highCuFt <= capacity.lowCuFt {
            return .comfortable
        } else if belongings.lowCuFt >= capacity.highCuFt {
            return .over
        } else {
            return .tight
        }
    }
}
