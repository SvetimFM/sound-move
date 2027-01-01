import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// One fixed room, a changeable set of suggestions and a review that
/// never opens the camera. The same entry point works from Today.
struct RoomQuickPicks: View {
    let work: MoveWorkspace
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var photo: PhotoTallySession?
    @State private var draft: QuickRoom
    @State private var kind: RoomKind
    @State private var lang: QuickPick.Language = .en
    @State private var check: QuickRoomReview?
    @State private var editing: QuickRoomLine?
    @State private var problem: String?
    @State private var confirmExit = false
    @State private var writing = false

    init(work: MoveWorkspace, room: RoomProjection) {
        self.work = work
        _draft = State(initialValue: QuickRoom(room))
        _kind = State(initialValue: RoomKind.allKnown.contains(room.kind) ? room.kind : .other)
    }
    var body: some View {
        NavigationStack {
            if let check {
                CheckQuickRoom(
                    work: work, draft: $draft, review: check, writing: $writing, back: { self.check = nil },
                    finish: { dismiss() })
            } else {
                picker
            }
        }
        .interactiveDismissDisabled(writing || !draft.lines.isEmpty)
        .openCover(item: $photo) { session in
            PhotoTallyView(work: work, session: session, draft: $draft)
        }
        .onChange(of: phase) { _, next in
            if next == .background { closePicture() }
        }
        .onChange(of: work.app.household?.id) { _, _ in closePicture() }
    }

    private func closePicture() {
        photo?.close()
        photo = nil
    }

    private func countFromPhoto() {
        do {
            try work.refresh()
            photo = try PhotoTallySession(
                draft: draft, in: work.board, owner: work.app.household?.id, kind: kind, language: lang)
        } catch { problem = MoveWorkspace.message(error) }
    }

    private var picker: some View {
        let picks = QuickPick.suggestions(for: kind)
        let ids = Set(picks.compactMap { draft.line(for: $0)?.id })
        let others = draft.lines.filter { !ids.contains($0.id) }
        return Form {
            Section {
                Text(draft.summary).font(HomerTheme.heading).accessibilityIdentifier("picks.total")
                Picker("Suggestions", selection: $kind) {
                    ForEach(RoomKind.allKnown, id: \.self) { option in Text(QuickPick.title(option, lang)).tag(option) }
                }.accessibilityIdentifier("picks.room")
                Picker("Item names", selection: $lang) {
                    ForEach(QuickPick.Language.allCases, id: \.self) { option in Text(option.rawValue).tag(option) }
                }.pickerStyle(.segmented).accessibilityIdentifier("picks.lang")
                Button {
                    editing = QuickRoomLine()
                } label: {
                    Label("Another item", systemImage: "plus").frame(minHeight: 44)
                }.accessibilityIdentifier("picks.custom")
                Button(action: countFromPhoto) {
                    Label("Count in a photo", systemImage: "photo.badge.plus").frame(minHeight: 44)
                }.accessibilityIdentifier("picks.photo")
            } header: {
                Text("Quick picks for " + draft.room.name)
            } footer: {
                Text(
                    "Type a count or use the buttons. Blank or zero skips a suggestion. These all go in \(draft.room.name)."
                )
            }
            Section {
                ForEach(picks) { pick in
                    let entry = draft.line(for: pick)
                    QuickPickCount(
                        pick: pick, title: entry?.label ?? pick.name(lang),
                        value: Binding(
                            get: { draft.line(for: pick)?.count ?? "" },
                            set: { draft.set(pick, language: lang, count: $0) }),
                        step: { step(pick, by: $0) })
                    if let entry, entry.quantity == nil {
                        Label("Check the count for " + entry.label + ". Use 1 to 500 or clear the field.",
                              systemImage: "exclamationmark.triangle")
                            .foregroundStyle(HomerTheme.warning).font(.subheadline)
                    }
                }
            } header: {
                Text(QuickPick.title(kind, lang))
            } footer: {
                Text(
                    "Count a box or its unpacked contents once. Each moving box gets a number. Check sizes, fragile marks and duplicate names before adding."
                )
            }
            if !others.isEmpty {
                Section("Also included") {
                    ForEach(others) { row in
                        Button {
                            editing = row
                        } label: {
                            HStack {
                                Text(row.count + " × " + row.label).multilineTextAlignment(.leading)
                                Spacer()
                                Image(systemName: "pencil").accessibilityHidden(true)
                            }.frame(minHeight: 44)
                        }.accessibilityLabel("Edit " + row.label + " · " + row.count)
                    }.onDelete { offsets in
                        for i in offsets { draft.remove(others[i].id) }
                    }
                }
            }
            if !draft.lines.isEmpty {
                Button {
                    review()
                } label: {
                    Label("Review " + draft.summary, systemImage: "checklist").frame(minHeight: 44)
                }.accessibilityIdentifier("picks.next")
            }
        }
        .homerScreen()
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(draft.room.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { if draft.lines.isEmpty { dismiss() } else { confirmExit = true } }
            }
            ToolbarItem(placement: .topBarLeading) { TruckGuideShortcut() }
            ToolbarItem(placement: .confirmationAction) {
                Button("Review") { review() }.barButton(off: draft.lines.isEmpty).accessibilityIdentifier("picks.review")
            }
        }
        .openSheet(item: $editing) { line in
            let new = !draft.lines.contains { $0.id == line.id }
            EditQuickRoomLine(
                line: line, isNew: new,
                save: { changed in
                    try draft.validate(changed, on: work.board)
                    var next = draft
                    if new { try next.add(changed) } else { try next.change(changed) }
                    draft = next
                }, remove: { draft.remove(line.id) })
        }
        .alert("Check this count", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("OK") { problem = nil }
        } message: {
            Text($0)
        }
        .confirmationDialog("Discard this count?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button("Discard count", role: .destructive) { dismiss() }
            Button("Keep counting", role: .cancel) {}
        }
    }

    private func step(_ pick: QuickPick, by n: Int) {
        do {
            let label = draft.line(for: pick)?.label ?? pick.name(lang)
            try draft.step(pick, language: lang, by: n)
            let count = draft.line(for: pick)?.count ?? "0"
            AccessibilityNotification.Announcement(label + " · " + count).post()
        } catch { problem = MoveWorkspace.message(error) }
    }
    private func review() {
        do {
            try work.refresh()
            check = try QuickRoomReview(draft, on: work.board)
        } catch { problem = MoveWorkspace.message(error) }
    }
}

private struct QuickPickCount: View {
    let pick: QuickPick
    let title: String
    @Binding var value: String
    let step: (Int) -> Void
    @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 64

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(title).fixedSize()
                Spacer(minLength: 10)
                controls
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                controls
            }
        }
        .accessibilityElement(children: .contain)
    }
    private var controls: some View {
        HStack(spacing: 4) {
            Button {
                step(-1)
            } label: {
                Image(systemName: "minus").frame(width: 44, height: 44)
            }.accessibilityLabel("One fewer " + title).accessibilityIdentifier("picks.less." + pick.id)
                .disabled(value.isEmpty)
            TextField("0", text: $value)
                .keyboard(.numberPad).monospacedDigit().multilineTextAlignment(.center)
                .frame(width: min(112, fieldWidth), height: max(44, fieldWidth * 0.65))
                .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityLabel("Count for " + title).accessibilityIdentifier("picks.count." + pick.id)
            Button {
                step(1)
            } label: {
                Image(systemName: "plus").frame(width: 44, height: 44)
            }.accessibilityLabel("One more " + title).accessibilityIdentifier("picks.more." + pick.id)
        }.buttonStyle(.borderless).fixedSize()
    }
}

private struct EditQuickRoomLine: View {
    @Environment(\.dismiss) private var dismiss
    @State var line: QuickRoomLine
    let isNew: Bool
    let save: (QuickRoomLine) throws -> Void
    let remove: () -> Void

    var body: some View {
        MoveEditor(
            title: isNew ? "Another item" : "Edit line", button: "Keep",
            enabled: line.quantity != nil && line.label.trimmedValue != nil,
            save: { try save(line) }
        ) {
            Section {
                TextField("Name or description", text: $line.label, axis: .vertical).lineLimit(1...4)
                    .writingToolsBehavior(.disabled).privacySensitive().accessibilityIdentifier("picks.name")
                HStack {
                    Text("Quantity")
                    Spacer()
                    TextField("Count", text: $line.count).keyboard(.numberPad).monospacedDigit()
                        .multilineTextAlignment(.trailing).accessibilityLabel("Quantity").accessibilityIdentifier(
                            "picks.quantity")
                }
                if line.quantity == nil { Text("Use a whole count from 1 to 500.").foregroundStyle(HomerTheme.warning) }
                Picker("Size or type", selection: $line.size) {
                    ForEach(PackedSize.allCases, id: \.self) { size in
                        Text(size == .carton ? "Number each box" : size.rawValue).tag(size)
                    }
                }.accessibilityIdentifier("picks.size")
                Toggle("Fragile", isOn: $line.fragile).accessibilityIdentifier("picks.fragile")
                if let item = line.amount { PickRange(item: item) }
            } footer: {
                if line.isBox {
                    Text(
                        "Each box gets its own number and the same description. This won’t link any items or mark the boxes packed."
                    )
                } else {
                    Text(
                        "This is one group. Add another line for pieces that need a different plan or label. Leave out entry codes and contact details."
                    )
                }
            }
            if !isNew {
                Button("Remove from count", role: .destructive) {
                    remove()
                    dismiss()
                }
                .accessibilityIdentifier("picks.remove")
            }
        }
    }
}

private struct PickRange: View {
    let item: InventoryLine
    var body: some View {
        let space = InventoryPrecision.recorded(item.volume, count: item.quantity)
        let pounds = InventoryPrecision.recorded(item.weight, count: item.quantity)
        VStack(alignment: .leading, spacing: 4) {
            Text(
                "\(InventoryPrecision.range(space.lowCuFt, space.highCuFt)) ft³ · \(InventoryPrecision.range(pounds.lowLb, pounds.highLb)) lb"
            )
            Text(item.size.rawValue + " · rough group estimate · 30% confidence").font(.caption)
        }.font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }
}

private struct CheckQuickRoom: View {
    let work: MoveWorkspace
    @Binding var draft: QuickRoom
    @State var review: QuickRoomReview
    @Binding var writing: Bool
    let back: () -> Void
    let finish: () -> Void
    @State private var editing: QuickRoomLine?
    @State private var problem: String?
    @AccessibilityFocusState private var checks: Bool

    var body: some View {
        let current = review.isCurrent(on: work.board)
        ScrollViewReader { proxy in
            Form {
                Section {
                    Text(review.room.name).font(.headline)
                    Text(review.summary).font(HomerTheme.heading).accessibilityIdentifier("picks.summary")
                    if !current {
                        Label(
                            "This inventory changed. Review it again with your counts.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .foregroundStyle(HomerTheme.warning)
                        Button("Refresh with my counts") { refresh() }.accessibilityIdentifier("picks.refresh")
                    }
                    if work.board.stage != .planning {
                        Text("These entries will need their own checks at the truck.").foregroundStyle(
                            HomerTheme.warning)
                    }
                    Button("Check totals") {
                        proxy.scrollTo("end", anchor: .bottom)
                        checks = true
                    }.accessibilityIdentifier("picks.totals")
                } footer: {
                    Text(
                        "Each loose group uses one line. You can record partial counts at the truck. Split a group before adding it if it needs separate labels or plans."
                    )
                }
                Section("Review each line") {
                    ForEach(review.lines) { row in
                        QuickRoomCard(
                            row: row, numbers: review.numbers[row.id] ?? [],
                            repeatName: review.duplicates.contains(row.id), existing: review.existing.contains(row.id),
                            edit: { editing = row })
                    }
                    Button {
                        editing = QuickRoomLine()
                    } label: {
                        Label("Another line", systemImage: "plus").frame(minHeight: 44)
                    }.accessibilityIdentifier("picks.split")
                }
                Section {
                    Text(review.summary).font(.headline).accessibilityFocused($checks)
                    if review.pieces > 0 {
                        Text(
                            "Loose items start as undecided. Their rough sizes count toward your estimate until you set them aside."
                        )
                    }
                    if review.boxes > 0 {
                        Text(
                            "Box labels have no weight or volume estimate. Count the contents only once. Nothing here marks a carton packed."
                        )
                    }
                    if !review.duplicates.isEmpty {
                        Toggle(
                            "Keep similar names as separate lines.",
                            isOn: Binding(
                                get: { review.allowDuplicates }, set: { review.confirmDuplicates($0) })
                        )
                        .accessibilityIdentifier("picks.keep")
                    }
                    Toggle(
                        "I checked the counts, labels and fragile marks.",
                        isOn: Binding(
                            get: { review.checked }, set: { review.confirmCounts($0) })
                    )
                    .accessibilityIdentifier("picks.checked")
                    if writing {
                        ProgressView("Adding to this room…")
                    } else {
                        Button("Add to belongings") { save() }
                            .frame(minHeight: 44).disabled(!current || !review.ready)
                            .accessibilityIdentifier("picks.add")
                    }
                }.id("end")
            }
            .disabled(writing)
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle("Check this room")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Back") { back() }.barButton(off: writing) }
                ToolbarItem(placement: .topBarLeading) { TruckGuideShortcut().barButton(off: writing) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { save() }.barButton(off: writing || !current || !review.ready).accessibilityIdentifier(
                        "picks.save")
                }
            }
            .openSheet(item: $editing) { row in
                let new = !review.lines.contains { $0.id == row.id }
                EditQuickRoomLine(
                    line: row, isNew: new,
                    save: { value in
                        var edited = draft
                        if new { try edited.add(value) } else { try edited.change(value) }
                        try update(edited)
                    },
                    remove: {
                        var edited = draft
                        edited.remove(row.id)
                        if edited.lines.isEmpty {
                            draft = edited
                            back()
                        } else {
                            do { try update(edited) } catch { problem = MoveWorkspace.message(error) }
                        }
                    })
            }
            .alert("Check this room", isPresented: .constant(problem != nil), presenting: problem) { _ in
                Button("OK") { problem = nil }
            } message: {
                Text($0)
            }
        }
    }

    private func update(_ next: QuickRoom) throws {
        let refreshed = try QuickRoomReview(next, on: work.board)
        review = refreshed
        draft = next
    }
    private func refresh() {
        do {
            try work.refresh()
            try update(draft)
        } catch { problem = MoveWorkspace.message(error) }
    }
    private func save() {
        guard !writing, review.ready, review.isCurrent(on: work.board) else { return }
        writing = true
        let value = review
        Task {
            do {
                try await work.addQuickRoom(value)
                finish()
            } catch {
                writing = false
                try? work.refresh()
                review.confirmCounts(false)
                review.confirmDuplicates(false)
                problem = MoveWorkspace.message(error)
            }
        }
    }
}

private struct QuickRoomCard: View {
    let row: QuickRoomLine
    let numbers: [Int]
    let repeatName: Bool
    let existing: Bool
    let edit: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.count + " × " + row.label).font(.headline)
            if let item = row.amount { PickRange(item: item) }
            if let first = numbers.first {
                if numbers.count == 1 {
                    Text("Box \(first)")
                } else if numbers.count <= 10 {
                    Text("Boxes " + numbers.map(String.init).joined(separator: ", "))
                } else {
                    DisclosureGroup("Check all \(numbers.count) box numbers") {
                        Text(numbers.map(String.init).joined(separator: ", "))
                    }.frame(minHeight: 44)
                }
            }
            if row.fragile { Label("Fragile", systemImage: "exclamationmark.triangle").font(.subheadline) }
            if repeatName {
                Label(
                    existing ? "Already on this room’s list" : "Similar name in this count",
                    systemImage: "exclamationmark.triangle"
                ).foregroundStyle(HomerTheme.warning)
            }
            Button("Edit line") { edit() }.frame(minHeight: 44).buttonStyle(.borderless)
                .accessibilityLabel("Edit " + row.label + " · " + row.count)
        }.padding(.vertical, 4)
    }
}
