import Foundation
import HomerContracts

/// Display and add inventory ranges without turning a recorded 0.29
/// into 0.28 or shrinking a genuinely narrower or finer interval.
public enum InventoryPrecision {
    /// The local per-piece table uses decimals through hundredths. Do
    /// the multiplication before returning to the storage unit.
    static func group(_ each: Double, _ count: Int) -> Double {
        let units = (each * 100).rounded()
        guard units / 100 == each else { return each * Double(count) }
        return units * Double(count) / 100
    }

    /// Keep the persisted multiplication used across existing moves,
    /// receipts and sync. Only recognize an exact match to BOTH bounds
    /// of a named local table for this count. Never snap a scan, typed
    /// range, or any merely nearby number to a hundredth.
    public static func recorded(_ value: VolumeRange, count: Int) -> VolumeRange {
        guard value.method == "packed_size_v1", (1...500).contains(count),
            let size = PackedSize.allCases.first(where: {
                $0.bands.0 * Double(count) == value.lowCuFt && $0.bands.1 * Double(count) == value.highCuFt
            })
        else { return value }
        return VolumeRange(
            lowCuFt: group(size.bands.0, count), highCuFt: group(size.bands.1, count),
            confidence: value.confidence, method: value.method)
    }

    public static func recorded(_ value: WeightRange, count: Int) -> WeightRange {
        guard value.method == "packed_size_v1", (1...500).contains(count),
            let size = PackedSize.allCases.first(where: {
                $0.bands.2 * Double(count) == value.lowLb && $0.bands.3 * Double(count) == value.highLb
            })
        else { return value }
        return WeightRange(
            lowLb: group(size.bands.2, count), highLb: group(size.bands.3, count),
            confidence: value.confidence, method: value.method)
    }

    /// Most lines have at most two decimal places. Add their hundredths
    /// exactly. For finer estimates sum the original decimal representations.
    /// No individual scan or model range gets rounded before summing.
    static func sum(_ input: [Double]) -> Double {
        var exact = 0.0
        for value in input {
            let units = (value * 100).rounded()
            guard units / 100 == value && exact + units < 9_007_199_254_740_992 else {
                return fineSum(input)
            }
            exact += units
        }
        return exact / 100
    }

    private static func fineSum(_ values: [Double]) -> Double {
        let ordered = values.sorted()
        let locale = Locale(identifier: "en_US_POSIX")
        var total = Decimal.zero
        for value in ordered {
            guard let decimal = Decimal(string: String(value), locale: locale), decimal.isFinite,
                decimal > 0 || value == 0
            else {
                // A subnormal value can be too small even for Decimal.
                return ordered.reduce(0, +)
            }
            total += decimal
        }
        return Double(NSDecimalNumber(decimal: total).stringValue) ?? ordered.reduce(0, +)
    }

    static func edge(_ value: Double, upper: Bool) -> Double {
        let units = (value * 100).rounded()
        let nearest = units / 100
        if upper && nearest < value { return (units + 1) / 100 }
        if !upper && nearest > value { return (units - 1) / 100 }
        return nearest
    }

    public static func range(_ low: Double, _ high: Double) -> String {
        guard low >= 0, low <= high, high.isFinite else { return "Unknown" }
        let start = edge(low, upper: false)
        let end = edge(high, upper: true)
        let a = ShipmentReading.number(start)
        return start == end ? a : "\(a)–\(ShipmentReading.number(end))"
    }
}
