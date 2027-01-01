import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct NextMoveView: View {
    @Environment(AppEnvironment.self) private var app
    let source: UUID
    let select: (UUID) -> Void
    @State private var start: NextMoveStart?
    @State private var problem: String?
    @State private var reload = 0

    var body: some View {
        Group {
            if let start {
                NextMoveForm(initial: start, select: select) {
                    self.start = nil
                    reload += 1
                }
            } else if let problem {
                ContentUnavailableView {
                    Label("Can’t open this home", systemImage: "house")
                } description: {
                    Text(problem)
                } actions: {
                    Button("Read again") { reload += 1 }
                }
            } else {
                ProgressView("Checking delivery records…")
            }
        }
        .navigationTitle("Move again")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: reload) {
            do {
                problem = nil
                let store = app.store, id = source
                let result = try await Task.detached(priority: .userInitiated) {
                    try store.reviewNextMove(from: id)
                }.value
                try Task.checkCancellation()
                guard app.household?.id == result.draft.review.household else { throw NextMoveError.stale }
                start = result
            } catch {
                if !Task.isCancelled { problem = MoveWorkspace.message(error) }
            }
        }
    }
}

private struct NextMoveForm: View {
    @Environment(AppEnvironment.self) private var app
    @State private var start: NextMoveStart
    @State private var origin: RouteDraft
    @State private var destination = RouteDraft()
    @State private var hasDate = false
    @State private var day = Date()
    @State private var exact = false
    @State private var saving = false
    @State private var problem: String?
    @State private var reviewing = false
    let select: (UUID) -> Void
    let reload: () -> Void

    init(initial: NextMoveStart, select: @escaping (UUID) -> Void, reload: @escaping () -> Void) {
        _start = State(initialValue: initial)
        _origin = State(initialValue: RouteDraft(initial.draft.review.startingCity))
        self.select = select
        self.reload = reload
    }

    private var review: NextMoveReview { start.draft.review }
    private var selection: String {
        "\(start.draft.groupCount) rooms · \(start.draft.selected.count) lines · \(start.draft.pieces) pieces"
    }

    var body: some View {
        Form {
            if !start.existing.isEmpty { previous }
            if start.existing.isEmpty || start.createSeparate {
                if review.rooms.isEmpty {
                    Section {
                        Text("There are no possessions ready to copy. Check individual belongings at delivery, or start a blank move in Your moves.")
                    }
                } else {
                    introduction
                    ForEach(review.rooms) { group in
                        NextRoomPicker(group: group, draft: $start.draft)
                    }
                }
                if !review.leftOut.isEmpty || review.boxes > 0 { excluded }
                if !review.rooms.isEmpty {
                    route
                    Section {
                        Text(selection).font(.headline)
                        let sizeLater = start.draft.chosen.filter(\.needsSizing).count
                        if sizeLater > 0 {
                            Label("Review sizes for \(sizeLater) lines before estimating transport.", systemImage: "ruler")
                        }
                        if !start.draft.selected.isEmpty, let reason = start.draft.problem {
                            Label(reason, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                        }
                        Button("Start this move") { reviewing = true }
                            .buttonStyle(HomerPrimaryButtonStyle()).disabled(!start.ready)
                    } footer: {
                        Text("The new inventory is a separate copy. Edits and deletions apply to that copy only. You can return to either move in Your moves.")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .homerScreen()
        .scrollDismissesKeyboard(.interactively)
        .disabled(saving)
        .navigationBarBackButtonHidden(saving)
        .overlay { if saving { ProgressView("Starting your move…").padding().background(.regularMaterial) } }
        .alert("Start a separate move?", isPresented: $reviewing) {
            Button("Start move") { create() }
            Button("Go back", role: .cancel) {}
        } message: {
            Text("\(selection). The earlier move and its claims stay intact. No boxes will be marked packed.")
        }
        .alert("Review the new move", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("Keep editing", role: .cancel) { problem = nil }
            Button("Reload household") { problem = nil; reload() }
        } message: { Text($0) }
    }

    private var previous: some View {
        Section {
            ForEach(start.existing) { option in
                Button { select(option.id) } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(option.title).font(.headline)
                        Text("\(option.stage.label) · \(option.pickup?.human ?? "Date open")")
                            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }.frame(minHeight: 44)
                }
            }
            Toggle("I need a separate move from this home", isOn: $start.createSeparate)
        } header: { Text("Already started from this home") }
          footer: { Text("Tap an existing plan to continue it. A separate plan creates another copy of the selected inventory.") }
    }

    private var introduction: some View {
        Section {
            Text("What do you still have?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text("Choose received items and any possessions added after move-in. You can rename rooms here without changing the last move.")
            Text("Copies include the name, category, count, fragile flag and usable size estimates. Check quantities, sizes and valuables again.")
            Text("Photos, notes, serial numbers, purchase details, claims, payments, movers, service bookings and access instructions stay with the earlier move.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private var excluded: some View {
        Section {
            ForEach(NextMoveReview.LeftOut.allCases, id: \.self) { reason in
                if let count = review.leftOut[reason] {
                    LabeledContent(reason.rawValue, value: String(count))
                }
            }
            if review.boxes > 0 { LabeledContent("Earlier boxes", value: String(review.boxes)) }
        } header: { Text("Excluded from this copy") }
          footer: { Text("A delivered box can contain missing or damaged items. Only individually confirmed inventory can carry forward.") }
    }

    @ViewBuilder private var route: some View {
        Section {
            RouteFields(label: "Moving from", draft: $origin)
            RouteFields(label: "Moving to", draft: $destination)
        } header: { Text("Your next route") }
          footer: { Text("Only a city and state can be suggested from the old destination. Leave either end open if you’re unsure.") }
        Section {
            Toggle("I know the next pickup date", isOn: $hasDate)
            if hasDate {
                DatePicker("Pickup", selection: $day, displayedComponents: .date)
                Toggle("Exact date", isOn: $exact)
            }
        }
    }

    private func create() {
        guard !saving, start.ready else { return }
        saving = true
        do {
            guard app.householdLookupStatus == .idle, app.household?.id == review.household else { throw NextMoveError.stale }
            let date = CalendarDate.civil(day)
            let when = hasDate ? DateWindow(earliestOn: date, latestOn: date, flexibility: exact ? .exact : .flexible) : nil
            let store = app.store, context = app.context(), selection = start
            let from = try origin.value(), to = try destination.value()
            Task {
                do {
                    let id = try await Task.detached(priority: .userInitiated) {
                        try store.openNextMove(selection, origin: from, destination: to, when: when, context: context)
                    }.value
                    guard app.household?.id == selection.draft.review.household else { throw NextMoveError.stale }
                    app.triggerSync()
                    select(id)
                } catch { problem = MoveWorkspace.message(error); saving = false }
            }
        } catch { problem = MoveWorkspace.message(error); saving = false }
    }
}

private struct NextRoomPicker: View {
    let group: NextMoveReview.Room
    @Binding var draft: NextMoveDraft

    var body: some View {
        let selected = group.lines.filter { draft.selected.contains($0.id) }.count
        Section {
            DisclosureGroup {
                if !group.regular.isEmpty {
                    Button("Select undamaged items") { draft.include(group, all: true) }
                }
                if selected > 0 {
                    Button("Clear room") { draft.include(group, all: false) }
                    TextField("New room name", text: Binding(
                        get: { draft.names[group.id] ?? group.label }, set: { draft.names[group.id] = $0 }
                    )).accessibilityLabel("New room name for \(group.label)")
                    Picker("Room type", selection: Binding(
                        get: { draft.kinds[group.id] ?? group.kind }, set: { draft.kinds[group.id] = $0 }
                    )) {
                        ForEach(RoomKind.allKnown, id: \.self) { kind in Text(kind.rawValue.capitalized).tag(kind) }
                    }
                }
                ForEach(group.lines) { line in
                    Toggle(isOn: use(line)) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(line.estimated ? "About " : "")\(line.quantity) × \(line.label)")
                            if line.afterMove { Text("Added after move-in").font(.footnote).foregroundStyle(.secondary) }
                            if line.personal { Text("Brought home separately").font(.footnote).foregroundStyle(.secondary) }
                            if line.recheckDamage {
                                Text("Prior damage resolved. Select only if you checked it and still plan to move it.")
                                    .font(.footnote).foregroundStyle(HomerTheme.warning)
                            } else if line.needsSizing {
                                Text("Needs a new size").font(.footnote)
                            }
                        }
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.label).font(.headline)
                    Text("\(selected) of \(group.lines.count) lines selected").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func use(_ line: NextMoveReview.Line) -> Binding<Bool> {
        Binding(get: { draft.selected.contains(line.id) }, set: { selected in
            if selected {
                draft.selected.insert(line.id)
                if line.recheckDamage { draft.checkedDamage.insert(line.id) }
            } else {
                draft.selected.remove(line.id)
                draft.checkedDamage.remove(line.id)
            }
        })
    }
}
