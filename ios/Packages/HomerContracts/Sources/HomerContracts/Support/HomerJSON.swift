import Foundation

/// The `JSONEncoder`/`JSONDecoder` every generated type is encoded and decoded through: sorted
/// keys for stable output, and a `Date` strategy matching schemas/README.md rule 7 - `date-time`
/// is UTC with exactly three fractional digits on the wire (`2026-06-17T09:30:00.842Z`, like JS
/// `toISOString()`); this encoder always writes three fractional digits, and this decoder also
/// accepts whole seconds (no fractional part) for older data. Generated `init(from:)`/
/// `encode(to:)` methods call `container.decode(Date.self, ...)` / `container.encode(someDate,
/// ...)` directly; it is this decoder/encoder's strategy that makes that work, so always decode
/// and encode these types through `HomerJSON`, not a bare `JSONDecoder()`/`JSONEncoder()`.
///
/// Uses `Date.ISO8601FormatStyle` (a Sendable value type) rather than `ISO8601DateFormatter`
/// (a non-Sendable class) so these statics compile cleanly under Swift 6's complete
/// concurrency checking.
public enum HomerJSON {
    public static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(isoStringWithMilliseconds(from: date))
        }
        return encoder
    }()

    public static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = try? isoStyleWithFraction.parse(raw) {
                return date
            }
            if let date = try? isoStyleNoFraction.parse(raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO-8601 date-time: \(raw)")
        }
        return decoder
    }()

    private static let isoStyleWithFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let isoStyleNoFraction = Date.ISO8601FormatStyle()

    /// Formats `date` as UTC ISO-8601 with exactly three fractional digits. Rounds to the
    /// nearest millisecond and writes the three digits from that integer itself, rather than
    /// asking a formatter to render `date`'s fractional seconds as text: formatting a `Double`
    /// directly can truncate (0.842 rendering as "841") because the exact decimal isn't always
    /// representable in binary floating point. Rounding first, then formatting the millisecond
    /// count as an integer, is exact.
    private static func isoStringWithMilliseconds(from date: Date) -> String {
        let totalMilliseconds = Int64((date.timeIntervalSince1970 * 1000).rounded())
        let wholeSeconds = totalMilliseconds.divideFloor(by: 1000)
        let milliseconds = totalMilliseconds - wholeSeconds * 1000
        let secondsOnly = isoStyleNoFraction.format(Date(timeIntervalSince1970: Double(wholeSeconds)))
        let withoutTrailingZ = secondsOnly.dropLast()
        return "\(withoutTrailingZ).\(String(format: "%03d", milliseconds))Z"
    }
}

extension Int64 {
    /// Floor division: unlike `/`, rounds toward negative infinity rather than toward zero, so
    /// the millisecond remainder computed from it is always in 0...999, even for an instant
    /// before the Unix epoch.
    fileprivate func divideFloor(by divisor: Int64) -> Int64 {
        let quotient = self / divisor
        let remainder = self % divisor
        return remainder < 0 ? quotient - 1 : quotient
    }
}
