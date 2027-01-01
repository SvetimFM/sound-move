import Foundation
import GRDB
import HomerContracts
import HomerDomain

/// Keep the authority to review the proposal local. Changing online
/// settings invalidates the review even if the prior state is restored.
public struct ReviewedPackingPlan: Sendable, Identifiable {
    public var id: UUID { request.id }
    public let request: PackingRequest
    public let suggestion: PackingSuggestion
    public let generatedAt: Date
    public let practice: Bool
    let revision: UUID

    public func matches(_ board: MoveBoard, settings: OnlineSettings?) -> Bool {
        guard let settings, settings.revision == revision, !settings.paused,
            settings.householdID == request.householdID
        else { return false }
        return request.matches(board)
    }

    func requireCurrent(on board: MoveBoard, db: Database) throws {
        let state = try OnlineState.fetch(db)
        let receipt = DeterministicID.derive(from: id, index: 0)
        guard !state.paused, state.revision == revision, request.matches(board),
            let entry = try EventRow.fetchOne(db, key: receipt.uuidString),
            entry.householdId == request.householdID.uuidString, entry.streamId == request.moveID.uuidString
        else { throw OnlineAccessError.changed }
    }
}

extension HouseholdStore {
    /// Read the authoritative inventory and permission in the same writer
    /// that stores usage. Validate the whole result before creating any
    /// event. Explicit cancellation and insertion failures roll it back.
    private func acceptPacking<Value>(
        id: UUID, household: UUID, move: UUID, task: String, attempts: [GatewayAttempt],
        permit: OnlinePermit, context: CommandContext, review: (MoveBoard, OnlineStamp) throws -> Value
    ) throws -> Value {
        try Task.checkCancellation()
        return try withBoxWrite(moveID: move, householdID: household) { board, db in
            let stamp = try OnlineState.check(permit.purpose, household: household, move: move, lookup: nil, db: db) {
                board
            }
            try permit.requireCurrent(stamp)
            let result = try review(board, stamp)
            let entry = try DocumentCommands.recordTaskRun(
                householdId: household, moveId: move, documentId: nil,
                task: task, runId: id, attempts: attempts, context: context)
            guard entry.id == DeterministicID.derive(from: id, index: 0),
                try !Self.streamHasTombstone(streamId: move, db: db),
                try EventRow.fetchOne(db, key: entry.id.uuidString) == nil
            else { throw OnlineAccessError.changed }
            try Task.checkCancellation()
            try Self.appendOne(entry, db: db)
            guard let stored = try EventRow.fetchOne(db, key: entry.id.uuidString),
                stored.householdId == household.uuidString,
                stored.streamId == move.uuidString
            else { throw OnlineAccessError.changed }
            try Task.checkCancellation()
            return result
        }
    }

    public func finishAdvice(
        _ response: PackingGuidanceResponse, request: PackingAdviceRequest, using permit: OnlinePermit,
        context: CommandContext
    ) throws -> PackingAdvice {
        try permit.requireGuidance(.init(request))
        return try acceptPacking(
            id: request.id, household: request.householdID, move: request.moveID,
            task: "packing_guidance", attempts: response.attempts, permit: permit, context: context
        ) { board, _ in
            try PackingAdvice(request: request, response: response, on: board, generatedAt: context.occurredAt)
        }
    }

    public func finishPackingPlan(
        _ response: PlanPackingResponse, request: PackingRequest, using permit: OnlinePermit,
        context: CommandContext
    ) throws -> ReviewedPackingPlan {
        try permit.requirePacking(request)
        return try acceptPacking(
            id: request.id, household: request.householdID, move: request.moveID, task: "plan_packing",
            attempts: response.attempts, permit: permit, context: context
        ) { board, stamp in
            let suggestion = try PackingSuggestion(
                response: response, request: request, board: board, runID: request.id)
            return ReviewedPackingPlan(
                request: request, suggestion: suggestion, generatedAt: context.occurredAt,
                practice: response.attempts.last?.adapter == "fake", revision: stamp.revision)
        }
    }
}
