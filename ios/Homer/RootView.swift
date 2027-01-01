import CloudKit
import Foundation
import HomerContracts
import HomerDomain
import SwiftUI

/// The app's entry screen. On first launch, `AppEnvironment.bootstrap()` creates a household
/// silently; once that's done, this shows "Where are you moving?" until a move exists, then the
/// "Move home" screen for it (docs/briefs/phase-1a-household-log-and-sync.md). Works fully
/// offline: everything here reads and writes the local store, never blocking on sync.
struct RootView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    @State private var hasBootstrapped = false
    @State private var choosingMove = false
    @State private var startingHelp: TruckGuideStart?
    @State private var startingCheck: QuickMoverStart?
    @State private var startingSearch: HelpStart?
    #if HOMER_REHEARSAL
    @State private var preferredMove = ""
    #else
    @AppStorage("homer.open-move.v1") private var preferredMove = ""
    #endif

    private var current: MoveProjection? {
        let moves = environment.moves.filter { $0.householdId == environment.household?.id }
        return moves.first { $0.id.uuidString == preferredMove } ?? moves.first
    }

    private var reminderHousehold: UUID? {
        hasBootstrapped && environment.householdLookupStatus == .idle ? environment.household?.id : nil
    }

    private func selectMove(_ id: UUID) {
        preferredMove = id.uuidString
        choosingMove = false
    }

    @State private var isShowingStartFreshConfirmation = false

    var body: some View {
        NavigationStack {
            Group {
                if showStartFreshConfirmationScreenshot {
                    // docs/briefs/testflight-document-sync-and-household-setup.md: lands directly
                    // on the confirmation dialog, bypassing the real bootstrap flow entirely - the
                    // same reason every other `--homer-screenshot-*` flag below does (no UI
                    // automation in this environment to tap "Start fresh on this device" by hand,
                    // and a real discovery resolves too fast in the simulator to stay "looking").
                    startFreshConfirmationScreenshotView
                } else if !hasBootstrapped || environment.householdLookupStatus != .idle {
                    // docs/briefs/testflight-document-sync-and-household-setup.md: `hasBootstrapped`
                    // alone used to gate this - once the first `bootstrap()` call returned,
                    // `bootstrappingView` (and so the "multiple households found" chooser) could
                    // never show again, even though `householdLookupStatus` is documented to
                    // persist beyond that call on purpose (`AppEnvironment.
                    // refreshHouseholdLookupStatus`'s own doc comment) specifically so a later
                    // state change - discovery finding another household while this one is still
                    // local-only-unconfirmed (`recheckHouseholdDiscoveryIfLocalOnly`, called on
                    // every foreground) - actually reaches the screen instead of being computed
                    // and then silently dropped.
                    bootstrappingView
                } else if showOnboardingScreenshot {
                    WhereAreYouMovingView(householdID: environment.household?.id) { _ in }
                } else if showRoomsScreenshot, let move = environment.moves.first {
                    RoomsListView(homeId: move.originHomeId, moveId: move.id)
                } else if showCapturesScreenshot, let move = environment.moves.first,
                    let room = try? environment.store.rooms(homeId: move.originHomeId).first
                {
                    RoomCaptureGridView(room: room, moveId: move.id)
                } else if showInventoryReviewScreenshot, let move = environment.moves.first,
                    let room = try? environment.store.rooms(homeId: move.originHomeId).first,
                    let proposal = environment.currentInventoryProposal(roomId: room.id)
                {
                    InventoryReviewView(proposal: proposal, room: room, moveId: move.id)
                } else if showRoomTotalScreenshot, let move = environment.moves.first,
                    let room = try? environment.store.rooms(homeId: move.originHomeId).first
                {
                    RoomCaptureGridView(room: room, moveId: move.id)
                } else if showCompareQuotesScreenshot, let move = environment.moves.first {
                    QuoteComparisonView(moveId: move.id)
                } else if let walkthroughScreenshotStepCount, let move = environment.moves.first,
                    let room = try? environment.store.rooms(homeId: move.originHomeId).first
                {
                    // Core 1 (docs/briefs/core-1-guided-walkthrough.md W2): lands directly on the
                    // walkthrough screen, pre-playing `FakeWalkthroughStepper`'s scripted session
                    // up to the requested step - there is no real camera in the simulator, and no
                    // UI automation here to tap "Walk through this room" by hand either.
                    WalkthroughView(room: room, moveId: move.id, debugScriptedStepCount: walkthroughScreenshotStepCount)
                } else if let move = current {
                    MoveHomeView(move: move, chooseMove: { choosingMove = true }, selectMove: selectMove)
                        .id(move.id)
                } else {
                    WhereAreYouMovingView(householdID: environment.household?.id, onMoveCreated: selectMove)
                        .id(environment.household?.id)
                }
            }
        }
        .id(current?.id)
        .openSheet(isPresented: Binding(
            get: { reminderHousehold != nil && environment.showReminderOverview },
            set: { environment.showReminderOverview = $0 }
        )) { PhoneReminderOverview() }
        .onChange(of: reminderHousehold) { _, new in
            environment.reminders.monitor(new)
        }
        .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged).receive(on: RunLoop.main)) { _ in
            environment.accountChanged()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            if reminderHousehold != nil { environment.reminders.refresh() }
        }
        .task { await environment.observeOnlineTools() }
        .openCover(item: $startingCheck) { MoverCheckDoor(spanish: $0.spanish) }
        .openCover(item: $startingHelp) { PublicHelpSheet(spanish: $0.spanish) }
        .openCover(item: $startingSearch) { MovingHelpSheet(start: $0) }
        .openSheet(isPresented: $choosingMove) {
            if let current { MoveLibrary(current: current.id, select: selectMove) }
        }
        .onChange(of: current?.id) { old, _ in
            guard let old, !environment.moves.contains(where: { $0.id == old }) else { return }
            choosingMove = false
            if preferredMove == old.uuidString { preferredMove = "" }
        }
        .onChange(of: environment.household?.id) { old, new in
            if old != nil && old != new {
                choosingMove = false
                preferredMove = ""
                environment.removalNotice = nil
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let notice = environment.removalNotice {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Move erased on this device").font(.headline)
                        Text(notice == .clearingFiles
                            ? "Some encrypted files are awaiting cleanup. Sound Move will retry when you open it. Other devices update with sync."
                            : "Other devices update when sync succeeds. Separate copies stay where you saved them.")
                            .font(.footnote)
                    }
                    Spacer(minLength: 0)
                    Button("OK") { environment.removalNotice = nil }
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("move.erase.dismiss")
                }
                .padding().background(.regularMaterial)
            }
        }
        .tint(HomerTheme.accent)
        .task {
            environment.refreshInbox()
            await environment.bootstrap()
            #if DEBUG
            await DebugLaunchSupport.applyIfRequested(environment: environment)
            #endif
            hasBootstrapped = true
            #if DEBUG
            if MoverCheckDemo.current != nil { startingCheck = QuickMoverStart(spanish: MoverCheckDemo.spanish) }
            #endif
            await resumeAuthorizedDocumentAnalysis()
        }
        // Check for pending items without importing. Foregrounding
        // also requests sync and resumes eligible analysis of saved
        // originals with separate permission.
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                if reminderHousehold != nil { environment.reminders.refresh() }
                environment.refreshInbox()
                environment.triggerSync()
                Task { await resumeAuthorizedDocumentAnalysis() }
                // The start-fresh confirmation's own promise: "if a household from another
                // device appears later, we'll ask which one to keep using" (docs/briefs/
                // testflight-document-sync-and-household-setup.md) - a no-op once the household
                // isn't local-only-unconfirmed any more.
                Task { await environment.recheckHouseholdDiscoveryIfLocalOnly() }
            }
        }
    }

    private static var openingLabel: LocalizedStringKey {
        #if DEBUG
        // Seeded runs read a sample PDF and photos here, which takes seconds.
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--homer-seed-") }) { return "Preparing sample data…" }
        #endif
        return "Opening your move…"
    }

    /// Only previously authorized document work can resume automatically.
    private func resumeAuthorizedDocumentAnalysis() async {
        guard environment.householdLookupStatus == .idle, environment.household != nil else { return }
        await environment.resumePendingProcessing()
    }

    @ViewBuilder
    private var bootstrappingView: some View {
        switch environment.householdLookupStatus {
        case .idle:
            // Usually gone before anyone sees it. It still has a name and the
            // app's own paper, so a slow start never looks like a crash.
            VStack(spacing: HomerTheme.Space.inset) {
                Text("Sound Move").font(HomerTheme.display)
                ProgressView(Self.openingLabel).foregroundStyle(HomerTheme.secondaryInk)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .homerScreen()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("startup.opening")
        case .looking, .restoring:
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    HomerEyebrow(title: "Sound Move")
                    if environment.householdLookupStatus == .looking {
                        ProgressView("Looking for your household in iCloud…")
                        Text("You can start locally. Your new household won’t sync to iCloud until you choose. Online tools and sharing are separate.")
                        Button("Start fresh on this device") {
                            isShowingStartFreshConfirmation = true
                        }
                        .buttonStyle(HomerPrimaryButtonStyle())
                        .accessibilityIdentifier("startup.local")
                    } else {
                        ProgressView("Restoring your selected household…")
                        Text("Waiting for your existing records. Keep any new notes or receipts separately for now.")
                    }
                    PublicHelpButton(present: { startingHelp = $0 })
                    QuickMoverButtons(present: { startingCheck = $0 })
                    MovingHelpButton(present: { startingSearch = $0 })
                    PaperGuide()
                    OnlineToolsLink()
                }.homerContent()
            }
            .homerScreen()
            .confirmationDialog(
                "Start fresh on this device?",
                isPresented: $isShowingStartFreshConfirmation,
                titleVisibility: .visible
            ) {
                Button("Start fresh") {
                    Task {
                        await environment.startFreshOnThisDevice()
                        // A previous discovery may ignore cancellation indefinitely.
                        // The local choice must finish this screen independently.
                        hasBootstrapped = true
                        await resumeAuthorizedDocumentAnalysis()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This creates a separate household on this device. If another appears in iCloud, we’ll ask which to keep using. Keep your own copies of evidence.")
            }
        case .failed:
            StartupUnavailable {
                environment.refreshInbox()
                await environment.bootstrap()
                hasBootstrapped = true
                return environment.householdLookupStatus != .failed
            }
        case .finishingSwitch:
            StartupUnavailable(finishingSwitch: true) { await environment.finishHouseholdSwitch() }
        case .restoreFailed(let id):
            StartupUnavailable(restoring: true) {
                environment.retryRestore(id)
                return environment.householdLookupStatus != .restoreFailed(id)
            }
        case .multipleHouseholdsFound(let ids):
            HouseholdChooserView(householdIds: ids)
        }
    }

    /// DEBUG-only screenshot harness (docs/briefs/phase-1c-capture-and-encrypted-blobs.md
    /// "Screenshots... go in your report"): launched together with `--homer-seed-demo-capture`
    /// (which seeds a move, a room and a capture), these land directly on the rooms list or a
    /// room's capture grid instead of the normal "Move home" root - there is no UI automation in
    /// this environment to tap through the real navigation to reach them. Always `false` in a
    /// release build, and in a debug build unless the flag is actually passed, so this never
    /// affects a real launch.
    private var startFreshConfirmationScreenshotView: some View {
        VStack(spacing: 16) {
            ProgressView("Looking for your household in iCloud\u{2026}")
            Button("Start fresh on this device") {}
                .font(.footnote)
        }
        .confirmationDialog(
            "Start fresh on this device?",
            isPresented: .constant(true),
            titleVisibility: .visible,
        ) {
            Button("Start fresh") {}
        } message: {
            Text("This creates a separate household on this device. If a household from another device appears later, we'll ask which one to keep using.")
        }
    }

    private var showStartFreshConfirmationScreenshot: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-screenshot-start-fresh-confirm")
        #else
        false
        #endif
    }

    private var showOnboardingScreenshot: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-screenshot-onboarding")
        #else
        false
        #endif
    }

    private var showRoomsScreenshot: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-screenshot-rooms")
        #else
        false
        #endif
    }

    private var showCapturesScreenshot: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-screenshot-captures")
        #else
        false
        #endif
    }

    /// docs/briefs/phase-1c-inventory-review.md "A simulator run with --homer-fake-gateway.
    /// Screenshots of the review screen and the room total go in your report" - paired with
    /// `--homer-seed-demo-inventory-review` (`DebugLaunchSupport`), which leaves the proposal
    /// `.pending` so the review screen's confirm/edit/merge/reject actions are all visible.
    private var showInventoryReviewScreenshot: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-screenshot-inventory-review")
        #else
        false
        #endif
    }

    /// The room total screenshot: `--homer-seed-demo-inventory-review` run together with this
    /// flag also confirms every eligible candidate, so `RoomCaptureGridView`'s own "Estimated
    /// belongings" card actually has something to show.
    private var showRoomTotalScreenshot: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-screenshot-room-total")
        #else
        false
        #endif
    }

    /// Phase 2a (docs/briefs/phase-2a-compare-quotes.md): no UI automation in this environment to
    /// tap "Compare quotes" open from move home by hand - lands directly on the comparison screen
    /// for whatever `--homer-seed-demo-compare-quotes` seeded (`DebugLaunchSupport`).
    private var showCompareQuotesScreenshot: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--homer-screenshot-compare-quotes")
        #else
        false
        #endif
    }

    /// Core 1 (docs/briefs/core-1-guided-walkthrough.md W2 "DEBUG: a fake stepper that plays a
    /// scripted session... so the lead can screenshot every state"): each flag lands on the
    /// walkthrough screen after a different number of `FakeWalkthroughStepper.defaultScript`
    /// steps have already played -
    /// - `--homer-screenshot-walkthrough-start`: just opened, no proposals yet (coverage line
    ///   absent, item-chip row empty).
    /// - `--homer-screenshot-walkthrough-items`: step 1 - the first item chips and a `partial`
    ///   coverage line.
    /// - `--homer-screenshot-walkthrough-guidance`: step 2 - the guidance card (zoom prompt) and
    ///   the question card, both visible at once.
    /// - `--homer-screenshot-walkthrough-refined`: step 3 - a `refines` has landed (the box
    ///   count tightens) and a new item appears; coverage reads `mostly_covered`.
    /// - `--homer-screenshot-walkthrough-complete`: step 4 - an inferred item ("Homer's
    ///   estimate"), coverage `complete`, ready for "Finish room".
    /// Needs `--homer-fake-gateway` (for sample walkthrough results) and
    /// `--homer-seed-demo-capture` (for a move *and a room* to walk through - unlike
    /// `--homer-seed-demo-move` alone, which seeds the move but no room) alongside whichever one
    /// of these is passed.
    private var walkthroughScreenshotStepCount: Int? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--homer-screenshot-walkthrough-start") { return 0 }
        if arguments.contains("--homer-screenshot-walkthrough-items") { return 1 }
        if arguments.contains("--homer-screenshot-walkthrough-guidance") { return 2 }
        if arguments.contains("--homer-screenshot-walkthrough-refined") { return 3 }
        if arguments.contains("--homer-screenshot-walkthrough-complete") { return 4 }
        return nil
        #else
        return nil
        #endif
    }
}

#Preview {
    if let environment = try? AppEnvironment() { RootView().environment(environment) }
}
