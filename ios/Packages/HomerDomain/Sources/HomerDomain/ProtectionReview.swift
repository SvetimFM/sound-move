import Foundation

/// Ephemeral comparison. There is no move, claim or event identifier
/// here. An explicit route refers to the whole shipment.
public struct ProtectionReview: Sendable, Equatable {
    public typealias Phrase = ProtectionWords.Phrase
    public enum Decision: Equatable, Sendable {
        case guide
        case check(Phrase)
        case example(Example)
    }
    public struct Example: Equatable, Sendable {
        /// Hundredths of one cent per pound, and hundredths of one pound.
        public let rate, low, high: Int
        /// All financial comparisons in cents. Endpoints rounded outwards.
        public let min, max: Int
        public let price, gapMin, gapMax: Int?
        public let rounded: Bool

        public var inputs: String {
            let weights = decimal(low) + (low == high ? "" : "–" + decimal(high))
            return decimal(rate) + "¢ × " + weights + " lb"
        }

        private func decimal(_ value: Int) -> String {
            if value % 100 == 0 { return String(value / 100) }
            return String(value / 100) + "." + String(format: "%02d", value % 100)
        }

        public var amount: String { interval(min, max) }
        public var difference: String? {
            guard let gapMin, let gapMax, gapMax > 0 else { return nil }
            return interval(gapMin, gapMax)
        }
        private func interval(_ a: Int, _ b: Int) -> String {
            a == b ? MoveMoney.usd(a) : MoveMoney.usd(a) + " – " + MoveMoney.usd(b)
        }
    }

    public var route = Route.unsure {
        didSet {
            if oldValue != route {
                kind = .unclear
                clear()
            }
        }
    }
    public var kind = Kind.unclear {
        didSet { if oldValue != kind { clear() } }
    }
    public var one = false
    public var range = false {
        didSet { if !range { high = "" } }
    }
    public var rate = ""
    public var low = ""
    public var high = ""
    public var price = ""
    public init() {}

    private mutating func clear() {
        one = false
        range = false
        rate = ""
        low = ""
        high = ""
        price = ""
    }
    public var eligible: Bool { route != .unsure && kind == .weight }

    /// Single ASCII decimal separator (dot or comma). No thousands
    /// separators, silent rounding, scientific notation or hidden controls.
    private static func hundredths(_ input: String, limit: Int = 1_000_000) -> Int? {
        guard input.utf8.count <= 32 else { return nil }
        let raw = input.trimmingCharacters(in: CharacterSet(charactersIn: " "))
        let parts = raw.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "." || $0 == "," })
        guard (1...2).contains(parts.count), let first = parts.first,
            (1...7).contains(first.count), parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
            let whole = Int(first)
        else { return nil }
        var result = whole * 100
        if parts.count == 2 {
            guard (1...2).contains(parts[1].count), let fraction = Int(parts[1]) else { return nil }
            result += fraction * (parts[1].count == 1 ? 10 : 1)
        }
        return result > 0 && result <= limit ? result : nil
    }

    public var decision: Decision {
        guard eligible else { return .guide }
        guard one else { return .check(.checkOne) }
        guard let r = Self.hundredths(rate), r >= 100 else { return .check(.checkRate) }
        if route == .interstate && r != 6_000 { return .check(.differentRate) }
        guard let a = Self.hundredths(low) else { return .check(.checkLow) }
        guard let b = range ? Self.hundredths(high) : a, b >= a else { return .check(.checkHigh) }
        let replacement = Self.hundredths(price, limit: 999_999_999)
        if replacement == nil && (price.utf8.count > 32 || !price.utf8.allSatisfy({ $0 == 32 })) {
            return .check(.checkPrice)
        }
        // Maximum product is 10^12. The operations below are exact Int
        // arithmetic. For a fractional cent retain both bounding values.
        let left = a * r / 10_000
        let right = (b * r + 9_999) / 10_000
        return .example(
            .init(
                rate: r, low: a, high: b, min: left, max: right, price: replacement,
                gapMin: replacement.map { max(0, $0 - right) }, gapMax: replacement.map { max(0, $0 - left) },
                rounded: a * r % 10_000 != 0 || b * r % 10_000 != 0))
    }
}
