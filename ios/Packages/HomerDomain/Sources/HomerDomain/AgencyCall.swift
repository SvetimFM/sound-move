import Foundation
import HomerContracts

/// A conversation aid. The event time, text, contacts, outcome detail, identifiers
/// and any payment ledger are deliberately outside the display model.
public struct AgencyCall: Equatable, Sendable {
    public typealias Key = CallWords.Phrase
    public struct Figure: Equatable, Sendable {
        public let label: Key
        public let cents: Int
    }

    public let route: Key
    public let notes: [Key]
    public let parties: Key
    public let papers: [Key]
    public var refusalQuestions: Bool { papers.contains(.afterPayment) }

    /// Only the published agency line. No phone from an offer or report.
    public var line: TruckLine? {
        switch route {
        case .utcRoute: TruckLine.both().first { $0.id == .washington }
        case .federalRoute: TruckLine.both().first { $0.id == .interstate }
        default: nil
        }
    }
    public var links: [TruckGuide.Phrase] {
        switch route {
        case .utcRoute: [.waHelp]
        case .federalRoute: refusalQuestions ? [.federalHelp, .federalRefusal] : [.federalHelp]
        default: []
        }
    }
    public var agencyQuestion: TruckGuide.Phrase {
        switch route {
        case .utcRoute: .waFacts
        case .federalRoute: .billNumber
        default: .route
        }
    }

    private let amounts: [Figure]
    public var hasAmounts: Bool { !amounts.isEmpty }
    public private(set) var disclosed = false
    public var figures: [Figure] { disclosed ? amounts : [] }
    public private(set) var checked: Set<Key> = []

    init(
        report: ReleaseReport, updates: Set<ReleaseContactKind>, status: MoveIssueUpdatedState,
        broker: Bool, wholeTrip: MoveRoute, mover: Bool
    ) {
        route =
            !mover
            ? .confirmRoute
            : wholeTrip == .washington
                ? .utcRoute
                : wholeTrip == .interstate ? .federalRoute : .confirmRoute
        let notice = DeliveryNotice(kind: report.kind, updates: updates, state: status)
        let correction = notice.hasCorrection
        let arrived = notice.releaseReported
        let closed = status == .resolved
        let refusal = notice.refusal
        parties = broker && !correction ? .broker : .desk

        var reminders: [Key] = []
        if correction {
            reminders.append(.reviewChanges)
        } else if arrived {
            reminders.append(.checkPieces)
        } else if !closed {
            let observation: Key =
                switch report.kind {
                case .late: .late
                case .noReply: .noReply
                case .deliveryRefused: .noDelivery
                case .locationRefused: .noLocation
                case .bothRefused: .noBoth
                default: .noDetail
                }
            reminders.append(observation)
            if updates.contains(.refusal) && !report.kind.refusal { reminders.append(.checkUpdates) }
            if updates.contains(.location) { reminders.append(.locationUpdate) }
        }
        if closed { reminders.append(.checkClosed) }
        if status == .submitted { reminders.append(.checkFiled) }
        if updates.contains(.agency) && !correction { reminders.append(.priorCall) }
        notes = reminders

        if route == .federalRoute && refusal {
            papers = [.estimate, .bill, .proof, .afterPayment, .demand, .attempts]
        } else if route == .confirmRoute {
            papers = [.contract, .items, .attempts, .proof]
        } else {
            papers = [.contract, .estimate, .bill, .items, .attempts, .proof]
        }

        var figures: [Figure] = []
        if !correction && !arrived && !closed {
            func add(_ label: Key, _ value: Money?) {
                if let value, MoveMoney.isValid(value) {
                    figures.append(.init(label: label, cents: value.amountCents))
                }
            }
            let request: Key =
                switch report.basis {
                case .invoice: .invoice
                case .dueNow: .atTime
                case .extra: .extra
                default: .request
                }
            add(request, report.demanded)
            add(.offered, report.offered)
            add(.paid, report.paid)
        }
        amounts = figures
    }

    public mutating func showAmounts(_ show: Bool) { disclosed = hasAmounts && show }
    public mutating func mark(_ key: Key, _ have: Bool) {
        guard papers.contains(key) else { return }
        if have { checked.insert(key) } else { checked.remove(key) }
    }
    public mutating func clearPapers() { checked.removeAll() }
    public mutating func conceal() {
        clearPapers()
        showAmounts(false)
    }
}

/// One report at one revision. No CallKit, pasteboard, draft export or save action.
public struct AgencyCallSession: Identifiable, Sendable {
    public let id: UUID
    public var call: AgencyCall
    private let owner: UUID
    private let revision: ReleaseRevision
    private let route: RouteRevision
    private let direction: MoveRoute
    private let method: MovePlanSelectedMethod?

    public init?(_ id: UUID, in board: MoveBoard) {
        guard let entry = board.releases.first(where: { $0.id == id }) else { return nil }
        self.id = id
        owner = board.move.householdId
        revision = .init(entry, in: board)
        route = board.routeRevision
        direction = board.route
        method = board.plan?.method
        call = .init(
            report: entry.value.report,
            updates: Set(board.followups(for: id).map { $0.value.contact.kind }),
            status: board.issues[id]?.value.state ?? .open,
            broker: board.releaseOffer(entry)?.value.terms.role == .broker,
            wholeTrip: direction, mover: board.usesMover)
    }

    public func isCurrent(on board: MoveBoard) -> Bool {
        guard board.move.householdId == owner, board.routeRevision == route,
            board.route == direction, board.plan?.method == method,
            let current = board.releases.first(where: { $0.id == id })
        else { return false }
        return ReleaseRevision(current, in: board) == revision
    }
}
