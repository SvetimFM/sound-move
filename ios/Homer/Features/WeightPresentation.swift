import HomerData
import HomerDomain
import SwiftUI

/// The public worksheet has no workspace and never retrieves a private
/// move. Recheck the active household just before either handoff.
@MainActor @Observable
final class WeightPresentation {
    let work: MoveWorkspace?
    let move: UUID?
    var session: WeightSession
    var ready: Bool
    var issue: WeightProblem?
    var focusChange = 0
    var focusField: WeightField?
    var activity: HelperShare?
    var savedID: UUID?
    var practice = false

    init(work: MoveWorkspace?, spanish: Bool, request: UUID?) {
        self.work = work
        move = work?.board.move.id
        session = WeightSession(in: work?.board, request: request, spanish: spanish)
        ready = work == nil
        #if DEBUG
        let flags = ProcessInfo.processInfo.arguments
        practice =
            work != nil && flags.contains("--homer-fake-sync")
            && flags.contains { $0.hasPrefix("--homer-seed-seattle-") }
        #endif
    }
    var owner: UUID? { work?.app.household?.id }
    var open: Bool { session.step != .stale && (session.step == .saved || owner == session.owner) }
    var w: WeightWords { session.words }

    func observe() async {
        guard let work, let move else { return }
        do {
            for try await board in work.app.store.observeHelperBoard(id: move, household: owner) {
                guard !Task.isCancelled else { return }
                session.observe(board, owner: owner)
                ready = true
                if !open || session.step == .saved {
                    activity = nil
                    issue = nil
                    return
                }
            }
        } catch {
            if !Task.isCancelled {
                ready = true
                stop()
            }
        }
    }
    private func live() -> MoveBoard? {
        guard let work, let move else { return nil }
        let check = try? work.app.store.helperBoard(id: move, household: owner)
        session.observe(check, owner: owner)
        if !open {
            activity = nil
            issue = nil
        }
        return check
    }
    func stop() {
        activity = nil
        issue = nil
        session.close()
    }
    func suspend() {
        activity = nil
        issue = nil
        session.suspend()
    }
    private func display(_ problem: WeightProblem? = nil, field: WeightField? = nil) {
        issue = problem
        focusField = problem?.field ?? field
        focusChange += 1
    }
    func change(_ field: WeightField? = nil, _ action: (inout WeightSession) throws(WeightProblem) -> Void) {
        guard open, ready else { return }
        do {
            try action(&session)
            display(field: field)
        } catch { display(error) }
    }
    func language() {
        let prior = issue
        session.setLanguage()
        display(prior)
    }
    func entry(_ field: WeightField) -> Binding<String> {
        Binding(
            get: { self.session.values[field] ?? "" },
            set: { text in
                self.issue = nil
                self.session.write(field, text)
            })
    }
    func paste(_ items: [String], ticket: WeightTicket, revision: UUID) {
        guard session.revision == revision, session.step == .readings else { return }
        do {
            try session.read(items, for: ticket, revision: revision)
            display()
        } catch { display(error) }
    }
    func keepReadings() {
        let field = session.target?.fields.first { session.chosen.contains($0) }
        change(field) { session throws(WeightProblem) in try session.apply() }
    }
    func share() {
        guard activity == nil, open, ready else { return }
        let board = live()
        do {
            let text = try session.question(in: board, owner: owner)
            activity = HelperShare(payload: .text(text))
            session.approve(false)
        } catch { display(error) }
    }
    func save() {
        guard let work, open, ready, session.step == .note else { return }
        let board = live()
        do {
            let note = try session.note(in: board, owner: owner)
            savedID = try work.app.store.saveWeightNote(note, context: work.app.context())
            session.saved()
            display()
            work.app.triggerSync()
            // The write already committed. The workspace also observes the log.
            // A refresh failure must never invite another save.
            try? work.refresh()
        } catch let e as WeightProblem where e.reason == .stale {
            stop()
        } catch {
            session.approve(false)
            display(.init(.failed))
        }
    }
}
