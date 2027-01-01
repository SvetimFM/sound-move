import Foundation
import HomerContracts

/// Short questions above a complete typed comparison. Never treats the
/// absence of a trigger as proof that terms are unchanged or acceptable.
public struct AgreementComparison: Sendable, Equatable {
    public struct Question: Identifiable, Sendable, Equatable {
        public let id: AgreementTopic
        public let reason: String
        public var ask: String { id.ask }
    }
    public enum Cancellation: String, Sendable {
        case past, today, upcoming, unstated
    }

    public let priceChangeCents: Int?
    public let pickupEndShift: Int?
    public let deliveryEndShift: Int?
    public let cancellation: Cancellation
    public let priorities: [Question]
    public let request: String

    public init(from old: MoveTerms?, to next: MoveTerms, today: CalendarDate, reading: OfferReading? = nil) {
        let changes = Set(OfferField.allCases.filter { field in old.map { !field.matches($0, next) } ?? false })
        let total = Self.cents(old?.total, next.total)
        priceChangeCents = total
        let pickup = Self.shift(old?.pickup, next.pickup)
        let delivery = Self.shift(old?.delivery, next.delivery)
        pickupEndShift = pickup
        deliveryEndShift = delivery
        let status: Cancellation
        if let cancel = next.cancellationOn {
            let days = CalendarDateMath.daysBetween(today, cancel)
            status = days == 0 ? .today : days < 0 ? .past : .upcoming
        } else {
            status = .unstated
        }
        cancellation = status

        var questions: [Question] = []
        func add(_ topic: AgreementTopic, _ detail: String) {
            guard !questions.contains(where: { $0.id == topic }) else { return }
            questions.append(.init(id: topic, reason: detail))
        }
        if !changes.isDisjoint(with: [.vendor, .role, .carrier, .identifier]) {
            add(.parties, "Company details differ. Check the carrier and payee independently.")
        }
        var cost: [String] = []
        if next.blankFields { cost.append("You noted blanks to sign. Ask for a complete copy.") }
        if next.cashOnly { cost.append("You noted a cash-only request. Verify it with the office.") }
        if let total, total != 0 {
            cost.append("The total is \(MoveMoney.usd(abs(total))) \(total > 0 ? "higher" : "lower").")
        } else if changes.contains(.total) {
            cost.append(next.total == nil ? "The previous total needs confirmation." : "A total has been added.")
        }
        if changes.contains(.type) { cost.append("The type of estimate changed.") }
        if changes.contains(.cash) && !next.cashOnly { cost.append("Confirm the accepted payment methods again.") }
        if !cost.isEmpty { add(.payment, cost.joined(separator: " ")) }

        if status == .past { add(.refund, "Your recorded cancellation date has passed. Check what options remain.") }
        if status == .today { add(.refund, "Your recorded cancellation date is today. Check the cutoff time.") }
        var shifts: [String] = []
        if changes.contains(.pickup) {
            shifts.append(Self.explain("Pickup", next.pickup, pickup))
        }
        if changes.contains(.delivery) {
            shifts.append(Self.explain("Delivery", next.delivery, delivery))
        }
        if !shifts.isEmpty { add(.dates, shifts.joined(separator: " ")) }
        if changes.contains(.deposit) || changes.contains(.cancel) {
            add(.refund, "Deposit or cancellation details differ. Confirm the deadline and any credit in writing.")
        }
        if changes.contains(.valuation) {
            add(.protection, "The recorded loss protection changed. Check the actual selection.")
        }
        if changes.contains(.terms) { add(.extras, "The written notes differ. Read the full exclusions.") }
        if next.total == nil || next.quoteType == .unknown { add(.payment, "Confirm the total and how it can change.") }
        if next.vendor.isEmpty || next.role == .unknown || next.identifier == nil
            || next.role == .broker && next.carrier == nil
        {
            add(.parties, "Confirm the parties, roles and registrations.")
        }
        if next.pickup == nil || next.delivery == nil { add(.dates, "Confirm both service windows in writing.") }
        if next.deposit == nil || status == .unstated {
            add(.refund, "Check the deposit, refund conditions and deadlines.")
        }
        if next.valuation != .fullValue { add(.protection, "Review the valuation choice and what it covers.") }
        if let reading {
            for section in reading.passages { add(section.id, "A passage mentions this topic. Check its context.") }
        }
        priorities = Array(questions.prefix(3))

        // No pasted prose, unreviewed names, addresses, numbers from a
        // registry or inferred deadline can enter this draft.
        var notes: [String] = []
        if changes.contains(.total) {
            if let prior = old?.total, let amount = next.total, total != nil {
                notes.append(
                    "I have \(MoveMoney.display(prior)) in the earlier copy and \(MoveMoney.display(amount)) in the new one. What accounts for the difference?"
                )
            } else {
                notes.append("Please confirm which total applies.")
            }
        }
        if changes.contains(.deposit) {
            if let earlier = old?.deposit, let current = next.deposit, Self.cents(earlier, current) != nil {
                notes.append(
                    "Why did the listed deposit change from \(MoveMoney.display(earlier)) to \(MoveMoney.display(current))?"
                )
            } else {
                notes.append("Please confirm the required deposit, due date and how it will be credited.")
            }
        }
        for (key, label, earlier, later) in [
            (OfferField.pickup, "Pickup", old?.pickup, next.pickup),
            (.delivery, "Delivery", old?.delivery, next.delivery),
        ] where changes.contains(key) {
            let before = earlier?.dates(showYear: true) ?? "unconfirmed"
            let after = later?.dates(showYear: true) ?? "unconfirmed"
            notes.append("\(label) was \(before) and is now \(after). Which window can you commit to?")
        }
        if changes.contains(.cancel), let deadline = next.cancellationOn {
            notes.append("What cutoff time and refund terms apply on \(deadline.description)?")
        }
        if let reading, !reading.unresolved.isEmpty {
            notes.append(
                "Please clarify the entries for " + reading.unresolved.map(\.rawValue).joined(separator: ", ") + ".")
        }
        var ordered = questions.filter { q in
            if q.id == .dates && !shifts.isEmpty { return false }
            if q.id == .refund && changes.contains(.cancel) && next.cancellationOn != nil { return false }
            return true
        }
        ordered = Array(ordered.prefix(3))
        if next.blankFields { notes.append("Please complete the blank fields before I consider signing.") }
        notes += ordered.map(\.ask)
        if notes.isEmpty { notes = ["Please confirm the carrier, price, service dates and inclusions in writing."] }
        request =
            "Hello,\n\nCould you clarify the following in writing?\n\n"
            + notes.map { "• " + $0 }.joined(separator: "\n")
            + "\n\nPlease send the complete terms for review. This request does not accept a change.\n\nThank you."
    }

    private static func cents(_ a: Money?, _ b: Money?) -> Int? {
        guard let a, let b, MoveMoney.isValid(a), MoveMoney.isValid(b) else { return nil }
        return b.amountCents - a.amountCents
    }
    private static func shift(_ a: DateWindow?, _ b: DateWindow?) -> Int? {
        guard let a, let b else { return nil }
        return CalendarDateMath.daysBetween(a.latestOn, b.latestOn)
    }
    private static func explain(_ name: String, _ next: DateWindow?, _ days: Int?) -> String {
        guard next != nil else { return "The previous \(name.lowercased()) dates need confirmation." }
        guard let days, days != 0 else { return "\(name) details changed." }
        return "\(name) ends \(abs(days)) \(abs(days) == 1 ? "day" : "days") \(days > 0 ? "later" : "earlier")."
    }
}
