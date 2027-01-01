import Foundation
import HomerContracts

public enum MethodError: Error, LocalizedError, Equatable {
    case stale, blocked, select, release

    public var errorDescription: String? {
        switch self {
        case .stale: "The move or one of the checks changed. Reopen the comparison to use the current details."
        case .blocked: "This method doesn’t fit the limits you entered. Check the answers or choose another method."
        case .select: "Choose a method first."
        case .release: "Confirm the change to your selected offer. Keeping an offer on file doesn’t cancel a service."
        }
    }
}

extension MoveBoard {
    public var needsPlacementReview: Bool {
        guard let answers = plan?.preferences, answers.placement != nil else { return false }
        return answers.sites != CostContext.siteKey(self)
    }

    public var methodAnswers: MethodAnswers {
        let answers = plan?.preferences
        return .init(
            priority: plan?.priority ?? .cost, packing: plan?.packing ?? .household,
            canDrive: answers?.canDrive, vehicle: answers?.vehicle,
            placement: needsPlacementReview ? nil : answers?.placement,
            hiredLoading: answers?.hiredLoading, firmDays: answers?.firmDays,
            budgetText: MoveMoney.input(answers?.budget))
    }

    /// The earliest entry in the current run of equivalent plans owns
    /// the checklist. Editing only the budget leaves arrangements intact.
    /// Returning to a previous method starts a new run.
    var methodTaskSource: UUID? {
        guard let plan else { return nil }
        var source: UUID?
        for e in entries.reversed() {
            guard case .movePlanSelected(let other) = e.event else { continue }
            guard other.method == plan.method, other.priority == plan.priority, other.packing == plan.packing,
                other.offerId == plan.offerId,
                let old = other.preferences, let current = plan.preferences,
                old.sites == current.sites, old.canDrive == current.canDrive, old.vehicle == current.vehicle,
                old.placement == current.placement, old.hiredLoading == current.hiredLoading,
                old.firmDays == current.firmDays
            else { break }
            source = e.streamId
        }
        return source
    }

    public var daysStillOpen: Bool {
        guard let pickup, let delivery, pickup.flexibility == .exact, delivery.flexibility == .exact,
            pickup.earliestOn == pickup.latestOn, delivery.earliestOn == delivery.latestOn
        else { return true }
        return !conflicts.isEmpty
    }
}

/// A short-lived snapshot for the comparison sheet. Typed answers never
/// carry user text other than the editable amount. At save time the store
/// recomputes the basis with the current authority checks inside its writer.
private struct MethodBasis: Equatable, Sendable {
    let move: MoveProjection
    let sites: String
    let items: [ItemProjection]
    let boxes: [BoxProjection]
    let records: [UUID]
    let prices: [MethodPrice]
    let limited: Bool
    let daysOpen: Bool
    let original: MethodAnswers
    let priorOffer: UUID?
    let warnings: [String]
    let hadPlan: Bool
    let needsPlacementReview: Bool
    let reservationCount: Int
    let dates: String
    let datesWithoutOffer: String?
    let daysOpenWithoutOffer: Bool

    init(_ board: MoveBoard, now: Date) {
        move = board.move
        sites = CostContext.siteKey(board)
        items = board.items
        boxes = board.boxes
        records = board.entries.map(\.streamId)
        prices = board.costReviews(now: now).map(MethodPrice.init)
        let access = board.requirements?.value
        limited = access?.origin.truck == .limited || access?.destination.truck == .limited
        daysOpen = board.daysStillOpen
        original = board.methodAnswers
        priorOffer = board.selected?.id
        hadPlan = board.plan != nil
        needsPlacementReview = board.needsPlacementReview
        reservationCount = board.reservations.count
        dates = "Pickup · \(board.pickup?.human ?? "Open")\nDelivery · \(board.delivery?.human ?? "Open")"
        let pickup = board.bookings.last { $0.value.kind == .pickup }?.window ?? board.move.dateWindow
        let delivery = board.bookings.last { $0.value.kind == .delivery }?.window
        if board.selected != nil && (pickup != board.pickup || delivery != board.delivery) {
            datesWithoutOffer = "Pickup · \(pickup?.human ?? "Open")\nDelivery · \(delivery?.human ?? "Open")"
        } else {
            datesWithoutOffer = nil
        }
        daysOpenWithoutOffer =
            pickup?.flexibility != .exact || delivery?.flexibility != .exact
            || pickup?.earliestOn != pickup?.latestOn || delivery?.earliestOn != delivery?.latestOn
            || !board.conflicts(pickup: pickup, delivery: delivery).isEmpty
        var warnings = board.conflicts
        if let picked = board.selected {
            let check = HandoffCheck(board: board, offer: picked, now: now)
            if let first = check.concerns.first ?? check.gaps.first { warnings.append(first) }
        }
        if board.openIncidents.contains(where: { if case .charge = $0 { true } else { false } }) {
            warnings.append("An extra request is still open. Review it separately in Money & issues.")
        }
        self.warnings = warnings
    }
}

public struct MethodChoice: Equatable, Sendable {
    private let basis: MethodBasis
    public var answers: MethodAnswers {
        didSet { if oldValue != answers { releaseOffer = false } }
    }
    public var method: MovePlanSelectedMethod? {
        didSet { if oldValue != method { releaseOffer = false } }
    }
    public var releaseOffer = false
    public var dropsOffer: Bool { method != nil && method != .professional && basis.priorOffer != nil }
    public var recheckPlacement: Bool { basis.needsPlacementReview }
    public var hasReservations: Bool { basis.reservationCount > 0 }
    public var dates: String { basis.dates }
    public var newDates: String? { dropsOffer ? basis.datesWithoutOffer : nil }
    public var hasPrices: Bool { !basis.prices.isEmpty }
    public var methodAllowed: Bool {
        guard let method, MovePlanSelectedMethod.allKnown.contains(method) else { return false }
        return answers.limits(for: method).blocks.isEmpty
    }
    public var canApply: Bool {
        methodAllowed && answers.budgetIsValid && (!dropsOffer || releaseOffer)
    }

    public init(_ board: MoveBoard, now: Date) {
        let basis = MethodBasis(board, now: now)
        self.basis = basis
        answers = basis.original
        method = board.plan?.method
    }

    public var comparison: MethodComparison {
        .init(
            answers, prices: basis.prices,
            changed: !basis.hadPlan || newDates != nil || answers.scopeChanged(from: basis.original),
            accessLimited: basis.limited, needsDays: dropsOffer ? basis.daysOpenWithoutOffer : basis.daysOpen,
            warnings: basis.warnings)
    }

    func payload(on board: MoveBoard, now: Date) throws -> MovePlanSelected {
        guard let method else { throw MethodError.select }
        guard methodAllowed, MovePlanSelectedPriority.allKnown.contains(answers.priority),
            MovePlanSelectedPacking.allKnown.contains(answers.packing)
        else { throw MethodError.blocked }
        guard !dropsOffer || releaseOffer else { throw MethodError.release }
        guard basis == MethodBasis(board, now: now) else { throw MethodError.stale }
        let prefs = MovePreferences(
            canDrive: answers.canDrive, vehicle: answers.vehicle, placement: answers.placement,
            hiredLoading: answers.hiredLoading, firmDays: answers.firmDays,
            budget: try answers.checkedLimit(), sites: basis.sites)
        return .init(
            type: "move.plan_selected", moveId: board.move.id, method: method, packing: answers.packing,
            priority: answers.priority, offerId: method == .professional ? basis.priorOffer : nil, preferences: prefs)
    }
}

extension SeattleChoices {
    public var answers: MethodAnswers {
        .init(
            priority: .init(rawValue: priority.rawValue), packing: .init(rawValue: packing.rawValue),
            canDrive: canDrive, vehicle: vehicle, placement: placement, hiredLoading: hiredLoading,
            firmDays: firmDays, budgetText: MoveMoney.input(budget))
    }
}

extension MethodAnswers {
    /// Only these names are portable. The current plan entry and site
    /// fingerprint are local to the receiving move and always regenerated.
    func taskNames(for method: MovePlanSelectedMethod) -> Set<String> {
        var names = Set<String>()
        if hiredLoading == true { names.insert("plan-load") }
        if packing != .household { names.insert("plan-pack") }
        if firmDays == true || priority == .timing { names.insert("plan-days") }
        if method == .container && placement != true { names.insert("plan-place") }
        if [.rental, .selfMove].contains(method) && canDrive != true { names.insert("plan-driver") }
        if method == .selfMove && vehicle != true { names.insert("plan-vehicle") }
        return names
    }
}
