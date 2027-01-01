import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// A single tap records one handoff. Automatic detection can only
/// populate a private list for a separate confirmation.
struct BoxCustodyScanView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    let moveID: UUID
    let homeId: UUID
    @State private var reader: BoxHandoffReader
    private var point: BoxCustodyPoint { reader.point }
    private var who: BoxCustodyRecordedWho { reader.who }
    private var batch: Bool { reader.collecting }
    private var index: BoxHandoffIndex? { reader.index }
    @State private var list: BoxHandoffs?
    @State private var reviewing = false
    @State private var confirmed = false
    @State private var saving = false
    @State private var enteringNumbers = false
    @State private var leaving = false
    @State private var discard = false
    @State private var unavailable = false
    @State private var warning: String?
    @State private var receipt: String?

    init(moveID: UUID, homeId: UUID, point: BoxCustodyPoint = .loaded) {
        self.moveID = moveID
        self.homeId = homeId
        _reader = State(initialValue: BoxHandoffReader(point: point))
    }

    private var hasList: Bool { list?.isEmpty == false }
    private var actor: String { who == .crew ? "Crew" : "Me" }
    private var activity: String { point.displayName + " · " + actor }

    var body: some View {
        NavigationStack {
            Group {
                if unavailable {
                    ContentUnavailableView(
                        "Reopen this move", systemImage: "arrow.clockwise",
                        description: Text("The box list is unavailable."))
                } else if let index, index.householdID == app.household?.id {
                    if reviewing, let list {
                        confirmation(list)
                    } else {
                        scanning
                    }
                } else {
                    ProgressView("Checking your box list…")
                }
            }
            .homerScreen()
            .navigationTitle(reviewing ? "Check the batch" : "Record handoffs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(reviewing ? "Back" : "Done") {
                        reader.flow.pause()
                        if reviewing {
                            reviewing = false
                            confirmed = false
                        } else if hasList {
                            leaving = true
                            discard = true
                        } else {
                            dismiss()
                        }
                    }.barButton(off: saving)
                }
            }
            .confirmationDialog("Discard the unrecorded list?", isPresented: $discard, titleVisibility: .visible) {
                Button("Discard list", role: .destructive) {
                    reset()
                    reader.flow.pause()
                    if leaving { dismiss() }
                }
                Button("Keep list", role: .cancel) {}
            } message: {
                Text("Previously saved handoffs stay in the move.")
            }
        }
        .interactiveDismissDisabled(hasList || saving)
        .task(id: moveID) { await observe() }
        .openSheet(isPresented: $enteringNumbers) {
            if let index, index.householdID == app.household?.id, !unavailable {
                CartonNumberSheet(index: index, point: point, who: who, list: $list)
            } else {
                ContentUnavailableView(
                    "Reopen this move", systemImage: "arrow.clockwise",
                    description: Text("The box list is unavailable."))
            }
        }
        .onChange(of: phase) { _, next in
            if next != .active { confirmed = false }
        }
        .onChange(of: app.household?.id) {
            reader.flow.pause()
            enteringNumbers = false
            reset()
            unavailable = true
        }
        .onDisappear { reader.flow.pause() }
    }

    private var scanning: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if hasList {
                    Text(activity).font(.headline)
                    Text("Finish or discard this batch before changing the handoff or person.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    Button("Review \(list?.rows.count ?? 0) before saving") {
                        reader.flow.pause()
                        reviewing = true
                        confirmed = false
                        warning = nil
                    }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("handoff.review")
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        LabeledContent("Handoff") {
                            Picker("Handoff", selection: $reader.point) {
                                ForEach(BoxCustodyPoint.allKnown, id: \.self) { point in
                                    Text(point.displayName).tag(point)
                                }
                            }.labelsHidden().pickerStyle(.menu).frame(minHeight: 44)
                        }
                        Picker("Handled by", selection: $reader.who) {
                            Text("Me").tag(BoxCustodyRecordedWho.me)
                            Text("Crew").tag(BoxCustodyRecordedWho.crew)
                        }.pickerStyle(.segmented)
                        Toggle("Collect several before saving", isOn: $reader.collecting)
                            .accessibilityIdentifier("handoff.batch")
                    }.disabled(saving)
                }
                if saving { ProgressView("Recording…") }
                if let receipt { Label(receipt, systemImage: "checkmark.circle").font(.subheadline) }
                if let warning {
                    Label(warning, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(
                        HomerTheme.warning)
                }
                cameraPanel
                if hasList {
                    Button("Discard list", role: .destructive) {
                        reader.flow.pause()
                        leaving = false
                        discard = true
                    }.frame(minHeight: 44)
                }
                Text("The handoff applies to the carton alone. Check the items inside separately.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }.homerContent()
        }
        .onChange(of: point) { clearStatus() }
        .onChange(of: who) { clearStatus() }
        .onChange(of: batch) { clearStatus() }
    }

    private var cameraPanel: some View {
        let collecting = batch
        let token = reader.flow.attempt
        let input = reader.input
        return VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            if reader.flow.phase != .reading {
                Text(collecting
                     ? "Each QR the camera sees joins this list for review."
                     : "Tap a QR in the camera to record \(activity) immediately. For a review first, collect several.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            LabelReaderPanel(
                flow: $reader.flow, mode: input,
                guide: collecting
                    ? "Hold the labels in view to add them to the list. Nothing is saved until you review it."
                    : "Tap a highlighted QR code to record \(activity) now.",
                accessibility: collecting ? "Collect box labels for review" : "Tap a label to record \(activity)"
            ) { payload in
                handle(payload, from: input, attempt: token)
            }
            .disabled(saving)
            Button {
                reader.flow.pause()
                clearStatus()
                reader.collecting = true
                enteringNumbers = true
            } label: {
                Label("Add by printed number", systemImage: "number").frame(minHeight: 44)
            }
            .accessibilityIdentifier("handoff.numbers")
            .disabled(saving)
            Text("Printed numbers always go into a review list. You can mix them with scanned labels.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private func confirmation(_ list: BoxHandoffs) -> some View {
        List {
            Section {
                Text(activity).font(.headline)
                Text(
                    "Only the cartons below will be recorded, with the time you confirm. Remove any that were in the camera frame by mistake."
                )
            }
            Section("Cartons to record · \(list.rows.count)") {
                ForEach(list.rows) { row in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(row.name).font(.headline)
                        Text(row.room)
                        if let note = row.note { Text("Description · " + note).font(.subheadline) }
                        if row.repeatedNumber {
                            Label(
                                "Another carton uses this number. Check the physical match.",
                                systemImage: "exclamationmark.triangle"
                            ).font(.footnote).foregroundStyle(HomerTheme.warning)
                        }
                        Button("Remove from list") {
                            self.list?.remove(row.id)
                            confirmed = false
                            if !hasList {
                                reset()
                                reader.flow.pause()
                            }
                        }.buttonStyle(.borderless).frame(minHeight: 44).accessibilityHint(row.name)
                    }
                }
            }
            Section {
                Toggle("I checked the cartons in this list", isOn: $confirmed)
                    .accessibilityIdentifier("handoff.check")
                if let warning {
                    Label(warning, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                }
                if saving { ProgressView("Recording…") }
                Button(list.rows.count == 1 ? "Record 1 handoff" : "Record \(list.rows.count) handoffs") {
                    save(list)
                }.buttonStyle(HomerPrimaryButtonStyle()).disabled(!confirmed)
                    .accessibilityIdentifier("handoff.record")
            }
        }.disabled(saving)
    }

    private func clearStatus() {
        warning = nil
        receipt = nil
    }

    private func reset() {
        list = nil
        reviewing = false
        confirmed = false
        clearStatus()
    }

    private func observe() async {
        do {
            for try await value in app.store.observeMoveBoard(id: moveID) {
                guard !Task.isCancelled else { return }
                guard let board = value, board.move.id == moveID, board.move.originHomeId == homeId,
                    board.move.householdId == app.household?.id
                else { throw BoxHandoffError.stale }
                let next = await Task.detached(priority: .userInitiated) { BoxHandoffIndex(board) }.value
                guard !Task.isCancelled else { return }
                guard next.householdID == app.household?.id else { throw BoxHandoffError.stale }
                let changed = reader.refresh(next)
                if changed || (!saving && list?.isCurrent(in: next) == false) {
                    discard = false
                    leaving = false
                    enteringNumbers = false
                    reader.flow.pause()
                    if !saving {
                        reset()
                        warning = "The move or a carton changed. Check the handoff, person and boxes again before continuing."
                    }
                }
            }
        } catch {
            if !Task.isCancelled {
                enteringNumbers = false
                reader.flow.pause()
                reset()
                reader.refresh(nil)
                unavailable = true
            }
        }
    }

    private func handle(_ payload: String, from input: LabelScanFlow.Input, attempt: UUID) {
        guard phase == .active, !reviewing, !saving, !enteringNumbers, !discard, !unavailable,
            let index, index.householdID == app.household?.id
        else { return }
        do {
            switch try reader.read(payload, from: input, attempt: attempt, addingTo: list) {
            case .review(let draft, let name):
                clearStatus()
                list = draft
                receipt = "\(name) added for review."
            case .record(let selection):
                save(selection)
            case nil: break
            }
        } catch {
            warning = MoveWorkspace.message(error)
        }
    }

    private func save(_ selected: BoxHandoffs) {
        guard phase == .active, !enteringNumbers, !saving, !selected.isEmpty, selected.householdID == app.household?.id,
            let index, selected.isCurrent(in: index),
            selected.who == who, selected.point == point,
            batch ? reviewing && confirmed : selected.rows.count == 1
        else {
            warning = BoxHandoffError.stale.localizedDescription
            return
        }
        saving = true
        clearStatus()
        let count = selected.rows.count
        let subject = count == 1 ? selected.rows[0].name : "\(count) cartons"
        let saved = "\(subject) · \(activity) recorded."
        let store = app.store
        let context = app.context()
        Task {
            defer { saving = false }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try store.saveBoxHandoffs(selected, context: context)
                }.value
                app.triggerSync()
                reset()
                if batch { reader.flow.pause() }
                receipt = saved
                AccessibilityNotification.Announcement(saved).post()
            } catch {
                if let list, let current = self.index, !list.isCurrent(in: current) {
                    reset()
                    reader.flow.pause()
                }
                confirmed = false
                warning = MoveWorkspace.message(error)
            }
        }
    }
}
