import Foundation
import HomerContracts

/// "Capacity estimate" (docs/briefs/phase-2b-make-everything-fit.md): a documented heuristic
/// table from a home's size to a comfortable furnished capacity range in `CuFt`. One table for
/// every home kind - apartment or house makes no difference to how much a given bedroom count can
/// comfortably hold furnished, so `HomeKind` is deliberately not an input here. Keyed by
/// `bedrooms` (as recorded by `home.size_set`/`HomeSizeInfo`), not by floor area directly: bedroom
/// count is the number movers and renters already think in, and it's what the "How big...?"
/// card's tappable bands (`HomeSizeBand`) hand back.
///
/// Numbers are deliberately round, order-of-magnitude figures from typical moving-industry volume
/// guides (a studio's worth of furniture is on the order of a couple hundred cubic feet; a 4+
/// bedroom house's is well over a thousand) - a heuristic, not a measurement, so `method` is
/// always `"heuristic"` and `confidence` is fixed at a middling 0.5 (CLAUDE.md invariant 7:
/// "Estimates are ranges with a confidence and a method").
public enum HomeCapacityEstimator {
    /// `(low, high)` CuFt for each bedroom count from 0 (studio) through 5 ("5 or more"; the top
    /// band callers pass for "4+" is already clamped to 4 by `HomeSizeBand`, but this table goes
    /// one further so a directly-entered bedroom count above that still lands somewhere
    /// reasonable rather than falling off the end). Both bounds strictly increase with bedrooms -
    /// `HomeCapacityEstimatorTests.capacityIsMonotonicAcrossBedroomCounts` is what keeps this true.
    private static let table: [(bedrooms: Int, lowCuFt: Double, highCuFt: Double)] = [
        (0, 150, 250),
        (1, 250, 400),
        (2, 400, 600),
        (3, 600, 850),
        (4, 850, 1150),
        (5, 1150, 1500),
    ]

    private static let confidence = 0.5
    private static let method = "heuristic"

    /// The comfortable furnished capacity for a home with this many bedrooms. Negative input is
    /// treated as a studio (0); anything above the table's top band is treated as that top band -
    /// clamping, not guessing: the shape of the estimate (a wide, honestly-labeled range) is the
    /// same either way, it just stops getting roomier past the table's last documented point.
    public static func comfortableCapacity(bedrooms: Int) -> VolumeRange {
        let clamped = max(table.first!.bedrooms, min(bedrooms, table.last!.bedrooms))
        let entry = table.first { $0.bedrooms == clamped } ?? table.last!
        return VolumeRange(lowCuFt: entry.lowCuFt, highCuFt: entry.highCuFt, confidence: confidence, method: method)
    }

    // --- box-count estimate (docs/briefs/core-2-3-packing.md Core 3) -------------------------------

    public static let mediumBoxLabel = "Medium boxes"

    /// A medium moving box's usable packed volume, in cubic feet - bracketing the realistic
    /// packed range (not the box's nominal folded capacity, which real packing rarely fills to
    /// the brim) for an 18in x 18in x 16in box, the dimensions commonly published by moving-supply
    /// retailers (for example U-Haul's and Home Depot's own "medium moving box" listings) for
    /// their medium size. A heuristic, not a measurement, the same style as `comfortableCapacity`'s
    /// own table - `boxCountMethod` says so.
    private static let mediumBoxLowCuFt = 2.0
    private static let mediumBoxHighCuFt = 3.0
    private static let boxCountConfidence = 0.5
    private static let boxCountMethod = "volume_heuristic"

    /// A box-count estimate from moving volume (brief: "a box-count estimate from moving volume,
    /// as ranges: 'Medium boxes: 18-24'"). `volume` is the household's own boxable moving volume
    /// (`PackingMaterialsAggregator.boxableVolume` - furniture and appliances, which don't go in
    /// boxes, are already excluded before this is called). Dividing a volume range by a box-size
    /// range inverts which end pairs with which: fewer boxes are needed when the *items* are small
    /// and the *boxes* are at their largest (`lowCuFt` / `mediumBoxHighCuFt`), and more are needed
    /// when the items are large and the boxes are at their smallest (`highCuFt` /
    /// `mediumBoxLowCuFt`) - rounded up in both cases, since a partially filled box is still a box
    /// bought.
    public static func boxCount(forBoxableVolume volume: VolumeRange) -> QuantityRange {
        guard volume.highCuFt > 0, volume.lowCuFt >= 0, volume.lowCuFt <= volume.highCuFt,
            volume.lowCuFt.isFinite, volume.highCuFt.isFinite,
            volume.highCuFt / mediumBoxLowCuFt < Double(Int.max),
            abs(volume.lowCuFt / mediumBoxHighCuFt) < Double(Int.max) else {
            return QuantityRange(lowCount: 0, highCount: 0, confidence: boxCountConfidence, method: boxCountMethod)
        }
        let lowCount = max(0, Int((volume.lowCuFt / mediumBoxHighCuFt).rounded(.up)))
        let highCount = max(lowCount, Int((volume.highCuFt / mediumBoxLowCuFt).rounded(.up)))
        return QuantityRange(lowCount: lowCount, highCount: highCount, confidence: boxCountConfidence, method: boxCountMethod)
    }
}
