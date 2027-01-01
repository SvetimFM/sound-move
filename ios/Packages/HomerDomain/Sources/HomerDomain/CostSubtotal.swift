import Foundation
import HomerContracts

/// A working subtotal, never a balance due. Only explicitly linked price
/// sources and separately entered lines can contribute. A nil amount is
/// different from a written price of zero.
public struct CostSubtotal: Sendable {
    public struct Source: Sendable {
        public let title: String
        public let cents: ClosedRange<Int>?
        public var display: String {
            cents.map(TransportBudget.Comparison.display) ?? "Unknown"
        }
    }

    public let calculations: [CostCalculation]
    public let sources: [Source]
    public let cents: ClosedRange<Int>?
    public let open: [String]
    public let notes: [String]
    public let linkedPayments: Int?
    public var display: String { cents.map(TransportBudget.Comparison.display) ?? "No known prices" }

    public init(_ sheet: MoveCostSheet, board: MoveBoard) throws {
        let rates = try sheet.validatePlan()
        try board.checkCostSources(sheet)
        let costs = try CostCalculation.total(rates)
        calculations = rates
        var entries = [Source](), gaps = [String](), notes = [String]()
        var paid: Int?
        func source(_ title: String, _ money: Money?) {
            if let price = money, MoveMoney.isValid(price) {
                entries.append(.init(title: title, cents: price.amountCents...price.amountCents))
            } else {
                entries.append(.init(title: title, cents: nil))
                gaps.append(title + " needs a price.")
            }
        }
        if let offer = board.offers.first(where: { $0.id == sheet.offerId }) {
            let t = offer.value.terms
            let review = ScopeReview(board, offer: offer)
            source(t.vendor + " · " + offer.value.kind.label, t.total)
            for term in review.terms {
                if let value = term.value, value.treatment == .extra, let a = value.low, let b = value.high {
                    entries.append(.init(title: term.id.label, cents: a.amountCents...b.amountCents))
                } else if term.value?.treatment == .included {
                    notes.append(term.id.label + " already included in the offer.")
                }
            }
            if !review.servicesReviewed { gaps.append("Review access and services in your move plan.") }
            if !review.saved { gaps.append("Check your belongings against the offer in Movers & agreements.") }
            gaps += review.findings
            if t.blankFields || !t.written || !t.surveyed { gaps.append("Get complete written terms covering the surveyed load.") }
            if t.cashOnly { gaps.append("Verify the cash-only request independently before relying on this price.") }
            if [.nonbinding, .hourly, .unknown].contains(t.quoteType) {
                notes.append("The \(t.quoteType.labelText.lowercased()) price may change. Ask how the final amount will be set.")
            }
            if let deposit = t.deposit {
                notes.append("Listed deposit · \(MoveMoney.display(deposit)). Check credit and refund terms. It is outside the addition.")
            }
            let summary = ReceiptSummary(board, for: offer.id)
            if summary.included > 0 { paid = summary.linkedCents }
            if let warning = summary.warning { gaps.append(warning) }
            let family = board.costOfferFamily(offer)
            if board.latestCostOffers.contains(where: { $0.id != offer.id && !family.isDisjoint(with: board.costOfferFamily($0)) }) {
                gaps.append("Two versions of the same offer are still open. Confirm the current terms.")
            }
            for (name, scheduled, offered) in [("pickup", board.pickup, t.pickup), ("delivery", board.delivery, t.delivery)] {
                guard let offered else { gaps.append("Ask for the \(name) window."); continue }
                notes.append("Offer \(name) · " + offered.dates(showYear: true))
                if let scheduled, CalendarDateMath.daysBetween(offered.earliestOn, scheduled.earliestOn) < 0 ||
                    CalendarDateMath.daysBetween(scheduled.latestOn, offered.latestOn) < 0 {
                    gaps.append("The planned \(name) falls outside the offer window.")
                }
            }
            gaps += board.conflicts(pickup: t.pickup, delivery: t.delivery)
        }
        for row in board.reservations where sheet.reservationIds.contains(row.id) {
            let t = row.value.terms
            source(t.kind.label + " · " + t.vendor, t.total)
            gaps += t.questions(pickup: board.pickup, delivery: board.delivery).map { t.vendor + " · " + $0 }
            notes += t.costQuestions.map { t.vendor + " · " + $0 }
            if let start = t.startWindow {
                notes.append(t.kind.startLabel + " · " + start.dates(showYear: true))
            }
            if let end = t.endWindow {
                notes.append(t.kind.endLabel + " · " + end.dates(showYear: true))
            }
            let family = board.costReservationFamily(row)
            if board.reservations.contains(where: { $0.id != row.id && !family.isDisjoint(with: board.costReservationFamily($0)) }) {
                gaps.append("Two updates to \(t.vendor) are open. Confirm which booking applies.")
            }
        }
        sources = entries
        linkedPayments = paid
        let prices = entries.compactMap(\.cents)
        if prices.isEmpty && rates.isEmpty {
            cents = nil
            gaps.append("Enter at least one price. Use an explicit zero for a free move.")
        } else {
            let low = prices.reduce(costs.lowerBound) { $0 + $1.lowerBound }
            let high = prices.reduce(costs.upperBound) { $0 + $1.upperBound }
            guard high <= MoveMoney.upperBound else { throw CostError.limit }
            cents = low...high
        }
        // Coverage never follows merely from the presence of a price.
        let unchecked = MoveCostCategory.allKnown.filter { !sheet.checked.contains($0) }.map(\.label)
        if !unchecked.isEmpty { gaps.append("Still to check · " + unchecked.joined(separator: ", ") + ".") }
        if !sheet.aligned { gaps.append("Confirm the same load, access, dates and services, counting each cost once.") }
        if board.moving.contains(where: { $0.disposition == .undecided || $0.quantityIsEstimate }) {
            gaps.append("Confirm undecided belongings and approximate counts in the inventory.")
        }
        if board.moving.contains(where: { $0.needsSizing }) {
            gaps.append("Check the size for each moving quantity in \(MoveDestination.rooms.label).")
        }
        if board.moving.isEmpty && board.boxes.isEmpty { gaps.append("Add the belongings being moved before comparing these prices.") }
        if board.pickup == nil { gaps.append("Choose the planned move date before comparing.") }
        if board.route == .unknown { gaps.append("Confirm the route for this comparison.") }
        gaps += board.competingDates.map(\.concern)
        gaps += board.conflicts(pickup: board.pickup, delivery: board.delivery)
        var seen = Set<String>()
        open = gaps.filter { seen.insert($0).inserted }
        self.notes = notes
    }
}
