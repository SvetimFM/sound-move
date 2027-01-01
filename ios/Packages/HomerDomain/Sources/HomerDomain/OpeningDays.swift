import Foundation
import HomerContracts

/// Setup owns one tentative local day. A same-day choice is an
/// acknowledgement of a specific civil day, never a standing preference.
public struct OpeningDays: Equatable, Sendable {
    public var hasDate = false {
        didSet { if oldValue != hasDate { delivery = nil } }
    }
    public var selected: CalendarDate {
        didSet { if oldValue != selected { delivery = nil } }
    }
    public var flexibility: DateWindowFlexibility = .flexible {
        didSet { if oldValue != flexibility { delivery = nil } }
    }
    public private(set) var delivery: CalendarDate?

    public init(today: CalendarDate = .civil(Date())) { selected = today }

    public var pickup: DateWindow? {
        hasDate ? .init(earliestOn: selected, latestOn: selected, flexibility: flexibility) : nil
    }
    public var exactDay: CalendarDate? { Self.exact(pickup) }
    public var sameDay: Bool {
        get { delivery != nil && delivery == exactDay }
        set { delivery = newValue ? exactDay : nil }
    }
    public var summary: String? {
        Self.summary(
            pickup: pickup, delivery: delivery.map { .init(earliestOn: $0, latestOn: $0, flexibility: .exact) })
    }

    public static func summary(pickup: DateWindow?, delivery: DateWindow?) -> String? {
        guard pickup != nil || delivery != nil else { return nil }
        if let pickup, exact(pickup) != nil, pickup == delivery { return "Pickup and delivery · " + pickup.human }
        func stop(_ name: String, _ days: DateWindow?) -> String {
            guard let days else { return name + " open" }
            let join =
                days.flexibility == .exact ? " · " : days.flexibility == .flexible ? " around " : " (check dates) · "
            return name + join + days.human
        }
        return stop("Pickup", pickup) + " · " + stop("Delivery", delivery)
    }

    static func exact(_ date: DateWindow?) -> CalendarDate? {
        guard let date, date.flexibility == .exact, date.earliestOn == date.latestOn,
            CalendarDateMath.isReal(date.earliestOn)
        else { return nil }
        return date.earliestOn
    }
    static func check(_ date: DateWindow?, sameDay: CalendarDate?) throws {
        if let date {
            guard CalendarDateMath.isReal(date.earliestOn), CalendarDateMath.isReal(date.latestOn),
                DateWindowFlexibility.allKnown.contains(date.flexibility)
            else { throw MoveInputError.dates }
        }
        if let sameDay, exact(date) != sameDay { throw MoveInputError.dates }
    }
}

extension DateWindow {
    public var planningLabel: String {
        switch flexibility {
        case .exact: human
        case .flexible: "Around " + human
        default: human + " · Check dates"
        }
    }
}

public struct OpeningPlan: Equatable, Sendable {
    public var method: MovePlanSelectedMethod?
    public var packing: MovePlanSelectedPacking = .household
    public var priority: MovePlanSelectedPriority = .cost

    public init() {}

    public func start() throws -> MoveOpening.Start {
        guard let method else { throw MethodError.select }
        return .plan(method, packing, priority)
    }
}
