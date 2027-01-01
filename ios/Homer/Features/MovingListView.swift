import HomerData
import HomerDomain
import SwiftUI

struct MovingListButton: View {
    let work: MoveWorkspace
    @State private var showing = false

    var body: some View {
        let review = MovingListReview(work.board)
        VStack(alignment: .leading) {
            if review.hasWork {
                Button {
                    showing = true
                } label: {
                    Label(review.invitation, systemImage: "checklist").frame(minHeight: 44)
                }.accessibilityIdentifier("inventory.review")
            }
        }
        // Remain mounted when the last line is confirmed so Undo is reachable.
        .openSheet(isPresented: $showing) { MovingListView(work: work) }
    }
}

struct MovingListView: View {
    let work: MoveWorkspace
    let returnToList: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MovingListReview
    @State private var receipt: MovingListReceipt?
    @State private var editing: ItemProjection?
    @State private var busy = false
    @State private var problem: String?
    @State private var undone = false

    init(work: MoveWorkspace, returnToList: (() -> Void)? = nil) {
        self.work = work
        self.returnToList = returnToList
        _draft = State(initialValue: .init(work.board))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let receipt {
                    Section {
                        Label("Moving · " + receipt.count.text, systemImage: "checkmark.circle")
                            .font(.headline).accessibilityIdentifier("inventory.confirmed")
                        Text(
                            "The checklist and costs now use your decisions. Packing, truck checks and payments didn’t change."
                        )
                        Button("Undo this confirmation") { undo(receipt) }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("inventory.undo")
                    } header: {
                        Text("Saved")
                    } footer: {
                        Text("You can also change individual choices in \(MoveDestination.rooms.label) after you close this screen.")
                    }
                } else {
                    if !draft.matches(work.board) {
                        Section {
                            Label("The inventory has changed.", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(HomerTheme.warning)
                            Button("Refresh and review changes") { reload() }
                        } footer: {
                            Text("Only unchanged selections carry forward.")
                        }
                    }
                    summary
                    ForEach(draft.rooms) { group in section(group) }
                    if !draft.checkFirst.isEmpty { correctionSection }
                }
                if busy { ProgressView("Saving…") }
            }
            .disabled(busy)
            .scrollContentBackground(.hidden)
            .homerScreen()
            .navigationTitle("What’s moving?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if let returnToList {
                        Button("Back to list", action: returnToList)
                            .barButton(off: busy)
                            .accessibilityHint("Start a fresh file selection. Only saved decisions carry over.")
                            .accessibilityIdentifier("take.back")
                    } else {
                        Button(receipt == nil ? "Cancel" : "Done") { dismiss() }.barButton(off: busy)
                    }
                }
                if receipt == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Confirm") { save() }
                            .barButton(off: busy || draft.selected.isEmpty || !draft.matches(work.board))
                            .accessibilityIdentifier("inventory.confirm")
                    }
                }
            }
            .alert("Check the list", isPresented: .constant(problem != nil), presenting: problem) { _ in
                Button("OK") { problem = nil }
            } message: {
                Text($0)
            }
            .openSheet(item: $editing, onDismiss: reload) { item in
                InventoryCorrectionView(work: work, item: item)
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private var summary: some View {
        Section {
            if undone { Label("Confirmation undone", systemImage: "arrow.uturn.backward.circle") }
            if draft.ready.lines > 0 {
                Toggle(isOn: Binding(get: { draft.allSelected }, set: { draft.includeAll($0) })) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Select all ready lines").font(.headline)
                        Text(draft.ready.text)
                    }
                }.accessibilityIdentifier("inventory.all")
                Text("Selected · " + draft.selectedCount.text).font(.headline)
                if let band = draft.selectedRange {
                    Text(band.range)
                    Text(band.basis).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                Text(
                    "Select a room or expand it to choose individual lines. Confirm only what you’re taking. Other undecided lines stay open."
                )
            }
            if draft.alreadyMoving + draft.setAside > 0 {
                Text("Unchanged lines · \(draft.alreadyMoving) already moving, \(draft.setAside) set aside.")
            }
        } header: {
            Text("Your list")
        } footer: {
            Text(
                "Moving totals already include undecided pieces. Confirming them helps you compare like-for-like costs. It doesn’t accept an estimate."
            )
        }
    }

    private func section(_ group: MovingListReview.Room) -> some View {
        Section {
            Toggle(isOn: Binding(get: { draft.includesAll(group) }, set: { draft.include($0, room: group.id) })) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(group.title).font(.headline)
                    Text(group.count.text)
                }
            }.accessibilityHint("Select or clear the ready lines in this room")
            DisclosureGroup("\(draft.inRoom(group)) of \(group.rows.count) lines selected") {
                ForEach(group.rows) { row in
                    Toggle(
                        isOn: Binding(
                            get: { draft.selected.contains(row.id) }, set: { draft.include($0, item: row.id) })
                    ) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(row.summary)
                            if let note = row.note { Text(note).font(.footnote) }
                        }
                    }.frame(minHeight: 44)
                }
            }
        }
    }

    private var correctionSection: some View {
        Section {
            ForEach(draft.checkFirst) { row in
                if row.canCorrect {
                    Button {
                        editing = row.item
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(row.editLabel)
                            if let message = row.flag { Label(message, systemImage: "pencil") }
                        }.frame(minHeight: 44)
                    }
                } else {
                    Text(row.editLabel)
                    if let message = row.flag { Text(message) }
                }
            }
        } header: {
            Text("Check separately · \(draft.checkFirst.count)")
        } footer: {
            Text("Confirm the count and size before adding a line to the selection. Item corrections save separately.")
        }
    }

    private func save() {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { receipt = try await work.confirmList(draft) } catch { problem = MoveWorkspace.message(error) }
        }
    }
    private func reload() {
        draft = draft.refreshing(work.board)
        undone = false
    }
    private func undo(_ saved: MovingListReceipt) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await work.undoList(saved)
                draft = MovingListReview(work.board)
                receipt = nil
                undone = true
            } catch { problem = MoveWorkspace.message(error) }
        }
    }
}
