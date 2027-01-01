import Foundation
import HomerContracts

/// Arithmetic only. ScopeReview decides which written extras apply.
/// A deposit is shown next to the bill and never participates here.
public struct BidPrice: Equatable, Sendable {
    public let base: Int?
    public let extras: ClosedRange<Int>?
    public let subtotal: ClosedRange<Int>?
    public var additionsLabel: String { extras.map(Self.display) ?? "None priced" }
    public var subtotalLabel: String { subtotal.map(Self.display) ?? "Check the total" }

    init(offer: Offer, terms: [ScopeReview.Term]) {
        let total = offer.value.terms.total
        let quote = total.flatMap { MoveMoney.isValid($0) ? $0.amountCents : nil }
        let prices = terms.compactMap(\.value).filter { $0.treatment == .extra && $0.low != nil }
        self.init(base: quote, charges: prices.map { ($0.low?.amountCents ?? -1, $0.high?.amountCents ?? -1) })
    }

    init(base: Int?, charges: [(Int, Int)]) {
        let valid = 0...MoveMoney.upperBound
        self.base = base.flatMap { valid.contains($0) ? $0 : nil }
        guard charges.count <= MovingService.allKnown.count,
            charges.allSatisfy({
                valid.contains($0.0) && valid.contains($0.1) && $0.0 <= $0.1
            })
        else {
            extras = nil
            subtotal = nil
            return
        }
        let lo = charges.reduce(0) { $0 + $1.0 }
        let hi = charges.reduce(0) { $0 + $1.1 }
        extras = charges.isEmpty ? nil : lo...hi
        // Keep a written $0 visible. Check it before comparing bids.
        if let amount = self.base, amount > 0 {
            subtotal = (amount + lo)...(amount + hi)
        } else {
            subtotal = nil
        }
    }

    static func display(_ range: ClosedRange<Int>) -> String {
        if range.lowerBound == range.upperBound { return MoveMoney.usd(range.lowerBound) }
        return "\(MoveMoney.usd(range.lowerBound))–\(MoveMoney.usd(range.upperBound))"
    }
}

public struct BidDifference: Equatable, Sendable {
    public enum Shape: String, Sendable { case unknown, equal, sameRange, touches, overlaps, above, below }
    /// All differences are B minus A, in signed integer cents.
    public let quoted: Int?
    public let known: ClosedRange<Int>?
    public let shape: Shape

    public init(_ a: BidPrice, _ b: BidPrice) {
        guard let first = a.base, let second = b.base, first > 0, second > 0 else {
            quoted = nil
            known = nil
            shape = .unknown
            return
        }
        quoted = second - first
        guard let x = a.subtotal, let y = b.subtotal else {
            known = nil
            shape = .unknown
            return
        }
        let low = y.lowerBound - x.upperBound
        let high = y.upperBound - x.lowerBound
        known = low...high
        if low > 0 {
            shape = .above
        } else if high < 0 {
            shape = .below
        } else if x == y {
            shape = low == high ? .equal : .sameRange
        } else if low == 0 || high == 0 {
            shape = .touches
        } else {
            shape = .overlaps
        }
    }
    public var reverses: Bool {
        guard let quoted else { return false }
        return (quoted < 0 && shape == .above) || (quoted > 0 && shape == .below)
    }
    public var quoteText: String {
        guard let quoted else { return "Confirm both written totals" }
        if quoted == 0 { return "Same quoted price" }
        return "B is \(MoveMoney.usd(abs(quoted))) \(quoted < 0 ? "lower" : "higher")"
    }
    public var knownText: String {
        guard let known else { return "Check both totals and separate charges first" }
        let lo = known.lowerBound
        let hi = known.upperBound
        switch shape {
        case .equal: return "Same subtotal"
        case .sameRange: return "Same range of subtotals"
        case .touches:
            let span = MoveMoney.usd(max(-lo, hi))
            return hi == 0 ? "B is equal or up to \(span) lower" : "B is equal or up to \(span) higher"
        case .overlaps:
            return "B ranges from \(MoveMoney.usd(-lo)) below A to \(MoveMoney.usd(hi)) above A"
        case .above: return "B is \(BidPrice.display(known)) higher"
        case .below: return "B is \(BidPrice.display((-hi)...(-lo))) lower"
        case .unknown: return "Check both totals and separate charges first"
        }
    }

    public var message: String {
        if reverses { return "The lower quote has the higher subtotal." }
        switch shape {
        case .sameRange, .touches, .overlaps: return "The subtotals overlap."
        case .unknown: return "Check the missing or zero amount."
        case .equal: return "Compare the work behind the same subtotal."
        default: return "Compare the amounts on paper."
        }
    }
    public static let method =
        "Start with each written total. Add only separate prices entered for the services you selected. Keep deposits out. Compare B’s low end with A’s high end and B’s high end with A’s low end. These subtotals leave out exclusions, unpriced work and changes to the load. Confirm full charges in writing."
}
