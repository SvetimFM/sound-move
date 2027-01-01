import Foundation
import HomerContracts
import HomerDomain
import Observation

/// One app session, shared across windows. Requests to read a previous
/// answer never execute the service closure. A fresh tap always does.
@MainActor @Observable public final class PackingSession {
    private enum Subject: Hashable {
        case item(UUID)
        case plan(UUID)
    }
    private enum Work {
        case advice(PackingAdviceRequest)
        case plan(PackingRequest)
        var id: UUID {
            switch self {
            case .advice(let request): request.id
            case .plan(let request): request.id
            }
        }
        var subject: Subject {
            switch self {
            case .advice(let request): .item(request.line.id)
            case .plan(let request): .plan(request.moveID)
            }
        }
        var move: UUID {
            switch self {
            case .advice(let request): request.moveID
            case .plan(let request): request.moveID
            }
        }
        var owner: UUID {
            switch self {
            case .advice(let request): request.householdID
            case .plan(let request): request.householdID
            }
        }
        var purpose: OnlinePurpose {
            switch self {
            case .advice(let r): .guidance(r)
            case .plan(let r): .plan(r)
            }
        }
        func matches(_ board: MoveBoard) -> Bool {
            switch self {
            case .advice(let r): r.matches(board)
            case .plan(let r): r.matches(board)
            }
        }
    }
    private struct Pending {
        let work: Work
        let revision: UUID
        let permit: OnlinePermit
    }
    private struct Entry {
        let result: PackingAdvice
        let revision: UUID
    }
    private var saved: [UUID: Entry] = [:]
    @ObservationIgnored private var pending: [Subject: Pending] = [:]

    public init() {}

    public func current(item: ItemProjection, board: MoveBoard, settings: OnlineSettings?) -> PackingAdvice? {
        guard let settings, !settings.paused, settings.householdID == board.move.householdId,
            let entry = saved[item.id], entry.revision == settings.revision,
            entry.result.request.line.item == item, entry.result.request.matches(board)
        else { return nil }
        return entry.result
    }

    /// Only current item-level suggestions for the household's part may
    /// contribute to supplies. Each inventory id has at most one result.
    public func materials(board: MoveBoard, settings: OnlineSettings?) -> [GuidanceCard] {
        guard !saved.isEmpty else { return [] }
        return saved.values.compactMap { entry in
            let request = entry.result.request
            guard request.value.whoPacks == .household else { return nil as PackingAdvice? }
            return current(item: request.line.item, board: board, settings: settings)
        }.sorted {
            ($0.request.line.item.label, $0.request.line.id.uuidString) < (
                $1.request.line.item.label, $1.request.line.id.uuidString
            )
        }.flatMap { advice in
            advice.actions.filter { if case .guidanceMaterialsAction = $0 { true } else { false } }
        }
    }

    public func reset() {
        retain { _ in false }
        saved.removeAll()
    }
    public func forget(itemID: UUID) {
        pending.removeValue(forKey: .item(itemID))?.permit.cancel()
        saved.removeValue(forKey: itemID)
    }
    private func retain(_ predicate: (Pending) -> Bool) {
        pending = pending.filter { _, request in
            if predicate(request) { return true }
            request.permit.cancel()
            return false
        }
    }
    public func cancel(_ requestID: UUID) {
        retain { $0.work.id != requestID }
    }

    public func accessChanged(_ settings: OnlineSettings?) {
        guard let settings, !settings.paused, let owner = settings.householdID else {
            reset()
            return
        }
        retain { $0.revision == settings.revision && $0.work.owner == owner }
        let keep = saved.filter {
            $0.value.revision == settings.revision && $0.value.result.request.householdID == owner
        }
        if keep.count != saved.count { saved = keep }
    }

    public func inventoryChanged(_ board: MoveBoard?, moveID: UUID) {
        func keep(_ work: Work) -> Bool {
            work.move != moveID || board.map(work.matches) == true
        }
        retain { keep($0.work) }
        let fresh = saved.filter { keep(.advice($0.value.result.request)) }
        if fresh.count != saved.count { saved = fresh }
    }

    private func open(_ work: Work, store: HouseholdStore, settings: OnlineSettings) throws -> OnlinePermit {
        try Task.checkCancellation()
        guard pending[work.subject]?.work.id != work.id else { throw OnlineAccessError.changed }
        let permit = try store.authorizeOnline(work.purpose, householdID: work.owner, moveID: work.move)
        guard permit.permits(settings, household: work.owner) else { throw OnlineAccessError.changed }
        pending.updateValue(Pending(work: work, revision: settings.revision, permit: permit), forKey: work.subject)?
            .permit.cancel()
        return permit
    }
    private func requireOpen(_ work: Work) throws {
        try Task.checkCancellation()
        guard pending[work.subject]?.work.id == work.id else { throw CancellationError() }
    }

    public func ask(
        _ request: PackingAdviceRequest, store: HouseholdStore, settings: OnlineSettings,
        context: () -> CommandContext,
        send: @MainActor (OnlinePermit, PreparedPackingGuidanceInput) async throws -> PackingGuidanceResponse
    ) async throws -> PackingAdvice {
        let work = Work.advice(request)
        let permit = try open(work, store: store, settings: settings)
        defer { cancel(request.id) }
        let input = PreparedPackingGuidanceInput(request)
        try permit.requireGuidance(input)
        let response = try await send(permit, input)
        try requireOpen(work)
        let advice = try store.finishAdvice(response, request: request, using: permit, context: context())
        saved[request.line.id] = Entry(result: advice, revision: settings.revision)
        return advice
    }

    public func plan(
        _ request: PackingRequest, store: HouseholdStore, settings: OnlineSettings,
        context: () -> CommandContext,
        send: @MainActor (OnlinePermit, PackingRequest) async throws -> PlanPackingResponse
    ) async throws -> ReviewedPackingPlan {
        let work = Work.plan(request)
        let permit = try open(work, store: store, settings: settings)
        defer { cancel(request.id) }
        try permit.requirePacking(request)
        let response = try await send(permit, request)
        try requireOpen(work)
        return try store.finishPackingPlan(response, request: request, using: permit, context: context())
    }
}
