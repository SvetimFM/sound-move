import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// A fresh instance per full-screen worksheet. Ignore late preview and
/// share completions if the presentation or live household changes.
@MainActor @Observable
final class LossPresentation {
    struct Packet: Identifiable {
        let id = UUID()
        let approved: LossCopy
        let data: Data
    }
    struct Job: Identifiable {
        let id = UUID()
        let approved: LossCopy
    }
    let work: MoveWorkspace?
    let move: UUID?
    var flow: LossSession
    var issue: LossProblem?
    var ready: Bool
    var packet: Packet?
    var request: Job?
    var paper: ClaimPaper?
    var activity: HelperShare?
    var revision = 0

    init(work: MoveWorkspace?, spanish: Bool, report: UUID?) {
        self.work = work
        move = work?.board.move.id
        ready = work == nil
        var practice = false
        #if DEBUG
        let flags = ProcessInfo.processInfo.arguments
        practice = flags.contains("--homer-fake-sync") && flags.contains { $0.hasPrefix("--homer-seed-seattle-") }
        #endif
        flow = LossSession(in: work?.board, spanish: spanish, preferred: report, practice: practice)
    }
    var owner: UUID? { work?.app.household?.id }
    var words: LossWords { flow.words }
    var open: Bool { flow.step != .stale && owner == flow.letter.householdID }
    var pending: Bool { flow.pending || flow.dirtyLine }
    var language: Locale { Locale(identifier: flow.letter.spanish ? "es_MX" : "en_US") }

    func observe() async {
        guard let work, let move else { return }
        let watch = owner
        do {
            for try await board in work.app.store.observeHelperBoard(id: move, household: watch) {
                if Task.isCancelled { return }
                update(board)
                if !open { return }
            }
        } catch {
            if !Task.isCancelled { update(nil) }
        }
    }
    private func update(_ board: MoveBoard?) {
        flow.observe(board, owner: owner)
        ready = true
        if !open {
            paper = nil
            packet = nil
            request = nil
            activity = nil
            issue = nil
        }
    }
    func live() -> MoveBoard? {
        guard let work, let move else { return nil }
        let board = try? work.app.store.helperBoard(id: move, household: owner)
        update(board)
        return board
    }
    func show(_ problem: LossProblem) {
        issue = problem
        revision += 1
    }
    func transition(_ operation: (inout LossSession) throws(LossProblem) -> Void) {
        guard open, ready else { return }
        issue = nil
        do {
            try operation(&flow)
            revision += 1
        } catch { show(error) }
    }
    func changeLanguage() {
        let active = live()
        transition { session throws(LossProblem) in try session.language(in: active) }
    }
    func advance() {
        let active = live()
        transition { session throws(LossProblem) in try session.advance(in: active) }
    }
    func text(_ key: LossWords.Key) -> Binding<String> {
        Binding(
            get: { self.flow.value(key) },
            set: { raw in
                self.flow.write(key, raw)
                self.issue = nil
            })
    }
    func check(_ key: LossWords.Key) -> Binding<Bool> {
        Binding(
            get: { self.flow.checked(key) },
            set: { value in
                self.flow.confirm(key, value)
                self.issue = nil
                self.request = nil
                self.packet = nil
            })
    }
    func selection(_ pick: LossSelection) throws(LossProblem) {
        guard live() != nil, open else { throw .init(.stale) }
        try flow.select(pick)
        issue = nil
    }
    func approved() throws(LossProblem) -> LossCopy {
        let active = live()
        guard ready, open else { throw .init(.stale) }
        return try flow.approved(in: active, owner: owner)
    }
    func shareText() {
        guard request == nil, activity == nil else { return }
        do {
            let copy = try approved()
            activity = HelperShare(payload: .text(copy.text))
        } catch { show(error) }
    }
    func prepare() {
        guard request == nil, packet == nil, activity == nil else { return }
        do {
            issue = nil
            request = Job(approved: try approved())
        } catch { show(error) }
    }
    func build(_ job: Job) async {
        guard request?.id == job.id else { return }
        defer { if request?.id == job.id { request = nil } }
        do {
            guard try approved() == job.approved else { throw LossProblem(.stale) }
            let bytes: Data
            if let work {
                bytes = try await LossPacket.prepare(
                    job.approved, captures: work.app.captureBlobStore, documents: work.app.documentBlobStore)
            } else {
                bytes = try await LossPacket.letter(job.approved)
            }
            try Task.checkCancellation()
            guard request?.id == job.id, try approved() == job.approved else { return }
            packet = Packet(approved: job.approved, data: bytes)
        } catch {
            if !Task.isCancelled, request?.id == job.id { show(Self.failure(error)) }
        }
    }
    func recheck(_ expected: Packet) async throws {
        guard packet?.id == expected.id, try approved() == expected.approved else { throw LossProblem(.stale) }
        if let work {
            try await LossPacket.verify(
                expected.approved, captures: work.app.captureBlobStore, documents: work.app.documentBlobStore)
        }
        try Task.checkCancellation()
        guard packet?.id == expected.id, try approved() == expected.approved else { throw LossProblem(.stale) }
    }
    static func failure(_ error: any Error) -> LossProblem {
        if let problem = error as? LossProblem { return problem }
        if let reason = error as? ClaimReviewError {
            switch reason {
            case .stale: return .init(.stale)
            case .tooLong: return .init(.tooBig)
            case .privateContent: return .init(.proofBlocked)
            default: return .init(.proofFailure)
            }
        }
        return .init(.noPacket)
    }
}
