import Foundation
import HomerContracts

/// The schedule and the overnight bag have different meanings. Switching
/// carriers on the same days does not give the post office new instructions.
/// When a commitment replaces a quote, only that commitment sets that day.
private struct MailBasis {
    let key: String
    let legacy: Bool

    init(_ board: MoveBoard) {
        let dates = Set(
            board.entries.compactMap { entry -> UUID? in
                guard case .moveBookingRecorded(let value) = entry.event,
                    value.kind == .pickup || value.kind == .delivery
                else { return nil }
                return entry.streamId
            })
        let booked = Set(board.bookings.map(\.value.kind) + board.competingDates.map(\.kind))
        let offers = Dictionary(uniqueKeysWithValues: board.offers.map { ($0.id, $0.value.terms) })
        var revisions = dates
        var prior: [DateWindow?] = [booked.contains(.pickup) ? nil : board.move.dateWindow, nil]
        var checked = false
        for entry in board.entries {
            switch entry.event {
            case .moveBookingRecorded where dates.contains(entry.streamId):
                checked = false
            case .moveBookingChosen(let choice) where dates.contains(choice.keepId):
                revisions.insert(entry.streamId)
                checked = false
            case .movePlanSelected(let plan):
                let terms = plan.offerId.flatMap { offers[$0] }
                let proposed: [DateWindow?] = [
                    booked.contains(.pickup) ? nil : (terms?.pickup ?? board.move.dateWindow),
                    booked.contains(.delivery) ? nil : terms?.delivery,
                ]
                if proposed != prior {
                    revisions.insert(entry.streamId)
                    checked = false
                }
                prior = proposed
            case .moveTaskChanged(let value) where value.key == MailReminder.task:
                checked = value.done
                if !checked { revisions.insert(entry.streamId) }
            default: break
            }
        }
        legacy = checked && board.routeRevision == RouteRevision()
        key = CostContext.mailKey(board, revisions: revisions)
    }
}

extension MoveMailReviewed {
    /// Check the cross-field rule in addition to the generated schema.
    public var hasValidSteps: Bool {
        (try? validate()) != nil && (!whole || steps.isEmpty) && MailReminder.ordered(steps) == steps
    }
}

public enum MailError: LocalizedError, Equatable {
    case stale
    case incomplete
    case competing

    public func message(spanish: Bool) -> String {
        let words = MailWords(spanish: spanish)
        switch self {
        case .stale: return words(.stale)
        case .incomplete: return words(.incomplete)
        case .competing: return words(.competing)
        }
    }
    public var errorDescription: String? { message(spanish: false) }
}

/// A read of a finite set of review versions. Each version replaces the
/// specific records that the person saw. Concurrent decisions cannot be
/// unioned, and no part of the graph depends on phone or server clocks.
struct MailVersions {
    let current: [MoveRecord<MoveMailReviewed>]
    let incomplete: Bool
    init(_ records: [MoveRecord<MoveMailReviewed>]) {
        var incoming = [UUID: Int]()
        var replaces = [UUID: [UUID]]()
        var invalid = false
        var ready = [UUID]()
        for row in records {
            let value = row.value
            if !value.hasValidSteps { invalid = true }
            incoming[row.id] = value.previousIds.count
            if value.previousIds.isEmpty { ready.append(row.id) }
            for prior in value.previousIds { replaces[prior, default: []].append(row.id) }
        }
        var visited = 0
        while let id = ready.popLast() {
            visited += 1
            for child in replaces[id] ?? [] {
                incoming[child, default: 0] -= 1
                if incoming[child] == 0 { ready.append(child) }
            }
        }
        current = records.filter { replaces[$0.id] == nil }.sorted { $0.id.uuidString < $1.id.uuidString }
        incomplete = invalid || visited != records.count || (!records.isEmpty && current.isEmpty)
    }
}

public struct MailReminder: Hashable, Sendable {
    public static let task = "address"
    public static let all: [MailReviewStep] = [.post, .senders, .records]
    static func ordered<S: Sequence>(_ steps: S) -> [MailReviewStep] where S.Element == MailReviewStep {
        let chosen = Set(steps)
        return all.filter { chosen.contains($0) }
    }
    public static func recognizes(_ key: String) -> Bool {
        key == task || key.hasPrefix("address-")
    }

    public struct Version: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let whole: Bool
        public let steps: [MailReviewStep]
    }
    public let versions: [Version]
    public let incomplete: Bool
    let household: UUID
    let move: UUID
    let contextKey: String
    public let completion: String
    public let steps: [MailReviewStep]
    public let manual: Bool
    public var done: Bool { !incomplete && !competing && (manual || steps == Self.all) }
    public var competing: Bool { versions.count > 1 }
    public var issue: MailError? { incomplete ? .incomplete : competing ? .competing : nil }
    public var title: String {
        if incomplete { return "Check sync for missing mail decisions" }
        if competing { return "Review competing mail records" }
        if steps.isEmpty { return "Review mail forwarding and update senders" }
        return "Review mail and address changes · \(steps.count) of 3 reviewed"
    }

    public init(_ board: MoveBoard) {
        let basis = MailBasis(board)
        let records = board.entries.compactMap { row -> MoveRecord<MoveMailReviewed>? in
            guard case .moveMailReviewed(let value) = row.event, value.contextKey == basis.key else { return nil }
            return .init(row, value)
        }
        let history = MailVersions(records)
        let visible = history.current
        household = board.move.householdId
        move = board.move.id
        contextKey = basis.key
        incomplete = history.incomplete
        versions = visible.map { .init(id: $0.id, whole: $0.value.whole, steps: $0.value.steps) }
        let unambiguous = !history.incomplete && visible.count == 1
        steps = unambiguous ? visible[0].value.steps : []
        manual = records.isEmpty ? basis.legacy : (unambiguous && visible[0].value.whole)
        completion =
            "address-"
            + CostContext.mailChange(
                context: basis.key, stage: board.phases.last?.id, versions: versions.map(\.id), manual: manual)
    }

    func record(whole: Bool, steps: [MailReviewStep]) throws -> MoveMailReviewed {
        guard !incomplete else { throw MailError.incomplete }
        let value = MoveMailReviewed(
            type: "move.mail_reviewed", moveId: move, contextKey: contextKey, whole: whole, steps: steps,
            previousIds: versions.map(\.id))
        guard value.hasValidSteps else { throw MailError.stale }
        return value
    }

    func toggled(_ key: String, done desired: Bool, stage: MoveStageChangedStage) throws -> MoveMailReviewed {
        if let issue { throw issue }
        guard stage != .closed, key == completion, desired != done else { throw MailError.stale }
        return try record(whole: desired, steps: [])
    }
}

extension MoveBoard {
    /// A removed date can uncover a former date. A removed review can expose
    /// an old assertion. Leave a reopening marker without reproducing either.
    func mailReset(removing id: UUID, context: CommandContext) throws -> EventEnvelope? {
        guard let removed = entries.first(where: { $0.streamId == id }),
            entries.contains(where: {
                if case .moveMailReviewed = $0.event { return true }
                if case .moveTaskChanged(let v) = $0.event { return v.key == MailReminder.task && v.done }
                return false
            })
        else { return nil }
        switch removed.event {
        case .moveMailReviewed(let review):
            guard review.contextKey == MailBasis(self).key else { return nil }
        case .moveTaskChanged(let task) where task.key == MailReminder.task: break
        case .moveBookingRecorded, .moveBookingChosen, .movePlanSelected, .moveOfferRecorded:
            let after = MoveBoard(
                move: move, homes: [origin, destination].compactMap { $0 },
                events: entries.filter { $0.streamId != id }, routeRevision: routeRevision)
            guard MailBasis(self).key != MailBasis(after).key else { return nil }
        default: return nil
        }
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        let reset = MoveTaskChanged(type: "move.task_changed", moveId: move.id, key: MailReminder.task, done: false)
        return try EventEnvelopeBuilder.makeEnvelope(
            index: 1, householdId: move.householdId, streamType: .moveEntry,
            streamId: DeterministicID.derive(from: context.commandId, index: 0), event: .moveTaskChanged(reset),
            actor: actor,
            provenance: provenance, proposalId: nil, context: context)
    }
}
