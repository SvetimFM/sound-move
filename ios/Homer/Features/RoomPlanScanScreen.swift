import HomerData
import HomerDomain
import SwiftUI
import UIKit

#if canImport(RoomPlan)

/// Nothing persists until Save measurements. The inventory decision is
/// a separate sheet, presented by the room after this cover has closed.
struct RoomPlanScanScreen: View {
    let room: RoomProjection
    let moveID: UUID
    let onFinish: (InventoryProposal?) -> Void

    @Environment(AppEnvironment.self) private var app
    @Environment(\.scenePhase) private var activity
    @Environment(\.openURL) private var openURL
    @State private var flow = RoomScanFlow()
    @State private var foreground = false
    @State private var basis: WalkthroughRoom?
    @State private var saveIssue: String?
    @State private var discard: Discard?
    @AccessibilityFocusState private var heading: Bool

    @AccessibilityFocusState private var checking: Bool
    private enum Destination: Hashable { case choices, summary }
    private enum Discard { case leave, again }

    var body: some View {
        ZStack {
            if activity != .active || app.household?.id != room.householdId {
                Color.clear.homerScreen()
            } else if flow.phase == .scanning || flow.phase == .finishing {
                camera(for: flow.attempt)
                    .id(flow.attempt)
            } else {
                NavigationStack {
                    ScrollViewReader { reader in
                        ScrollView {
                            VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                                content(reader)
                            }
                            .homerContent()
                        }
                        .homerScreen()
                        .navigationTitle("Room scan")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            if flow.phase != .saving {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Close") {
                                        if flow.phase == .choosing && flow.survey?.lines.isEmpty == false {
                                            discard = .leave
                                        } else { leave() }
                                    }
                                    .accessibilityIdentifier("survey.close")
                                }
                            }
                            if let shown = flow.choices, !shown.ids.isEmpty {
                                ToolbarItem(placement: .primaryAction) {
                                    Button("Check (\(shown.ids.count))") {
                                        reader.scrollTo(Destination.summary, anchor: .top)
                                        checking = true
                                    }
                                    .accessibilityLabel("Check selected measurements, \(shown.ids.count) selected")
                                    .accessibilityHint("Go to the summary without saving anything.")
                                    .accessibilityIdentifier("survey.check")
                                }
                            }
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .task(id: flow.attempt) {
            guard let basis else { return }
            let token = flow.attempt
            await app.store.waitForCaptureEnd(basis)
            guard !Task.isCancelled, flow.attempt == token, flow.phase != .closed, flow.phase != .saving else { return }
            self.basis = nil
            discard = nil
            flow.changed()
        }
        .task(id: flow.phase) { await perform(flow.phase, for: flow.attempt) }
        .onChange(of: activity, initial: true) { _, phase in
            foreground = phase == .active
            switch phase {
            case .active: flow.becameActive()
            case .inactive: flow.resignActive()
            case .background:
                flow.background()
                discard = nil
                basis = nil
                saveIssue = nil
            @unknown default: flow.resignActive()
            }
        }
        .onChange(of: app.household?.id, initial: true) { _, id in
            if id != room.householdId { leave() }
        }
        .onChange(of: flow.phase) { _, _ in heading = true }
        .onDisappear { flow.close() }
        .alert("Discard this scan?", isPresented: Binding(
            get: { discard != nil }, set: { if !$0 { discard = nil } }
        ), presenting: discard) { action in
            Button(action == .again ? "Discard and rescan" : "Discard scan", role: .destructive) {
                if action == .again { start() } else { leave() }
            }
            Button("Keep checking", role: .cancel) {}
        } message: { _ in
            Text("These measurements haven’t been saved. Earlier scans will stay in the room.")
        }
    }

    @ViewBuilder private func content(_ reader: ScrollViewProxy) -> some View {
        switch flow.phase {
        case .ready:
            title("Measure furniture")
            Text("Use the camera and LiDAR to find large pieces in \(room.name). The scan works offline. Check small items and boxes by hand.")
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                instruction("viewfinder", "Show one area at a time. Keep the edges of each piece in view.")
                instruction("person.slash", "Keep people and private papers out of view.")
                instruction("checklist", "Pick measurements to save. You’ll confirm inventory items separately.")
            }.homerSurface()
            Text("Homer saves an encrypted summary of your choices. It can sync with your household. This scan saves no photos or 3D model. Sending measurements for online recognition is a separate choice.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            #if DEBUG && HOMER_REHEARSAL
            if RoomPlanDeviceSupport.practice {
                Text("Practice room · Sample measurements only. Camera off.").font(.headline)
            }
            Button("Start practice scan", action: start)
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("survey.start")
            #else
            Button("Start room scan", action: start)
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("survey.start")
            #endif
        case .requesting, .authorized:
            ProgressView("Checking camera access…")
        case .failed(let problem):
            title(problem.title)
            Text(problem.guidance)
            Text("Nothing saved from this attempt.").font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if problem == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { openURL(url) }.buttonStyle(.bordered)
            }
            if problem.canRetry {
                Button(problem == .denied ? "Check access again" : "Try again", action: start)
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("survey.retry")
            }
            Button("Back to room", action: leave).frame(minHeight: 44)
        case .changed:
            title("Check the room again")
            Text("The room may have changed or the app was interrupted. Check Earlier reviews before scanning again.")
            Button("Back to room", action: leave).buttonStyle(HomerPrimaryButtonStyle())
        case .choosing:
            if let survey = flow.survey, let shown = flow.choices {
                title(survey.lines.isEmpty ? "No belongings to save" : "What’s coming with you?")
                    .id(Destination.choices)
                RoomSurveySelection(flow: $flow, survey: survey, shown: shown, token: flow.attempt)
                if !survey.lines.isEmpty { selectedMeasurements(survey, reader) }
                if let saveIssue {
                    Text(saveIssue).foregroundStyle(HomerTheme.danger)
                }
                if !survey.lines.isEmpty {
                    Button("Save measurements (\(survey.selected.count))") {
                        saveIssue = nil
                        flow.requestSave(shown)
                    }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .disabled(survey.selected.isEmpty)
                    .accessibilityIdentifier("survey.save")
                    Text("Next, review the suggestions. Your inventory count stays the same until you confirm items.")
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
                Button("Scan again") {
                    if survey.lines.isEmpty { start() } else { discard = .again }
                }.frame(minHeight: 44).accessibilityIdentifier("survey.again")
            }
        case .saving:
            ProgressView("Saving your measurements…")
        case .closed, .scanning, .finishing:
            EmptyView()
        }
    }

    private func selectedMeasurements(_ survey: RoomSurvey, _ reader: ScrollViewProxy) -> some View {
        let lines = survey.selectedLines
        return VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            Divider()
            Text(lines.isEmpty ? "Choose at least one piece" : "What you’ll save")
                .font(HomerTheme.heading).accessibilityAddTraits(.isHeader).accessibilityFocused($checking)
            if !lines.isEmpty {
                let names = lines.map(survey.name(of:))
                if names.count <= 3 {
                    Text(verbatim: names.joined(separator: " · "))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("survey.chosen")
                } else {
                    DisclosureGroup {
                        ForEach(lines) { line in
                            Text(verbatim: survey.name(of: line)).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } label: {
                        Text("Selected pieces (\(names.count))").frame(minHeight: 44)
                    }.accessibilityIdentifier("survey.chosen")
                }
                Text(survey.includeLayout ? "Room measurements included" : "Room measurements left out")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(survey.includeLayout ? HomerTheme.ink : HomerTheme.secondaryInk)
            }
            Button("Back to choices") {
                reader.scrollTo(Destination.choices, anchor: .top)
                heading = true
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("survey.backToChoices")
        }
        .id(Destination.summary)
    }

    private func title(_ text: String) -> some View {
        Text(text).font(HomerTheme.display).accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
    }

    private func instruction(_ symbol: String, _ text: String) -> some View {
        Label { Text(text) } icon: {
            Image(systemName: symbol).foregroundStyle(HomerTheme.accent)
        }.fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func camera(for token: UUID) -> some View {
        VStack(spacing: 0) {
            if RoomPlanDeviceSupport.practice {
                #if DEBUG && HOMER_REHEARSAL
                ScrollView {
                    VStack(spacing: 16) {
                        Image(systemName: "chair.lounge").font(.largeTitle).accessibilityHidden(true)
                        Text("Practice room").font(HomerTheme.heading)
                        Text("Two chairs, a fridge and stairs. Camera off.")
                        Button("Practice an interruption") { flow.resignActive() }
                            .buttonStyle(.bordered).frame(minHeight: 44).accessibilityIdentifier("survey.interrupt")
                        Button("Practice a camera failure") {
                            flow.receive(.failure(.unavailable), for: token)
                        }
                        .buttonStyle(.bordered).frame(minHeight: 44).accessibilityIdentifier("survey.noCamera")
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .homerScreen()
                #endif
            } else {
                RoomPlanCaptureRepresentable(finishing: flow.phase == .finishing) { result in
                    guard activity == .active else { return }
                    flow.receive(result, for: token)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea(edges: .top)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) { cameraControls }
                VStack(spacing: 4) { cameraControls }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(HomerTheme.surface)
        }
    }

    @ViewBuilder private var cameraControls: some View {
        Button("Cancel scan", action: leave)
            .frame(minHeight: 44).fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier("survey.cancel")
        if flow.phase == .scanning {
            Button("Finish scan") { flow.finish() }
                .buttonStyle(.borderedProminent).controlSize(.large)
                .fixedSize(horizontal: true, vertical: false).accessibilityIdentifier("survey.finish")
        } else {
            ProgressView("Processing scan…").fixedSize(horizontal: false, vertical: true)
        }
    }

    private func start() {
        guard activity == .active, app.household?.id == room.householdId else { return }
        saveIssue = nil
        do {
            basis = try app.store.roomSurveyBasis(room, moveID: moveID)
            flow.begin()
        } catch { flow.changed() }
    }

    private func perform(_ step: RoomScanFlow.Phase, for token: UUID) async {
        guard !Task.isCancelled, flow.attempt == token, flow.phase == step else { return }
        switch step {
        case .requesting:
            let issue = await RoomPlanDeviceSupport.cameraPermission()
            guard !Task.isCancelled else { return }
            flow.permission(issue, for: token, active: foreground)
        case .finishing:
            #if DEBUG && HOMER_REHEARSAL
            if RoomPlanDeviceSupport.practice {
                flow.receive(.success(Self.practiceRoom), for: token)
                return
            }
            #endif
            do { try await Task.sleep(for: RoomScanFlow.processingLimit) } catch { return }
            flow.timeout(for: token)
        case .saving:
            guard let basis, let survey = flow.survey else { flow.changed(); return }
            do {
                let saved = try await app.scanRoomPlan(survey, in: basis)
                guard token == flow.attempt, !Task.isCancelled else { return }
                flow.close()
                onFinish(saved)
            } catch {
                guard token == flow.attempt, !Task.isCancelled else { return }
                if let issue = error as? GuidedIssue, issue == .changed {
                    flow.changed()
                } else {
                    switch error as? GuidedIssue {
                    case .missingKey, .keyConflict:
                        saveIssue = "Couldn’t unlock household files. Check sync, then try again."
                    default:
                        saveIssue = "Couldn’t save this scan. Check device storage and try again."
                    }
                    flow.saveFailed(for: token)
                    UIAccessibility.post(notification: .announcement, argument: saveIssue)
                }
            }
        default: break
        }
    }

    private func leave() {
        guard flow.phase != .closed else { return }
        flow.close()
        basis = nil
        onFinish(nil)
    }

    #if DEBUG && HOMER_REHEARSAL
    private static var practiceRoom: CapturedRoomMirror {
        .init(
            floor: .init(widthM: 2.5, lengthM: 3), surfaces: [.init(kind: .door, widthM: 0.9, heightM: 2.1)],
            objects: ["chair", "chair", "refrigerator", "stairs"].map {
                .init(category: $0, widthM: 0.6, lengthM: 0.7, heightM: $0 == "refrigerator" ? 1.8 : 1, confidence: .high)
            })
    }
    #endif
}
#endif
