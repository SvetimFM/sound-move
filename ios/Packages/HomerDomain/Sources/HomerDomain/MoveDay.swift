import Foundation
import HomerContracts

public struct LoadLine: Identifiable, Sendable, Hashable {
    /// The load joins inventory and cartons. A source identifier on its
    /// own is only a key inside one of those collections.
    public struct Key: Hashable, Sendable {
        let subject: MoveConditionRecordedSubject
        let id: UUID
    }
    public var key: Key { .init(subject: subject, id: id) }

    public let id: UUID
    public let subject: MoveConditionRecordedSubject
    public let label: String
    public let room: String
    public let roomId: UUID
    public let fragile: Bool
    public let highValue: Bool
    public let quantity: Int
    public let approximate: Bool
    public let beforeNote: Condition?
    public let beforePhotoID: UUID?
    public let loadingPhotoID: UUID?
    public let addedLater: Bool
    public let loaded: Bool
    public let pickupNote: Condition?
    public let deliveryNote: Condition?
    public let pickupPhotoID: UUID?
    public let deliveryPhotoID: UUID?
    public let firstReport: Condition?
    public let scanAt: Date?
    public let contents: String?
    public let collision: BoxNumberConflict?

    public let separate: SeparateHistory
    public let unloadingAfterPickup: Bool
    public var received: Bool { !deliveryRecount && arrivedUnits == quantity }
    public var status: MoveConditionRecordedStatus {
        if let scanAt, deliveryNote?.value.status != .damaged, scanAt > (deliveryNote?.occurredAt ?? .distantPast) { return .received }
        return deliveryNote?.value.observed ?? .unchecked
    }
    public var issue: Condition? { status == .missing || status == .damaged ? firstReport : nil }
    public var deliveryText: String {
        if reviewSeparate { return separateStatus }
        if deliveryRecount { return "Recount this line · " + (deliveryNote?.value.summary ?? "Check delivery") }
        if let tally = deliveryNote?.value.tally { return tally.arrivalLabel }
        switch status {
        case .damaged: return "Received with damage"
        case .missing: return "Reported missing"
        case .received: return "Received"
        default: return "Not checked"
        }
    }
}

public struct Reconciliation: Sendable {
    public let lines: [LoadLine]
    public var expected: [LoadLine] { lines.filter { !$0.withheld } }
    public var loaded: Int { expected.filter(\.loaded).count }
    public var received: Int { expected.filter(\.received).count }
    public var missing: Int { expected.filter { $0.missingUnits > 0 }.count }
    public var damaged: Int { expected.filter { $0.damagedUnits > 0 }.count }
    public var unchecked: Int { expected.filter { $0.uncheckedUnits > 0 }.count }
    public var deliverySummary: String {
        if includesGroups || lines.contains(where: { $0.reviewSeparate }) { return unitSummary(delivery: true) }
        return "\(received) of \(expected.count) received · \(unchecked) unchecked · \(missing) missing · \(damaged) damaged"
    }
    public var pickupSummary: String {
        if includesGroups || lines.contains(where: { $0.reviewSeparate }) { return unitSummary(delivery: false) }
        return "\(loaded) of \(expected.count) loaded"
    }

    public init(_ board: MoveBoard) {
        let collisions = BoxNumberConflict.index(board.boxes)
        let lock = board.phases.last { $0.value.stage == .pickup }?.value
        let before = Set((lock?.itemIds ?? []).map { LoadLine.Key(subject: .item, id: $0) } +
                         (lock?.boxIds ?? []).map { LoadLine.Key(subject: .box, id: $0) })
        let rooms = Dictionary(board.rooms.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let grouped = Dictionary(grouping: board.observations) {
            LoadLine.Key(subject: $0.value.subject, id: $0.value.subjectId)
        }
        let separate = Dictionary(grouping: board.separateRecords) { $0.value.lineKey }
        let images = ConditionPhotoIndex(board)
        func line(_ id: UUID, _ room: UUID, _ label: String, _ fragile: Bool, box: BoxProjection?, item: ItemProjection? = nil) -> LoadLine {
            let subject: MoveConditionRecordedSubject = box == nil ? .item : .box
            let key = LoadLine.Key(subject: subject, id: id)
            let notes = grouped[key] ?? []
            let scan = [box?.custodyByPoint[.delivered]?.occurredAt, box?.custodyByPoint[.opened]?.occurredAt].compactMap { $0 }.max()
            let preparation = notes.filter { $0.value.status == .beforeLoading }
            let pickups = notes.filter { [.loaded, .withheld, .countedPickup].contains($0.value.status) }
            let deliveries = notes.filter { [.received, .damaged, .missing, .unchecked, .countedDelivery].contains($0.value.status) }
            let pickup = pickups.last, delivery = deliveries.last
            // A correction of the same report retains its original date, carrier and remedy.
            // Changing the condition, or finding a missing box, ends that sequence.
            let pickupRun = pickups.reversed().prefix { $0.value.status == pickup?.value.status }
            let deliveryRun = deliveries.reversed().prefix {
                $0.value.sameReport(as: delivery?.value ?? $0.value) &&
                    ($0.value.status != .missing || (scan ?? .distantPast) <= $0.occurredAt)
            }
            func proofID(_ run: [Condition], _ moment: ConditionMoment) -> UUID? {
                guard let photo = run.lazy.compactMap(\.value.captureId).first,
                      images.matches(photo, moment: moment, id: id, subject: subject, room: room) else { return nil }
                return photo
            }
            let scannedLoaded = box?.custodyByPoint[.loaded]?.occurredAt
            let quantity = max(1, min(500, item?.quantity ?? 1))
            let pickupMatches = (pickup?.value.tally?.expected ?? 1) == quantity
            let loaded = (pickup?.value.observed == .loaded && pickupMatches) ||
                (scannedLoaded ?? .distantPast) > (pickup?.occurredAt ?? .distantPast)
            let beforePhoto = proofID(Array(preparation.reversed()), .before)
            let loading = proofID(Array(pickupRun), .pickup)
            return .init(id: id, subject: subject, label: label, room: rooms[room] ?? "Room unavailable", roomId: room,
                         fragile: fragile,
                         highValue: item?.highValue ?? false, quantity: quantity, approximate: item?.quantityIsEstimate ?? false,
                         beforeNote: preparation.last, beforePhotoID: beforePhoto, loadingPhotoID: loading, addedLater: lock != nil && !before.contains(key),
                         loaded: loaded, pickupNote: pickup, deliveryNote: delivery,
                         pickupPhotoID: loading ?? beforePhoto, deliveryPhotoID: proofID(Array(deliveryRun), .delivery),
                         firstReport: deliveryRun.last, scanAt: scan, contents: box?.contentsSummary,
                         collision: box.flatMap { collisions[$0.id] },
                         separate: SeparateHistory(separate[key] ?? [], pickup: pickup, quantity: quantity),
                         unloadingAfterPickup: (box?.custodyByPoint[.unloaded]?.occurredAt ?? .distantPast)
                             > (pickup?.occurredAt ?? .distantPast))
        }
        // Keep frozen identities through later disposition edits. Never resurrect a deleted box.
        // Newly added lines are called out, never silently dropped. A box scan says nothing
        // about the condition of individual contents. Report item pieces separately from cartons.
        let inventory = board.items.filter {
            let key = LoadLine.Key(subject: .item, id: $0.id)
            return before.contains(key) || $0.disposition == .move || $0.disposition == .undecided || grouped[key] != nil
        }
        lines = board.boxes.map { line($0.id, $0.roomId, "Box \($0.number)", $0.fragile, box: $0) } +
            inventory.map {
                let suffix = $0.quantity > 1 ? " × \($0.quantity)" : ""
                return line($0.id, $0.roomId, $0.label + suffix, $0.fragile, box: nil, item: $0)
            }
    }
}

public extension MoveBoard {
    /// Follow only explicit, earlier revisions for the same contracting parties. A similar
    /// name on a different bid, a deleted predecessor or an identity change breaks the link.
    func billingChain(for target: UUID?) -> Set<UUID> {
        BillingTrail(offers, target: target).included
    }

    func payments(for offerID: UUID?) -> [Charge] {
        let linked = billingChain(for: offerID)
        return charges.filter { row in
            [.payment, .refund].contains(row.value.kind) && row.value.offerId.map(linked.contains) == true
        }
    }

    /// The number follows the current display order. Selections and
    /// comparisons always use the permanent identifier, even after sync.
    func reference(_ offer: Offer) -> String { reference(for: offer.id) }

    func reference(for id: UUID?) -> String {
        guard let id, let index = offers.firstIndex(where: { $0.id == id }) else { return offerLabel(id) }
        return "#\(index + 1) · \(offerLabel(id))"
    }

    func offerLabel(_ id: UUID?) -> String {
        guard let id else { return "No linked offer" }
        guard let offer = offers.first(where: { $0.id == id }) else { return "Offer removed" }
        return "\(offer.value.terms.vendor) · \(offer.value.kind.label) · \(MoveMoney.display(offer.value.terms.total))"
    }
}

public struct MoveBalance: Hashable, Sendable {
    public let paidCents: Int
    public let receipts: ReceiptSummary
    public let linkedPaidCents: Int
    public let unlinkedCount: Int
    public let expensesCents: Int
    public let requestedCents: Int
    public let referenceCents: Int?
    public var differenceCents: Int? { referenceCents.map { $0 - linkedPaidCents } }
    public init(_ board: MoveBoard) {
        var paid = 0, extras = 0, other = 0
        for row in board.charges {
            let cents = row.value.amount.amountCents
            switch row.value.kind {
            case .payment: paid += cents
            case .refund: paid -= cents
            case .expense: other += cents
            case .extraRequested: extras += cents
            case .unrecognized: continue
            }
        }
        let summary = ReceiptSummary(board, for: board.selected?.id)
        receipts = summary
        linkedPaidCents = summary.linkedCents
        unlinkedCount = summary.count - summary.included
        paidCents = paid
        expensesCents = other
        requestedCents = extras
        if let amount = board.selected?.value.terms.total, MoveMoney.isValid(amount) { referenceCents = amount.amountCents }
        else { referenceCents = nil }
    }
}

public enum MoveIncident: Identifiable, Sendable {
    case charge(Charge)
    case release(ReleaseEntry)
    case condition(LoadLine, Condition)

    public var id: UUID {
        switch self { case .charge(let row): row.id; case .release(let row): row.id; case .condition(_, let row): row.id }
    }
    public var title: String {
        switch self {
        case .charge(let row): "Extra \(MoveMoney.display(row.value.amount)) requested"
        case .release(let row): row.value.report.kind.label
        case .condition(let line, let report):
            if line.separateConflict {
                "\(line.label) · \(line.deliveryNote?.value.summary ?? report.value.summary) · \(line.separateStatus)"
            } else {
                "\(line.label) · \(line.deliveryText)"
            }
        }
    }
    public var at: Date {
        switch self { case .charge(let row): row.occurredAt; case .release(let row): row.occurredAt; case .condition(_, let row): row.occurredAt }
    }
}

public extension MoveBoard {
    var incidents: [MoveIncident] { incidents(using: Reconciliation(self)) }
    internal func incidents(using cargo: Reconciliation) -> [MoveIncident] {
        let requests = charges.filter { $0.value.kind == .extraRequested }.map(MoveIncident.charge)
        let losses = cargo.lines.compactMap { line in line.issue.map { MoveIncident.condition(line, $0) } }
        return (requests + losses + releases.map(MoveIncident.release)).sorted { ($0.at, $0.id.uuidString) < ($1.at, $1.id.uuidString) }
    }
    var openIncidents: [MoveIncident] { incidents.filter { issues[$0.id]?.value.state != .resolved } }

    /// Keep the agreement in effect when the charge was logged, even if a later offer is selected.
    func itemizationRequest(_ charge: Charge, comparison: [String] = []) -> String {
        guard charge.value.kind == .extraRequested,
              charges.contains(where: { $0.id == charge.id && $0.value == charge.value && $0.occurredAt == charge.occurredAt })
        else { return "" }
        let baseline = offers.first { $0.id == charge.value.offerId }
        let verb = baseline?.value.kind == .agreed ? "agreed total" : "estimate"
        var lines = ["Hello,", "I'm following up on an additional request for \(MoveMoney.display(charge.value.amount)) recorded on \(CalendarDate.civil(charge.occurredAt).human)."]
        if let total = baseline?.value.terms.total {
            lines.append("The \(verb) I have on file is \(MoveMoney.display(total)).")
        }
        let earlier = baseline.flatMap { reading(for: $0.id) }
        let latest = reading(for: charge.id)
        if let earlier {
            lines.append("I recorded \(earlier.label) for the linked offer.")
        }
        if let latest {
            lines.append("The basis I recorded for this request is \(latest.label). Please provide the measurements or weight records supporting it.")
        }
        lines += shipmentQuestions(for: charge)
        lines += comparison
        lines += ["Please send an itemized explanation showing the original inventory and services, any additions, rates, quantities and dates of approval. Include the supporting documents, payments credited and the revised balance.",
                  "This request for information does not authorize additional charges.",
                  "Please confirm the delivery arrangements in writing. Thank you."]
        return lines.joined(separator: "\n\n")
    }
}

public extension MoveBoard {
    /// Update the existing QR manifest and this move's log in the same store transaction.
    /// The second context owns a different idempotency key.
    func batch(_ action: MoveAction, context: CommandContext, custody: CommandContext,
               measurement: ShipmentReading? = nil, prospect: LeadSnapshot? = nil) throws -> [EventEnvelope] {
        let message: ExtraDecision?
        if case .money(_, _, _, _, let decision) = action, let decision {
            guard decision.measurement == measurement else { throw MessageInputError.stale }
            message = decision
        } else { message = nil }
        let entry = try record(action, context: context)
        var lead = prospect
        if case .moveOfferRecorded(let v) = entry.event {
            if let baseline = offers.first(where: { $0.id == v.baselineId }) {
                let inherited = prospects(for: baseline)
                if lead == nil, inherited.count == 1, let prior = inherited.first, prior.version != nil, prior.profile?.role != .labor {
                    lead = LeadSnapshot(self, prior)
                }
            }
        } else if lead != nil { throw ProspectError.source }
        if measurement != nil || lead != nil {
            let pending = MoveBoard(move: move, homes: [origin, destination].compactMap { $0 }, rooms: rooms,
                                    items: items, boxes: boxes, captures: captures, documents: documents, events: entries + [entry],
                                    routeRevision: routeRevision)
            var result = [entry]
            if let lead {
                result.append(try pending.record(.prospect(.link(lead, offerID: entry.streamId)), context: context.part(11)))
            }
            if let measurement {
                result.append(try pending.record(.measurement(entry.streamId, measurement, message: message), context: context.part(10)))
            }
            return result
        }
        if case .delete(let target) = action {
            let affected = entries.filter { row in
                switch row.event {
                case .moveLossValueRecorded(let value): value.entryId == target
                case .moveMeasurementRecorded(let value): value.entryId == target
                case .moverCheckRecorded(let value): value.offerId == target
                case .moveScopeRecorded(let value): value.offerId == target
                case .moverLeadLinked(let value): value.offerId == target
                case .moveReleaseContactRecorded(let value): value.reportId == target
                case .moveIssueUpdated(let value): value.entryId == target
                default: false
                }
            }
            var changes = [entry] + (try affected.enumerated().map { index, row in
                try record(.delete(row.streamId), context: context.part(index + 1))
            })
            for row in entries {
                if case .moveSeparateRecorded(let value) = row.event, value.pickupId == target {
                    changes.append(try row.removingChild(of: entry))
                }
            }
            if let reset = try utilityReset(removing: target, context: context.part(changes.count)) {
                changes.append(reset)
            }
            if let reset = try overnightReset(removing: target, context: context.part(changes.count)) {
                changes.append(reset)
            }
            if let reset = try mailReset(removing: target, context: context.part(changes.count)) {
                changes.append(reset)
            }
            return changes
        }
        guard case .condition(let id, .box, let state, _, _, _) = action else { return [entry] }
        let point: BoxCustodyPoint
        switch state {
        case .loaded: point = .loaded
        case .received, .damaged: point = .delivered
        default: return [entry]
        }
        guard let box = boxes.first(where: { $0.id == id }), !box.hasReached(point) else { return [entry] }
        return [entry, try BoxCommands.recordBoxCustody(householdId: move.householdId, boxId: id,
            custodyPoint: point, who: .me, occurredAt: context.occurredAt, context: custody)]
    }
}

public extension MoveConditionRecordedStatus {
    var label: String {
        switch self {
        case .received: "Received"
        case .damaged: "Received damaged"
        case .missing: "Missing"
        case .loaded: "Loaded"
        case .withheld: "Kept off the load"
        case .beforeLoading: "Before loading"
        case .countedPickup: "Count loaded pieces"
        case .countedDelivery: "Count received pieces"
        default: "Not checked"
        }
    }
}

public extension MoveStageChangedStage {
    var isArrival: Bool { self == .delivery || self == .closed }
    var actionTitle: String {
        switch self {
        case .planning: "Start pickup"
        case .pickup: "Finish loading"
        case .transit: "Start delivery"
        case .delivery: "Review and close"
        case .closed: "Reopen delivery"
        default: "Review move"
        }
    }
    var next: MoveStageChangedStage {
        switch self {
        case .planning: .pickup
        case .pickup: .transit
        case .transit, .closed: .delivery
        case .delivery: .closed
        default: .planning
        }
    }
}

public extension LoadLine {
    var pickupText: String {
        if pickupRecount { return "Recount this line · " + (pickupNote?.value.summary ?? "Check pickup") }
        if let tally = pickupNote?.value.tally { return tally.loadingLabel }
        if reviewSeparate { return separateStatus }
        if restored && !loaded { return "Pickup unconfirmed" }
        if loaded { return "Loaded" }
        return beforeNote == nil ? "Not checked" : "Condition recorded · loading unchecked"
    }
}
public extension LoadLine {
    func needsCheck(arrival: Bool) -> Bool {
        separateConflict || (!withheld && (arrival ? uncheckedUnits > 0 : !loaded))
    }
}

public extension Reconciliation {
    func filtered(_ search: String, arrival: Bool, pendingOnly: Bool) -> [LoadLine] {
        let query = PieceSearch(search)
        return lines.filter { (!pendingOnly || $0.needsCheck(arrival: arrival)) && query.includes($0) }
    }
}
public extension MoveConditionRecordedStatus {
    static func choices(arrival: Bool) -> [Self] {
        arrival ? [.received, .damaged, .missing, .unchecked] : [.loaded, .withheld]
    }
}
