import Foundation
import HomerContracts

public enum BudgetError: LocalizedError, Equatable {
    case reversed, missingLower, revised, duplicate, unsigned
    public var errorDescription: String? {
        switch self {
        case .reversed: "Check that the high amount is at least the low amount."
        case .missingLower: "Enter a low amount first."
        case .revised: "A selected offer or reservation changed. Reselect the costs for this comparison."
        case .duplicate: "Two updates to the same booking are selected. Choose one version."
        case .unsigned: "Choose an offer with a stated USD total to compare it."
        }
    }
}

public struct CostInput: Sendable, Hashable {
    public var low: String
    public var high: String
    public init(low: String = "", high: String = "") {
        self.low = low
        self.high = high
    }
    public func cents() throws -> ClosedRange<Int>? {
        let a = try MoveMoney.parse(low), b = try MoveMoney.parse(high)
        guard let a else {
            if b != nil { throw BudgetError.missingLower }
            return nil
        }
        let upper = b?.amountCents ?? a.amountCents
        guard upper >= a.amountCents else { throw BudgetError.reversed }
        return a.amountCents...upper
    }
}

public struct TransportBudget: Sendable {
    public enum Expense: String, CaseIterable, Sendable {
        case rental = "Other rental or container costs"
        case labor = "Other help with loading or unloading"
        case travel = "Extra days, mileage, fuel and tolls"
        case supplies = "Cartons, materials and equipment"
        case storage = "Other storage and delivery costs"
        case coverage = "Protection, permits, fees and tax"
    }
    public var selected = Set<UUID>()
    public var costs: [Expense: CostInput] = [:]
    public var offerID: UUID?
    public var moverExtras = CostInput()

    public init() {}

    public struct Comparison: Sendable {
        public let selfMove: ClosedRange<Int>
        public let mover: ClosedRange<Int>?
        public let open: [String]
        public var difference: String? {
            guard open.isEmpty, let mover else { return nil }
            if selfMove.upperBound < mover.lowerBound {
                return "Your DIY range is lower by " + Self.display((mover.lowerBound - selfMove.upperBound)...(mover.upperBound - selfMove.lowerBound)) + "."
            }
            if mover.upperBound < selfMove.lowerBound {
                return "The mover range is lower by " + Self.display((selfMove.lowerBound - mover.upperBound)...(selfMove.upperBound - mover.lowerBound)) + "."
            }
            return "The ranges overlap. Compare the time, labor and scheduling you would take on."
        }
        public static func display(_ range: ClosedRange<Int>) -> String {
            let low = MoveMoney.usd(range.lowerBound)
            return range.lowerBound == range.upperBound ? low : low + "–" + MoveMoney.usd(range.upperBound)
        }
    }

    /// An exploratory worksheet. Never combine reservations that have been superseded,
    /// infer an unknown expense is free, or add a deposit to an already quoted total.
    public func compare(on board: MoveBoard) throws -> Comparison {
        let included = board.reservations.filter { selected.contains($0.id) }
        guard included.count == selected.count else { throw BudgetError.revised }
        var open: [String] = []
        var low = 0, high = 0
        var older = Set<UUID>()
        for row in included {
            if let prior = row.value.supersedesId, !older.insert(prior).inserted { throw BudgetError.duplicate }
            guard let total = row.value.terms.total, MoveMoney.isValid(total) else {
                open.append(row.value.terms.vendor + " total")
                continue
            }
            low += total.amountCents
            high += total.amountCents
        }
        for cost in Expense.allCases {
            guard let value = try costs[cost]?.cents() else { open.append(cost.rawValue); continue }
            low += value.lowerBound
            high += value.upperBound
        }
        var mover: ClosedRange<Int>?
        if let id = offerID {
            guard let row = board.offers.first(where: { $0.id == id }) else { throw BudgetError.revised }
            let scoped = ScopeReview(board, offer: row)
            guard let lower = scoped.lowerCents, let upper = scoped.upperCents else { throw BudgetError.unsigned }
            // Without an offer review this remains an independent arithmetic
            // worksheet. Once there are answers, never ignore a known scope gap.
            if (scoped.saved || !scoped.terms.isEmpty) && !scoped.findings.isEmpty {
                open.append("Inventory or service gaps on the offer")
            }
            if let extra = try moverExtras.cents() {
                mover = (lower + extra.lowerBound)...(upper + extra.upperBound)
            } else {
                mover = lower...upper
                open.append("Mover extras")
            }
        }
        return Comparison(selfMove: low...high, mover: mover, open: open)
    }
}
