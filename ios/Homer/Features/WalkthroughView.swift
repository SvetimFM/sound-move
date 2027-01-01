import HomerData
import HomerDomain
import SwiftUI

/// Keep camera access, the local review and a manual list mutually exclusive.
/// No camera object exists until the preflight choices have been checked.
struct WalkthroughView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let room: RoomProjection
    let moveId: UUID
    let debugScriptedStepCount: Int?

    @State private var run: WalkthroughRun?
    @State private var review: GuidedReview?
    @State private var offered: WalkthroughRoom?
    @State private var manual: MoveWorkspace?
    @State private var checked = false
    @State private var request: WalkthroughRoom.Sharing?
    @State private var issue: String?
    @State private var transfer: UUID?
    @State private var leaving = false

    init(room: RoomProjection, moveId: UUID, debugScriptedStepCount: Int? = nil) {
        self.room = room
        self.moveId = moveId
        self.debugScriptedStepCount = debugScriptedStepCount
    }

    var body: some View {
        Group {
            if let manual {
                RoomListView(work: manual, initialRoom: room.name)
            } else if let run {
                LiveRoomView(
                    run: run, practice: debugScriptedStepCount != nil, playing: request != nil,
                    back: leave, manual: writeList)
            } else if let offered {
                GuidedStartView(
                    basis: offered, practice: debugScriptedStepCount != nil, busy: request != nil, problem: issue
                ) {
                    issue = nil
                    request = $0
                }
            } else if !checked || review != nil || leaving {
                ProgressView(review == nil ? "Checking this room…" : "Opening review…")
            } else {
                unavailable
            }
        }
        .task { prepare() }
        .task(id: request) {
            guard let request, let offered else { return }
            await start(offered, sharing: request)
        }
        .task(id: run.map { ObjectIdentifier($0) }) {
            guard let run else { return }
            await observe(run)
        }
        .onChange(of: run?.phase) { _, phase in
            if phase == .ready { transfer = UUID() }
        }
        .task(id: transfer) {
            if transfer != nil, let run { await finish(run) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && review == nil && manual == nil { leave() }
        }
        .onDisappear { run?.close() }
        .onChange(of: environment.onlineAvailable) { _, available in
            guard !available, review == nil, manual == nil else { return }
            run?.withdrawAccess()
            if run == nil {
                request = nil
                offered = nil
                issue = OnlineAccessError.paused.localizedDescription
            }
        }
        .openSheet(
            isPresented: Binding(
                get: { review != nil },
                set: {
                    if !$0 {
                        review = nil
                        leaving = true
                    }
                }),
            onDismiss: { dismiss() }
        ) {
            // The page still reads its review while it closes, after the review has been cleared.
            if let last = review {
                GuidedRoomReview(review: Binding(get: { review ?? last }, set: { if review != nil { review = $0 } }))
            }
        }
    }

    private var unavailable: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                Text("Walkthrough unavailable").font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                Text(verbatim: issue ?? "Check the room and online settings. Nothing was saved.")
                Button("Type or paste a list", action: writeList).buttonStyle(HomerPrimaryButtonStyle())
                Button("Back to room", action: leave).frame(maxWidth: .infinity, minHeight: 44)
            }.homerContent()
        }.homerScreen()
    }

    private func leave() {
        leaving = true
        transfer = nil
        request = nil
        run?.close()
        dismiss()
    }

    private func writeList() {
        guard !leaving, manual == nil else { return }
        run?.close()
        run = nil
        transfer = nil
        request = nil
        do {
            guard let board = try environment.store.moveBoard(id: moveId),
                board.move.householdId == room.householdId, board.rooms.contains(room)
            else { throw GuidedIssue.changed }
            manual = MoveWorkspace(environment, board)
        } catch {
            offered = nil
            issue = "This room changed. Return to your move and reopen the room."
        }
    }

    private func prepare() {
        guard !leaving, !checked, run == nil, review == nil else { return }
        do {
            offered = try environment.store.walkthroughRoom(room, moveID: moveId)
            #if DEBUG
            if debugScriptedStepCount != nil
                && ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--homer-screenshot-walkthrough-") }
                )
            {
                request = .init()
            }
            #endif
        } catch { offered = nil }
        checked = true
    }

    private func observe(_ current: WalkthroughRun) async {
        do {
            for try await valid in environment.store.observeWalkthrough(current.basis) {
                guard !leaving, !Task.isCancelled, run === current else { return }
                if !valid { throw GuidedIssue.changed }
            }
        } catch {
            guard !leaving, !Task.isCancelled, run === current, review == nil else { return }
            current.close()
            run = nil
            transfer = nil
            request = nil
            issue = GuidedIssue.changed.localizedDescription
        }
    }

    private func start(_ basis: WalkthroughRoom, sharing: WalkthroughRoom.Sharing) async {
        defer { request = nil }
        do {
            let opening = try await environment.store.openWalkthrough(
                basis, sharing: sharing, files: environment.captureBlobStore)
            try Task.checkCancellation()
            guard !leaving, offered == basis, run == nil, request == sharing else { return }
            let stepper = try environment.walkthroughStepper(opening.permit)
            #if DEBUG
            if let count = debugScriptedStepCount {
                guard stepper is FakeWalkthroughStepper else { throw OnlineAccessError.purpose }
                let local = WalkthroughRun(opening: opening, stepper: WalkthroughLens.practiceStepper())
                run = local
                offered = nil
                await WalkthroughLens.play(count, on: local)
                return
            }
            #else
            guard debugScriptedStepCount == nil else { throw OnlineAccessError.purpose }
            #endif
            run = WalkthroughRun(opening: opening, stepper: stepper)
            offered = nil
        } catch is CancellationError { return } catch {
            if error as? GuidedIssue == .measurement {
                issue = GuidedIssue.measurement.localizedDescription
            } else {
                offered = nil
                issue = (error as? OnlineAccessError)?.localizedDescription ?? GuidedIssue.changed.localizedDescription
            }
        }
    }

    private func finish(_ current: WalkthroughRun) async {
        defer { transfer = nil }
        do {
            let proposal = try await current.takeReview(store: environment.store)
            try Task.checkCancellation()
            guard !leaving, run === current else { return }
            review = proposal
            run = nil
        } catch {
            guard !leaving, !Task.isCancelled, run === current else { return }
            current.close()
            run = nil
            issue =
                (error as? GuidedIssue)?.localizedDescription
                ?? "Couldn’t open a review. No suggestions were saved. Return to the room to try again."
        }
    }
}
