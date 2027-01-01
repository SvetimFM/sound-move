import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

private struct HomePDFFile: Transferable, Identifiable {
    let id = UUID()
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.data }.suggestedFileName("Home inventory.pdf")
    }
}

struct HomeInventoryScreen: View {
    let work: MoveWorkspace
    @State private var draft: HomeInventoryDraft
    @State private var preview: HomePDFFile?
    @State private var rendering: UUID?
    @State private var problem: String?

    init(work: MoveWorkspace) {
        self.work = work
        _draft = .init(initialValue: HomeInventoryDraft(work.board))
    }

    var body: some View {
        Form {
            if !draft.source.matches(work.board) {
                Section {
                    Text("The household changed. Start again to use the current records.")
                    Button("Clear choices and reload") {
                        draft = .init(work.board)
                        problem = nil
                    }
                }
            } else if draft.source.rooms.isEmpty {
                Section {
                    Text("No complete items are ready. Confirm delivery, review household edits or add a possession.")
                }
            } else {
                purpose
                ForEach(draft.source.rooms) { group in
                    HomeRoomSelector(room: group, selected: $draft.selected)
                }
                if !draft.selected.isEmpty { columns }
                Section {
                    if rendering == nil {
                        Button {
                            problem = nil
                            rendering = UUID()
                        } label: {
                            Label("Preview inventory", systemImage: "doc.text.magnifyingglass")
                        }
                        .accessibilityIdentifier("home.copyPreview")
                        .buttonStyle(HomerPrimaryButtonStyle())
                        .disabled(!draft.ready)
                    } else {
                        ProgressView("Preparing a private copy…")
                    }
                    if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
                } header: {
                    Text("\(draft.selected.count) selected lines")
                } footer: {
                    Text("This PDF contains personal information. Check labels and fields for anything private. Anyone with a saved copy can read it even after you edit or erase the originals.")
                }
            }
        }
        .disabled(rendering != nil)
        .scrollContentBackground(.hidden)
        .homerScreen()
        .navigationTitle("Home inventory")
        .navigationBarTitleDisplayMode(.inline)
        .task { await work.observe() }
        .task(id: rendering) {
            if let id = rendering { await prepare(id: id) }
        }
        .openSheet(item: $preview) { file in
            HomeInventoryPreview(work: work, source: draft.source, file: file, sensitive: draft.needsConfirmation)
        }
    }

    private var purpose: some View {
        Section {
            Text("Choose exactly what goes in this copy. Each selected line includes its name, quantity and the household’s delivery record or later addition.")
            Picker("Purpose on the PDF", selection: $draft.purpose) {
                Text("Choose a purpose").tag(Optional<HomeCopyPurpose>.none)
                ForEach(HomeCopyPurpose.allCases, id: \.self) { name in
                    Text(name.rawValue).tag(Optional(name))
                }
            }.pickerStyle(.inline)
            if draft.source.excluded > 0 {
                Text("Left out · \(draft.source.excluded) lines. Check delivery and any unresolved edits before trying to include them.")
                    .font(.footnote)
            }
        } header: {
            Text("Your copy")
        } footer: {
            Text("Boxes, addresses, moving costs, photos, receipts, service notes and claim details stay out. A delivery report describes that day. Check current condition separately.")
        }
    }

    private var columns: some View {
        let chosen = draft.chosen
        return Section {
            ForEach(HomeCopyField.allCases, id: \.self) { field in
                let available = chosen.filter { $0.available(field) }.count
                if available > 0 || draft.fields.contains(field) {
                    Toggle(isOn: Binding(get: { draft.fields.contains(field) }, set: { add in
                        if add { draft.fields.insert(field) } else { draft.fields.remove(field) }
                    })) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(field.rawValue)
                            Text("Available on \(available) of \(chosen.count) lines")
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    }.accessibilityIdentifier("home.include." + field.rawValue)
                }
            }
            if draft.needsConfirmation {
                Toggle("Include the selected private details in this copy", isOn: $draft.confirmed)
                    .accessibilityIdentifier("home.copyConfirmed")
            }
        } header: {
            Text("Optional details")
        } footer: {
            Text("Only include what you need. Prices are what you recorded for the whole line. Verify warranty terms and current value separately.")
        }
    }

    private func prepare(id: UUID) async {
        defer { if rendering == id { rendering = nil } }
        do {
            try work.refresh()
            let copy = try draft.copy(on: work.board, day: .civil(Date()))
            let data = try await HomeInventoryPDF.prepare(copy)
            try Task.checkCancellation()
            try work.refresh()
            guard rendering == id, draft.source.matches(work.board),
                  work.app.household?.id == work.board.move.householdId else { throw InventoryCopyError.changed }
            preview = .init(data: data)
        } catch {
            if !Task.isCancelled { problem = MoveWorkspace.message(error) }
        }
    }
}

private struct HomeRoomSelector: View {
    let room: HomeInventoryReview.Room
    @Binding var selected: Set<UUID>

    var body: some View {
        let keys = room.keys
        let count = keys.intersection(selected).count
        Section {
            DisclosureGroup {
                if count != keys.count {
                    Button("Select room") { selected.formUnion(keys) }
                        .frame(minHeight: 44).accessibilityIdentifier("home.select." + room.id)
                }
                if count > 0 {
                    Button("Clear room") { selected.subtract(keys) }.frame(minHeight: 44)
                }
                ForEach(room.lines) { line in
                    Toggle(line.summary, isOn: Binding(
                        get: { selected.contains(line.id) }, set: { on in
                            if on { selected.insert(line.id) } else { selected.remove(line.id) }
                        }
                    ))
                }
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(room.name).font(.headline)
                    Text("\(count) of \(keys.count) lines selected").font(.footnote)
                }
            }
        }
    }
}

private struct HomeInventoryPreview: View {
    let work: MoveWorkspace
    let source: HomeInventoryReview
    let file: HomePDFFile
    let sensitive: Bool
    @State private var reviewed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if source.matches(work.board), work.app.household?.id == work.board.move.householdId {
                    InMemoryPDF(data: file.data, page: 1)
                        .privacySensitive()
                    VStack(alignment: .leading, spacing: 10) {
                        if sensitive {
                            Label("Contains private item details", systemImage: "eye").font(.subheadline)
                        }
                        Toggle("I checked the pages and recipients", isOn: $reviewed)
                            .accessibilityIdentifier("home.pagesReviewed")
                        if reviewed {
                            ShareLink(item: file, preview: SharePreview("Private home inventory")) {
                                Label("Share or print this copy", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                            }
                        }
                    }.padding(.horizontal)
                } else {
                    ContentUnavailableView("Inventory changed", systemImage: "arrow.triangle.2.circlepath",
                        description: Text("Close this preview and review the current household first."))
                }
            }
            .padding(.bottom)
            .homerScreen()
            .navigationTitle("Private inventory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
