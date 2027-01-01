import Foundation
import HomerContracts

/// An optional view of one recorded scan. Always render from the same feet
/// values, never from a previously converted label. No view changes the
/// summary, inventory projections or units on the wire.
public enum RoomMeasurement: String, CaseIterable, Sendable {
    case feet = "Feet"
    case inches = "Inches"
    case centimeters = "Centimeters"

    public struct Reading: Equatable, Sendable {
        public let value: String
        public let spoken: String
    }

    private enum Axis: String {
        case width = "wide"
        case depth = "deep"
        case length = "long"
        case height = "high"

        var missing: String {
            switch self {
            case .width: "width unavailable"
            case .depth: "depth unavailable"
            case .length: "length unavailable"
            case .height: "height unavailable"
            }
        }
    }

    private var symbol: String {
        switch self {
        case .feet: "ft"
        case .inches: "in"
        case .centimeters: "cm"
        }
    }

    private func noun(single: Bool) -> String {
        switch self {
        case .feet: single ? "foot" : "feet"
        case .inches: single ? "inch" : "inches"
        case .centimeters: single ? "centimeter" : "centimeters"
        }
    }

    public func object(_ item: RoomPlanObject, locale: Locale = .current) -> Reading {
        read([(.width, item.widthFt), (.depth, item.lengthFt), (.height, item.heightFt)], locale)
    }

    public func floor(_ room: RoomPlanDimensions, locale: Locale = .current) -> Reading {
        read([(.width, room.widthFt), (.length, room.lengthFt)], locale)
    }

    public func tallestWall(_ room: RoomPlanDimensions, locale: Locale = .current) -> Reading {
        read([(.height, room.wallHeightFt)], locale)
    }

    public func surface(_ face: RoomPlanSurface, locale: Locale = .current) -> Reading {
        read([(.width, face.widthFt), (.height, face.heightFt)], locale)
    }

    private func read(_ axes: [(Axis, Double)], _ locale: Locale) -> Reading {
        // New summaries have already been rounded to tenths of feet.
        // Preserve converted inches to a tenth. Use whole centimeters.
        let factor = switch self {
        case .feet: 1.0
        case .inches: 12.0
        case .centimeters: 100 / RoomPlanUnitConversion.feetPerMeter
        }
        let scale = self == .centimeters ? 1.0 : 10.0
        let style = FloatingPointFormatStyle<Double>.number
            .locale(locale).precision(.fractionLength(0...1))
        var values: [String] = []
        var words: [String] = []
        for (axis, feet) in axes {
            guard feet.isFinite, feet > 0, feet <= 200 else {
                // Older captures can have a zero where no value was available.
                values.append("—")
                words.append(axis.missing)
                continue
            }
            let rounded = (feet * factor * scale).rounded() / scale
            let shown = max(1 / scale, rounded)
            let number = shown.formatted(style)
            values.append((rounded == 0 ? "<" : "") + number)
            let prefix = rounded == 0 ? "less than " : ""
            words.append("\(prefix)\(number) \(noun(single: shown == 1)) \(axis.rawValue)")
        }
        return Reading(value: values.joined(separator: " × ") + " " + symbol,
                       spoken: words.joined(separator: ", "))
    }

    public static func confidence(_ item: RoomPlanObject) -> String {
        switch item.confidence {
        case .high: "High confidence in object type"
        case .medium: "Medium confidence in object type"
        case .low: "Low confidence in object type"
        case .unrecognized: "Confidence in object type unknown"
        }
    }
}
