import Foundation
import HomerContracts

/// A review follows one move and, optionally, one specific reported request.
/// Don't capture vendor text, addresses, names, free text, or the whole log.
/// Adding a server timestamp to an existing event must not cancel a review.
struct WeightBasis: Equatable, Sendable {
    private struct Evidence: Equatable, Sendable {
        let entry: UUID
        let value: MoveMeasurementRecorded
        init(_ row: MoveRecord<MoveMeasurementRecorded>) {
            entry = row.id
            value = row.value
        }
        var weight: Int? { WeightNumber.fromRecord(value.weightLb) }
    }
    let move: MoveProjection
    private let route: RouteRevision
    private let selected: UUID?
    private let method: MovePlanSelectedMethod?
    private let phase: UUID?
    private let journal: [UUID]
    let request: UUID?
    private let price: Money?
    private let terms: UUID?
    private let hasTerms: Bool
    private let offer: Evidence?
    private let reported: Evidence?

    init?(_ board: MoveBoard, request: UUID?) {
        move = board.move
        route = board.routeRevision
        selected = board.plan?.offerId
        method = board.plan?.method
        phase = board.phases.last?.id
        journal = board.journal.map(\.id)
        self.request = request
        let charge = request.flatMap { id in board.charges.first { $0.id == id && $0.value.kind == .extraRequested } }
        guard request == nil || charge != nil else { return nil }
        price = charge?.value.amount
        let id = charge?.value.offerId
        terms = id
        let original = id.flatMap { id in board.offers.first { $0.id == id && $0.value.kind != .proposed } }
        hasTerms = original != nil
        offer = original.flatMap { board.measurements[$0.id] }.map(Evidence.init)
        reported = charge.flatMap { board.measurements[$0.id] }.map(Evidence.init)
    }
    var sources: [WeightField: Int] {
        var result: [WeightField: Int] = [:]
        result[.bill] = reported?.weight
        result[.offer] = offer?.weight
        return result
    }
    var noPounds: Bool {
        [offer, reported].compactMap { $0 }.contains { $0.weight == nil }
    }
    func matches(_ board: MoveBoard?, owner: UUID?) -> Bool {
        guard let board, owner == move.householdId else { return false }
        return self == WeightBasis(board, request: request)
    }
}

/// A restricted capability for one already reviewed note. Retrying the same
/// review uses the same event ID, even after deletion or through another tap.
public struct WeightNote: Sendable {
    private let basis: WeightBasis
    private let command: UUID
    public let detail: String
    public var moveID: UUID { basis.move.id }
    public var householdID: UUID { basis.move.householdId }
    init(_ basis: WeightBasis, command: UUID, detail: String) {
        self.basis = basis
        self.command = command
        self.detail = detail
    }
    public func event(in board: MoveBoard, context: CommandContext) throws -> EventEnvelope {
        guard basis.matches(board, owner: householdID), !detail.isEmpty, detail.count <= 500 else {
            throw WeightProblem(.stale)
        }
        return try board.record(.journal(.paperwork, detail, capture: nil), context: context.retrying(command))
    }
}
