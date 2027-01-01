import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

struct MoveHomeView: View {
    @Environment(AppEnvironment.self) private var environment
    let move: MoveProjection
    var chooseMove: (() -> Void)? = nil
    var selectMove: ((UUID) -> Void)? = nil

    @State private var work: MoveWorkspace?
    @State private var helpReceipt: (id: UUID, words: WeightWords)?
    @State private var loadFailed = false
    @State private var inventory: MovePrompt.InventoryStart?
    @State private var showing: CompanyAlert?
    @State private var opened: MoveRowLink.Page?

    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-packing-guidance"),
            let fragileItem = try? environment.store.items(homeId: move.originHomeId).first(where: \.fragile)
        {
            PackingGuidanceSheet(item: fragileItem, moveId: move.id)
        } else if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-box-manifest") {
            // Phase 2d-2 (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2): the same
            // "land directly on a sub-screen" pattern "make everything fit" uses above - combine
            // with `--homer-seed-demo-boxes`.
            BoxManifestView(homeId: move.originHomeId, moveId: move.id)
        } else if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-box-label"),
            let boxId = try? environment.store.boxes(homeId: move.originHomeId).first?.id
        {
            BoxDetailView(boxId: boxId, homeId: move.originHomeId, moveID: move.id)
        } else if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-crew-briefing") {
            CrewBriefingView(moveId: move.id)
        } else {
            normalBody
        }
        #else
        normalBody
        #endif
    }

    private var normalBody: some View {
        Group {
            if let work, work.board.move.id == move.id {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-make-everything-fit") {
                    MakeEverythingFitView(work: work)
                } else if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-packing-timeline") {
                    PackingTimelineView(work: work)
                } else if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-packing-materials") {
                    PackingMaterialsChecklistView(work: work)
                } else if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-quotes-section") {
                    ScrollView { QuoteLibrary(work: work).homerContent() }.homerScreen()
                } else if let target = MoveDestination.allCases.first(where: {
                    // RootView takes "--homer-screenshot-rooms" for the older room list.
                    ProcessInfo.processInfo.arguments.contains("--homer-screenshot-\($0.rawValue)")
                        || ProcessInfo.processInfo.arguments.contains("--homer-page=\($0.rawValue)")
                }) {
                    MovePage(work: work, section: target)
                } else { home(work) }
                #else
                home(work)
                #endif
            } else if loadFailed {
                ContentUnavailableView {
                    Label("Couldn’t open your move", systemImage: "tray")
                } actions: {
                    Button("Try again") { loadFailed = false }
                    PublicHelpButton()
                    MovingHelpButton()
                }
            } else { VStack { ProgressView("Opening your move…"); PublicHelpButton() } }
        }
        .task(id: move.id.uuidString + (loadFailed ? "-failed" : "")) {
            guard !loadFailed else { return }
            do {
                guard let board = try environment.store.moveBoard(id: move.id) else { throw MoveInputError.reference }
                if work?.board.move.id != board.move.id { work = MoveWorkspace(environment, board, selectMove: selectMove) } else { try work?.refresh() }
                await work?.observe()
            } catch { loadFailed = true }
        }
        .task {
            await environment.refreshSyncStatus()
            environment.refreshInbox()
        }
    }

    private func home(_ work: MoveWorkspace) -> some View {
        let board = work.board
        let now = Date()
        let next = board.nextStep(today: .civil(now))
        let prompts = board.prompts(now: now, primary: next)
        return ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                    HomerEyebrow(title: board.stage.label + (board.plan.map { " · " + $0.method.label } ?? ""))
                    Text("\(board.origin?.address.shortLabel ?? "Origin") → \(board.destination?.address.shortLabel ?? "Destination")")
                        .font(HomerTheme.display).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if let summary = OpeningDays.summary(pickup: board.pickup, delivery: board.delivery) {
                        Label(summary, systemImage: "calendar")
                            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }
                }
                PublicHelpButton(work: work)
                if let receipt = helpReceipt, board.journal.contains(where: { $0.id == receipt.id }) {
                    WeightHistoryLink(work: work, words: receipt.words)
                }
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        HomerSectionHeading(title: next.title, detail: next.detail)
                        if let charge = board.firstRequest {
                            RequestReceipt(work: work, charge: charge)
                        } else if let start = next.inventory {
                            Button { inventory = start } label: {
                                switch start {
                                case .list: Label("Bring in a list", systemImage: "list.bullet.clipboard")
                                case .addRoom: Label("Add a room", systemImage: "plus")
                                case .picks: Label("Choose pieces", systemImage: "chair")
                                case .photos: Label("Open room", systemImage: "camera")
                                }
                            }
                            .buttonStyle(HomerPrimaryButtonStyle())
                            .accessibilityIdentifier("move.next")
                        } else {
                            Button { opened = .init(destination: next.destination, incident: next.incident) } label: {
                                if let label = next.incident?.deliveryLabel(on: board) {
                                    Label("Open " + label.lowercased(), systemImage: next.destination.symbol)
                                } else {
                                    Label(next.destination.label, systemImage: next.destination.symbol)
                                }
                            }
                            .buttonStyle(HomerPrimaryButtonStyle())
                            .accessibilityIdentifier("move.next")
                        }
                    }
                    .padding(HomerTheme.Space.inset)
                    .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
                    CrewLink(work: work, resume: true, gap: HomerTheme.Space.section)
                }
                if !prompts.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HomerEyebrow(title: "Needs your attention")
                        ForEach(prompts) { prompt in
                            if let alert = prompt.companyAlert {
                                CompanyAlertButton(work: work, alert: alert, showing: $showing, heading: prompt.title)
                            } else {
                                MoveRowLink(work: work, destination: prompt.destination, title: prompt.title,
                                            detail: prompt.detail, incident: prompt.incident, open: { opened = $0 })
                                    .accessibilityIdentifier(prompt.incident == nil ? "move.reminder" : "move.incident")
                            }
                        }
                    }
                }
                SharedFileButton(work: work)
                if environment.localOnlyHouseholdID == board.move.householdId {
                    LocalOnlyHouseholdNoticeView(household: board.move.householdId)
                }
                if board.showSpaceShortcut {
                    MoveHomeFitSection(work: work)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HomerSectionHeading(title: board.stage == .closed ? "Your household" : "Your move")
                    ForEach(board.destinations) { destination in
                        Divider()
                        MoveRowLink(work: work, destination: destination,
                                    title: destination == .transport && board.reservations.isEmpty ? "Do it yourself or use containers" : nil,
                                    detail: board.summary(for: destination))
                            .accessibilityIdentifier("move.\(destination.rawValue)")
                    }
                }
                VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                    SyncStatusBadge(status: environment.syncStatus, blockedFiles: environment.uploadProblems.count)
                    if board.includesAnyFile(in: environment.uploadProblems) {
                        OfflineFilesLink(work: work)
                    }
                    OnlineToolsLink()
                }
            }
            .homerContent()
        }
        .homerScreen()
        .navigationTitle("Sound Move")
        .navigationBarTitleDisplayMode(.inline)
        .moveAlert(work)
        // Keep the page when work on it finishes the step that opened it.
        .navigationDestination(item: $opened) { MovePage(work: work, section: $0.destination, incident: $0.incident) }
        // Keep the host when review commits rows and changes the next action.
        .openSheet(item: $showing) { CompanyEvidenceSheet(work: work, alert: $0) }
        .openSheet(item: $inventory) { step in
            switch step {
            case .list: RoomListView(work: work, initialRoom: "")
            case .addRoom: NewRoomEditor(work: work, initial: true)
            case .picks(let room): RoomQuickPicks(work: work, room: room)
            case .photos(let room):
                NavigationStack {
                    RoomCaptureGridView(room: room, moveId: work.board.move.id, moveOpen: work.board.stage != .closed)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { inventory = nil }.accessibilityIdentifier("move.finish-room")
                            }
                        }
                }
            }
        }
        .toolbar {
            if let chooseMove {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: chooseMove) { Label("Your moves", systemImage: "house.and.flag") }
                        .accessibilityIdentifier("move.choose")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                MovingHelpButton(work: work, receipt: { id, words in helpReceipt = (id, words) })
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { MovePage(work: work, section: .money) } label: {
                    Label("Unexpected charge", systemImage: "receipt")
                }.accessibilityLabel("Unexpected charge")
            }
        }
    }
}

private struct RequestReceipt: View {
    let work: MoveWorkspace
    let charge: Charge
    @State private var drafting: ItemizationRequest?

    var body: some View {
        Text(charge.occurredAt, format: .dateTime.month().day().year().hour().minute().timeZone())
            .font(.subheadline).accessibilityIdentifier("request.time")
        Button("Draft itemization request") { drafting = work.itemization(charge) }
            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("move.next")
            .openSheet(item: $drafting) { ItemizationSheet(work: work, source: $0) }
        MoveRowLink(work: work, destination: .money, title: "Check the receipt or log a payment")
    }
}
