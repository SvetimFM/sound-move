import Foundation

/// RoomPlan reports every length in meters; Homer's conventions put volumes in `CuFt` (schemas/
/// README.md "Units"), so every measurement in a `RoomPlanSummary` is in feet. "Define the
/// conversion once" (docs/briefs/roomplan-1-capture-per-room.md): this is the one place a meters
/// value becomes a feet value anywhere in the RoomPlan mapping.
public enum RoomPlanUnitConversion {
    /// 1 meter in feet (1 / 0.3048).
    public static let feetPerMeter = 3.280839895013123

    public static func feet(fromMeters meters: Double) -> Double {
        meters * feetPerMeter
    }
}
