import HomerContracts
import HomerData
import HomerDomain
import HomerGateway
import SwiftUI

/// Item advice and box plans share the same read-before-sending controls.
/// Only the final explicit button can create a pending task.
struct PackingSubmission: View {
    enum Next {
        case close
        case advice
        case local(UUID?)
        case boxes(ReviewedPackingPlan)
    }
    private struct Pending: Identifiable {
        let request: PackingPreview.Request
        let settings: OnlineSettings
        var id: UUID { request.id }
    }
    let app: AppEnvironment
    let board: MoveBoard
    let finish: (Next) -> Void

    @State private var preview: PackingPreview
    @State private var revision: UUID?
    @State private var pending: Pending?
    @State private var message: String?
    @State private var openRooms = Set<UUID>()
    @AccessibilityFocusState private var notice: Bool

    init(app: AppEnvironment, board: MoveBoard, scope: PackingPreview.Scope, finish: @escaping (Next) -> Void) {
        self.app = app
        self.board = board
        self.finish = finish
        _preview = State(initialValue: PackingPreview(board, scope: scope))
        _revision = State(initialValue: app.onlineSettings?.revision)
    }

    private var item: Bool { if case .item = preview.scope { true } else { false } }
    private var selection: UUID? {
        if case .boxes(let id) = preview.scope { return id }
        return nil
    }

    private var current: Bool {
        guard let settings = app.onlineSettings, settings.householdID == board.move.householdId,
            !settings.paused, settings.revision == revision
        else { return false }
        return preview.matches(board)
    }

    var body: some View {
        Form {
            if pending != nil && current {
                Section {
                    ProgressView(
                        AppEnvironment.usesSampleGateway
                            ? "Preparing a practice suggestion…" : "Waiting for suggestions…"
                    )
                    .accessibilityIdentifier("packing.waiting")
                    Text("Stopping prevents Homer from using a late reply. Details already sent can’t be recalled.")
                        .font(.footnote)
                    Button("Stop and return to review") {
                        stop()
                        refresh()
                    }
                    .accessibilityIdentifier("packing.stop")
                }
            } else if !app.onlineAvailable {
                Section {
                    OnlineToolsLink(
                        manual: item
                            ? "Return to the on-device steps at any time." : "Plan boxes on this device at any time.")
                }
            } else if !current {
                Section {
                    Text("The move or online settings changed. Check a fresh preview before sharing anything.")
                        .foregroundStyle(HomerTheme.warning).accessibilityFocused($notice)
                    Button("Review current details") { refresh() }
                }
            } else {
                choices
                previewRows
                if let message {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(HomerTheme.warning).accessibilityFocused($notice)
                    }
                }
                if let request = preview.request, let settings = app.onlineSettings {
                    confirmation(request, settings: settings)
                }
            }
            if pending == nil {
                Section {
                    if item {
                        Button("Return to on-device steps") { finish(.close) }
                    } else {
                        Button(selection == nil ? "Plan all rooms on this device" : "Plan this room on this device") {
                            finish(.local(selection))
                        }.accessibilityIdentifier("packing.local")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden).homerScreen()
        .navigationTitle(item ? "Review item details" : "Review box plan request")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    stop()
                    finish(.close)
                }.accessibilityIdentifier("packing.cancel")
            }
        }
        .task(id: pending?.id) { if let pending { await submit(pending) } }
        .onChange(of: current) { _, valid in
            if !valid {
                stop()
                revision = nil
                notice = true
            }
        }
        .onDisappear { stop() }
    }

    @ViewBuilder private var choices: some View {
        if !item {
            Section {
                Picker("Include", selection: Binding(get: { selection }, set: { room in reset(.boxes(room: room)) })) {
                    Text("All rooms").tag(UUID?.none)
                    ForEach(board.rooms) { room in Text(room.name).tag(Optional(room.id)) }
                }.accessibilityIdentifier("packing.scope")
                Text(
                    "Only loose moving items are eligible. Boxed pieces, items packed separately and items set aside stay out."
                )
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        }
        if !preview.checkFirst.isEmpty {
            Section("Check separately · left out") {
                PackingReminders(attention: PackingAttention(items: preview.checkFirst))
                DisclosureGroup("See \(preview.checkFirst.count) excluded lines") {
                    ForEach(preview.checkFirst) { piece in Text(piece.label) }
                }
            }
        }
        if !preview.eligible.isEmpty && board.stage == .planning {
            Section {
                if case .item(let piece) = preview.scope {
                    Text(piece.label).font(.headline)
                } else {
                    DetailPair(name: "Eligible inventory lines", value: String(preview.eligible.count))
                }
                ForEach(preview.roles, id: \.self) { role in
                    let selected = preview.role == role
                    Button {
                        choose(.responsibility(role))
                    } label: {
                        Label(role.packingTitle, systemImage: selected ? "checkmark.circle.fill" : "circle")
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("packing.role.\(role.rawValue)")
                }
            } header: {
                Text(item ? "Who will pack this item?" : "Who is packing?")
            } footer: {
                Text("Applies to this request only. Your saved arrangements stay the same.")
            }
        }
        if let issue = preview.problem, issue != .role {
            Section {
                Label(issue.localizedDescription, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.warning)
                if issue == .sizing {
                    ForEach(preview.sizing) { piece in Text(piece.label) }
                }
            }
        }
    }
    @ViewBuilder private var previewRows: some View {
        if let request = preview.request {
            Section {
                switch request {
                case .advice(let request):
                    DetailPair(name: "Room type", value: request.line.room.kind.displayName)
                    line(request.line)
                case .boxes(let request):
                    Text("Room names stay here. Each group gets a number and each line gets a temporary reference.")
                        .font(.subheadline)
                    ForEach(request.groups) { group in
                        DisclosureGroup(
                            isExpanded: Binding(
                                get: { openRooms.contains(group.id) },
                                set: { expanded in
                                    if expanded { openRooms.insert(group.id) } else { openRooms.remove(group.id) }
                                })
                        ) {
                            ForEach(group.lines) { entry in line(entry) }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group.room.name).font(.headline)
                                Text("\(group.alias) · \(group.room.kind.displayName) · \(group.lines.count) \(group.lines.count == 1 ? "line" : "lines")")
                                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                            }.fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                        }.accessibilityIdentifier("packing.room.\(group.id)")
                    }
                }
            } header: {
                Text("Details to share")
            } footer: {
                Text(
                    "Weight and volume are for the entire quantity shown. Inventory estimates include available confidence scores."
                )
            }
            if let window = preview.window {
                Section {
                    Toggle(isOn: Binding(get: { preview.pickup }, set: { choose(.pickup($0)) })) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Include booked pickup")
                            Text(window.dates(showYear: true)).font(.subheadline)
                        }
                    }.accessibilityIdentifier("packing.pickup")
                } footer: {
                    Text("Only the recorded pickup window can be included.")
                }
            }
        }
    }

    private func line(_ line: PackingLine) -> some View {
        PackingLineDetails(line: line) { share in choose(.name(line.id, share)) }
    }

    private func confirmation(_ request: PackingPreview.Request, settings: OnlineSettings) -> some View {
        let sample = AppEnvironment.usesSampleGateway
        let names = request.lines.filter { $0.name == .included }
        return Section {
            if sample {
                Label(
                    OnlineDisclosure.practice,
                    systemImage: "play.rectangle")
            }
            DetailPair(name: "Full names chosen", value: String(names.count))
            ForEach(names) { line in Text(line.label).foregroundStyle(HomerTheme.ink) }
            DetailPair(
                name: "Pickup", value: preview.pickup ? preview.window?.dates(showYear: true) ?? "Omitted" : "Omitted")
            Text(
                "Photos, personal notes, addresses, private room names and saved IDs stay out. Check any names you chose for people or private details."
            )
            .font(.subheadline)
            if !sample {
                Text((item ? OnlineDisclosure.advice : .plan).message(practice: false))
                    .font(.subheadline)
            }
            Text(
                "For a usable reply, Homer records the task, version, provider, model, outcome, token counts, timing and cost with this move. This record may sync. It contains no item details or advice."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            Button(
                sample ? "Use these details for practice" : item ? "Send for item suggestions" : "Send for a box plan"
            ) {
                guard current, pending == nil, preview.request?.id == request.id else { return }
                message = nil
                pending = Pending(request: request, settings: settings)
            }.accessibilityIdentifier("packing.send")
                .frame(minHeight: 44)
        } header: {
            Text(sample ? "Practice request" : "One request")
        }
    }

    private func choose(_ choice: PackingPreview.Choice) {
        guard pending == nil, current else { return }
        message = nil
        preview.choose(choice, on: board)
    }
    private func stop() {
        if let pending { app.packingSession.cancel(pending.id) }
        pending = nil
    }
    private func reset(_ scope: PackingPreview.Scope) {
        guard pending == nil else { return }
        message = nil
        openRooms.removeAll()
        preview = PackingPreview(board, scope: scope)
        revision = app.onlineSettings?.revision
    }
    private func refresh() {
        app.refreshOnlineTools()
        reset(preview.scope)
    }

    private func submit(_ pending: Pending) async {
        guard self.pending?.id == pending.id, current, !Task.isCancelled else { return }
        do {
            let next: Next
            switch pending.request {
            case .advice(let r):
                _ = try await app.packingGuidance(r, settings: pending.settings)
                next = .advice
            case .boxes(let r):
                next = .boxes(try await app.planPacking(r, settings: pending.settings))
            }
            guard self.pending?.id == pending.id, current, !Task.isCancelled else { return }
            self.pending = nil
            finish(next)
        } catch {
            guard self.pending?.id == pending.id, !Task.isCancelled else { return }
            self.pending = nil
            refresh()
            if error is CancellationError {
                message = "Another review is active or the selection changed. Check these details to try again."
            } else if let failure = error as? OnlineAccessError {
                message = failure.localizedDescription
            } else if let issue = error as? PackingPlanError {
                message = issue.localizedDescription
            } else if let failure = error as? GatewayError, case .notAuthorized = failure {
                message = "The online service isn’t set up on this device. The on-device tools still work."
            } else {
                message = "Homer couldn’t verify a usable suggestion. Check your connection or continue on this device."
            }
            notice = true
        }
    }
}
