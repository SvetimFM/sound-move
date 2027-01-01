import Foundation
import GRDB
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

private func reply(
    _ reason: String = "Separate handles", task: String = "packing_guidance",
    outcome: GatewayAttemptOutcome = .valid, model: String = "scripted"
) -> PackingGuidanceResponse {
    .init(
        output: .init(actions: [
            .guidanceMaterialsAction(
                .init(
                    type: "materials", name: "Paper sheets",
                    quantity: .init(lowCount: 4, highCount: 8, confidence: 0.6, method: "model_estimate"),
                    reason: reason))
        ]), verification: .init(spans: [], arithmetic: [], dates: []),
        attempts: [
            .init(
                task: task, taskVersion: "2", adapter: "fake", model: model, inputTokens: 0, outputTokens: 0,
                costMicroUsd: 0, latencyMs: 0, outcome: outcome)
        ])
}

private struct Kitchen {
    let h: SeattleTestMove
    let board: MoveBoard
    let item: ItemProjection
    let initial: OnlineSettings
    var store: HouseholdStore { h.store }
    init() throws { try self.init(HouseholdStore()) }
    init(_ db: HouseholdStore) throws {
        h = try SeattleTestMove(db)
        try h.add("Mugs\nBooks")
        board = try h.board
        item = try #require(board.items.first(where: { $0.label == "Mugs" }))
        initial = try db.onlineSettings()
    }
    func request(_ role: PackingGuidanceInputWhoPacks = .household) throws -> PackingAdviceRequest {
        try .init(board, item: item, role: role)
    }
    func boxes() throws -> PackingRequest { try .init(board, role: .household) }
    func permit(_ purpose: OnlinePurpose) throws -> OnlinePermit {
        try store.authorizeOnline(purpose, householdID: h.householdID, moveID: h.moveID)
    }
    var runs: [TaskRunRecorded] {
        get throws {
            try store.pendingEnvelopes().compactMap {
                if case .taskRunRecorded(let run) = $0.event { return run }
                return nil
            }
        }
    }
    func change() throws {
        let note = try ItemCommands.correctItem(
            householdId: h.householdID, itemId: item.id, field: .disassemblyNotes,
            value: "Check the handle", previousValue: nil, context: h.command())
        try store.append([note])
    }
    func regrant() throws -> OnlineSettings {
        let held = try store.setOnlinePaused(true, from: initial)
        return try store.setOnlinePaused(false, from: held)
    }
}

@Suite struct PackingActivityTests {
    @Test func onlyOneValidatedMoveReceiptAndNoCardsOrItemIdentifiers() throws {
        let k = try Kitchen()
        let request = try k.request()
        let b = try k.boxes()
        let allowed = try k.permit(.guidance(request))
        let earlier = try k.store.pendingEnvelopes().map(\.id)
        for wrong in [
            reply("Send payment now"), reply(task: "plan_packing"), reply(outcome: .inconsistent),
            reply(model: "info@example.org"),
        ] {
            #expect(throws: PackingPlanError.invalid) {
                try k.store.finishAdvice(wrong, request: request, using: allowed, context: k.h.command())
            }
        }
        let second = try k.request()
        #expect(throws: OnlineAccessError.purpose) {
            try k.store.finishAdvice(reply(), request: second, using: allowed, context: k.h.command())
        }
        #expect(throws: OnlineAccessError.purpose) {
            try k.store.finishPackingPlan(b.demoResponse(), request: b, using: allowed, context: k.h.command())
        }
        #expect(try k.store.pendingEnvelopes().map(\.id) == earlier)
        let context = k.h.command()
        let result = try k.store.finishAdvice(reply(), request: request, using: allowed, context: context)
        #expect(result.id == request.id && result.generatedAt == context.occurredAt && result.practice)
        let delta = try k.store.pendingEnvelopes().filter { !earlier.contains($0.id) }
        #expect(delta.count == 1 && delta.first?.streamId == k.h.moveID)
        let record = try #require(try k.runs.first)
        #expect(record.task == "packing_guidance" && record.runId == request.id && record.documentId == nil)
        let wire = String(decoding: try HomerJSON.encoder.encode(delta), as: UTF8.self).lowercased()
        for field in [
            "mugs", "paper sheets", "handles", k.item.id.uuidString.lowercased(), k.h.roomID.uuidString.lowercased(),
        ] {
            #expect(!wire.contains(field))
        }
        #expect(throws: OnlineAccessError.changed) { try allowed.check() }
        #expect(throws: OnlineAccessError.changed) { try k.permit(.guidance(request)) }
        #expect(throws: OnlineAccessError.changed) {
            try k.store.finishAdvice(reply(), request: request, using: allowed, context: k.h.command())
        }
        #expect(try k.runs.count == 1)
        let fresh = try k.h.board
        #expect(fresh.items == k.board.items && fresh.boxes.isEmpty && fresh.observations.isEmpty)
        try k.store.removeMove(k.store.reviewMoveRemoval(k.h.moveID, in: k.h.householdID), context: k.h.command())
        #expect(try k.runs.isEmpty)
        #expect(throws: (any Error).self) { try k.permit(.guidance(second)) }
    }

    @Test func aFailedWriterCannotReturnAResultOrConsumeTheReceipt() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = root.appendingPathComponent("activity.sqlite").path
        let k = try Kitchen(HouseholdStore(path: path))
        let request = try k.request()
        let permit = try k.permit(.guidance(request))
        let prior = try k.store.pendingEnvelopes().map(\.id)
        let peer = try DatabaseQueue(path: path)
        try peer.write { db in
            try db.execute(
                sql: "CREATE TRIGGER deny_usage AFTER INSERT ON events BEGIN SELECT RAISE(ABORT,'fixture'); END")
        }
        #expect(throws: DatabaseError.self) {
            try k.store.finishAdvice(reply(), request: request, using: permit, context: k.h.command())
        }
        #expect(try k.store.pendingEnvelopes().map(\.id) == prior)
        try peer.write { db in try db.execute(sql: "DROP TRIGGER deny_usage") }
        try permit.check()
        _ = try k.store.finishAdvice(reply(), request: request, using: permit, context: k.h.command())
        #expect(try k.runs.count == 1)
    }

    @Test func planRequiresOwnReplyAliasesAndReviewedLabelsBeforeSaving() throws {
        let k = try Kitchen()
        let b = try k.boxes()
        let other = try k.boxes()
        let p = try k.permit(.plan(b))
        #expect(throws: PackingPlanError.invalid) {
            try k.store.finishPackingPlan(other.demoResponse(), request: b, using: p, context: k.h.command())
        }
        #expect(try k.runs.isEmpty)
        let review = try k.store.finishPackingPlan(b.demoResponse(), request: b, using: p, context: k.h.command())
        #expect(review.matches(k.board, settings: k.initial) && review.practice)
        let plan = review.suggestion.plan
        let labels = BoxLabelPlan(k.board)
        #expect(!plan.cartons.isEmpty)
        #expect(throws: (any Error).self) {
            try k.store.saveBoxPlan(plan, labels: labels, reviewed: true, context: k.h.command())
        }
        #expect(throws: (any Error).self) {
            try k.store.saveBoxPlan(plan, labels: labels, approval: review, reviewed: false, context: k.h.command())
        }
        let p2 = try k.permit(.plan(other))
        let alternative = try k.store.finishPackingPlan(
            other.demoResponse(), request: other, using: p2, context: k.h.command())
        #expect(throws: (any Error).self) {
            try k.store.saveBoxPlan(plan, labels: labels, approval: alternative, reviewed: true, context: k.h.command())
        }
        #expect(try k.h.board.boxes.isEmpty)
        try k.store.saveBoxPlan(plan, labels: labels, approval: review, reviewed: true, context: k.h.command())
        let board = try k.h.board
        #expect(board.boxes.count == plan.cartons.count && board.boxes.allSatisfy { $0.custodyByPoint.isEmpty })
        #expect(board.items == k.board.items && !review.matches(board, settings: k.initial))
        #expect(try k.runs.map(\.task) == ["plan_packing", "plan_packing"])
        #expect(throws: (any Error).self) {
            try k.store.saveBoxPlan(plan, labels: labels, approval: review, reviewed: true, context: k.h.command())
        }
    }

    @Test(arguments: [true, false]) func stalePlansFailInsideTheSave(_ pause: Bool) throws {
        let k = try Kitchen()
        let b = try k.boxes()
        let a = try k.request()
        let permit = try k.permit(.guidance(a))
        let review = try k.store.finishPackingPlan(
            b.demoResponse(), request: b, using: k.permit(.plan(b)), context: k.h.command())
        if pause { _ = try k.regrant() } else { try k.change() }
        let board = try k.h.board
        let settings = try k.store.onlineSettings()
        #expect(!review.matches(board, settings: settings))
        #expect(throws: (any Error).self) {
            try k.store.finishAdvice(reply(), request: a, using: permit, context: k.h.command())
        }
        #expect(throws: OnlineAccessError.changed) {
            try k.store.saveBoxPlan(
                review.suggestion.plan, labels: BoxLabelPlan(k.board), approval: review,
                reviewed: true, context: k.h.command())
        }
        #expect(try k.runs.count == 1)
        #expect(try k.h.board.boxes.isEmpty)
    }
}

@MainActor @Suite struct PackingSessionTests {
    @Test func aSecondWindowWinsEvenIfTheFirstReplyComesLast() async throws {
        let k = try Kitchen()
        let session = PackingSession()
        let first = try k.request()
        let next = try k.request()
        #expect(session.current(item: k.item, board: k.board, settings: k.initial) == nil)
        #expect(session.materials(board: k.board, settings: k.initial).isEmpty)
        do {
            _ = try await session.ask(first, store: k.store, settings: k.initial, context: k.h.command) {
                previous, outgoing in
                #expect(outgoing.value == first.value)
                let good = try await session.ask(next, store: k.store, settings: k.initial, context: k.h.command) {
                    permit, input in
                    try permit.requireGuidance(input)
                    #expect(throws: CancellationError.self) { try previous.check() }
                    session.cancel(first.id)
                    try permit.check()
                    return reply("For the rims")
                }
                #expect(good.id == next.id)
                return reply("Outdated suggestion")
            }
            Issue.record("Older window accepted a reply")
        } catch is CancellationError {}
        let answer = try #require(session.current(item: k.item, board: k.board, settings: k.initial))
        #expect(answer.id == next.id && answer.actions == reply("For the rims").output.actions)
        let supplies = session.materials(board: k.board, settings: k.initial)
        #expect(supplies == answer.actions)
        #expect(try k.runs.map(\.runId) == [next.id])
        let retry = try k.request()
        _ = try await session.ask(retry, store: k.store, settings: k.initial, context: k.h.command) { _, _ in reply() }
        #expect(session.materials(board: k.board, settings: k.initial) == reply().output.actions)
        let mover = try k.request(.mover)
        _ = try await session.ask(mover, store: k.store, settings: k.initial, context: k.h.command) { _, _ in reply() }
        #expect(session.materials(board: k.board, settings: k.initial).isEmpty)
        #expect(session.current(item: k.item, board: k.board, settings: k.initial)?.request.value.whoPacks == .mover)
        #expect(try k.runs.count == 3)
        session.forget(itemID: k.item.id)
        #expect(session.current(item: k.item, board: k.board, settings: k.initial) == nil)
    }

    @Test func closingDuringAuthAndCancellationDuringServiceDoNotSaveOrReplay() async throws {
        let k = try Kitchen()
        let session = PackingSession()
        let request = try k.request()
        let plan = try k.boxes()
        do {
            _ = try await session.ask(request, store: k.store, settings: k.initial, context: k.h.command) {
                permission, _ in
                session.cancel(request.id)
                #expect(throws: CancellationError.self) { try permission.check() }
                return reply()
            }
            Issue.record("Closed window returned a result")
        } catch is CancellationError {}
        do {
            _ = try await session.plan(plan, store: k.store, settings: k.initial, context: k.h.command) {
                permission, request in
                session.inventoryChanged(nil, moveID: k.h.moveID)
                #expect(throws: CancellationError.self) { try permission.requirePacking(request) }
                return request.demoResponse()
            }
            Issue.record("Removed move returned a plan")
        } catch is CancellationError {}
        let job = Task { @MainActor in
            try await session.ask(k.request(), store: k.store, settings: k.initial, context: k.h.command) { _, _ in
                withUnsafeCurrentTask { $0?.cancel() }
                return reply()
            }
        }
        do {
            _ = try await job.value
            Issue.record("Cancelled job returned a result")
        } catch is CancellationError {}
        #expect(try k.runs.isEmpty)
        #expect(session.current(item: k.item, board: k.board, settings: k.initial) == nil)
    }

    @Test func editsAndPausingRemoveCachedHelpAndRegrantNeedsAnotherReview() async throws {
        let k = try Kitchen()
        let session = PackingSession()
        func read(_ board: MoveBoard, _ settings: OnlineSettings?) -> PackingAdvice? {
            session.current(item: k.item, board: board, settings: settings)
        }
        let saved = try await session.ask(k.request(), store: k.store, settings: k.initial, context: k.h.command) {
            _, _ in reply()
        }
        #expect(read(k.board, k.initial)?.id == saved.id && read(k.board, nil) == nil)
        let current = try k.regrant()
        #expect(read(k.board, current) == nil)
        #expect(session.materials(board: k.board, settings: current).isEmpty)
        session.accessChanged(current)
        #expect(read(k.board, k.initial) == nil)
        do {
            _ = try await session.ask(k.request(), store: k.store, settings: k.initial, context: k.h.command) { _, _ in
                Issue.record("Consent from a prior revision")
                return reply()
            }
            Issue.record("Review with stale consent succeeded")
        } catch OnlineAccessError.changed {}
        _ = try await session.ask(k.request(), store: k.store, settings: current, context: k.h.command) { _, _ in
            reply()
        }
        #expect(read(k.board, current) != nil)
        try k.change()
        let edited = try k.h.board
        #expect(read(edited, current) == nil)
        #expect(session.materials(board: edited, settings: current).isEmpty)
        session.inventoryChanged(edited, moveID: k.h.moveID)
        #expect(read(k.board, current) == nil)
        #expect(try k.runs.count == 2)
    }

    @Test func wipingTheHouseholdWhileWaitingBlocksAcceptance() async throws {
        let k = try Kitchen()
        let session = PackingSession()
        let a = try k.request()
        do {
            _ = try await session.ask(a, store: k.store, settings: k.initial, context: k.h.command) { permit, _ in
                try k.store.wipeLocalHouseholdCompletely(
                    householdId: k.h.householdID, captureBlobStore: makeTestBlobStore(),
                    documentBlobStore: makeTestDocumentBlobStore(), keyStore: InMemoryHouseholdKeyStore())
                #expect(throws: (any Error).self) { try permit.check() }
                return reply()
            }
            Issue.record("Wiped move accepted a reply")
        } catch OnlineAccessError.changed {}
        #expect(session.materials(board: k.board, settings: k.initial).isEmpty)
        #expect(try k.runs.isEmpty)
        #expect(try k.store.onlineSettings().householdID == nil)
    }
}
