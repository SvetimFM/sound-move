import HomerDomain
import SwiftUI
import VisionKit

/// A paper inventory lookup and a QR custody scan have separate entry points.
/// A camera tap here fills only a temporary field. It cannot mark a handoff.
struct StickerDesk: View {
    let work: MoveWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var edit: StickerReview?
    @State private var camera = false

    var body: some View {
        let index = StickerIndex(work.board)
        NavigationStack {
            Form {
                Section {
                    TextField("Sticker number, e.g. A-003", text: $search)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("sticker.lookup")
                    if !search.isEmpty { Button("Clear search") { search = "" } }
                    if DataScannerViewController.isSupported {
                        Button { camera = true } label: {
                            Label("Read a printed sticker", systemImage: "viewfinder")
                        }
                    }
                } header: {
                    Text("Paper inventory")
                } footer: {
                    Text("Look up the carrier’s number, including leading zeros. No loading or receipt is recorded here. Keep access codes out of this list.")
                }
                if !search.trimmingCharacters(in: .whitespaces).isEmpty {
                    result(index.lookup(search), in: index)
                } else {
                    if !index.conflicts.isEmpty {
                        Section("Check against the paper copy") {
                            ForEach(index.conflicts) { entry in button(entry, in: index) }
                        }
                    }
                    Section("Choose a line to record its stickers") {
                        ForEach(index.lines.filter { !$0.needsReview }) { entry in button(entry, in: index) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .homerScreen()
            .moveSaveNotice(work)
            .navigationTitle("Mover stickers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .openSheet(item: $edit) { StickerEditor(work: work, review: $0) }
            .openSheet(isPresented: $camera) {
                StickerCamera { tag in search = tag }
            }
        }
    }

    @ViewBuilder private func result(_ outcome: StickerLookup, in index: StickerIndex) -> some View {
        switch outcome {
        case .invalid:
            Text(StickerError.invalid.localizedDescription).foregroundStyle(HomerTheme.warning)
        case .unknown(let code):
            Section("No match for \(code)") {
                Text("Check the digits and the move first. Clear the search to choose a line and record a sticker.")
            }
        case .match(let code, let row):
            Section {
                button(row, in: index)
            } header: { Text("Sticker \(code)") }
            footer: { Text("Match the item with the paper inventory. Check the physical handoff separately at the truck.") }
        case .ambiguous(let code, let rows):
            Section {
                Label("Check \(code) on the paper copy", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.warning)
                Text("There’s a duplicate, a change in quantity, a pending line or more than one version. Check the stickers before relying on a match.")
                ForEach(rows) { row in button(row, in: index) }
            }
        }
    }

    private func button(_ row: StickerLine, in index: StickerIndex) -> some View {
        Button { edit = StickerReview(row, index: index) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.name).font(.headline)
                Text(row.summary).font(.subheadline).foregroundStyle(row.needsReview ? HomerTheme.warning : HomerTheme.secondaryInk)
            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }
}

struct StickerEditor: View {
    let work: MoveWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var edit: StickerReview
    @State private var camera = false
    @State private var confirmErase = false
    @State private var problem: String?

    init(work: MoveWorkspace, review: StickerReview) {
        self.work = work
        _edit = .init(initialValue: review)
    }

    var body: some View {
        let line = edit.line
        let preview = Result { try edit.proposed(in: StickerIndex(work.board)) }
        MoveEditor(title: "Mover stickers", enabled: ready(preview), save: { try work.save(.stickers(edit)) }) {
            Section {
                Text(line.name).font(.headline)
                if line.needsReview {
                    Label("Review the paper inventory first", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(HomerTheme.warning)
                }
                if !line.collisions.isEmpty {
                    Text("Also on a different line · " + line.collisions.joined(separator: ", "))
                }
                ForEach(line.versions) { row in
                    VStack(alignment: .leading) {
                        Text("\(row.date.formatted()) · \(row.expected) on the line").font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                        Text(row.description).monospacedDigit()
                    }
                }
            } footer: {
                Text("Use only printed item stickers. Skip door or alarm codes, claim numbers and phone numbers.")
            }
            Section {
                if !line.history.isEmpty { Toggle("Clear the current assignment", isOn: $edit.clear) }
                if !edit.clear {
                    TextField("One sticker per line, e.g. A-003", text: $edit.text, axis: .vertical)
                        .lineLimit(2...7).textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .accessibilityIdentifier("sticker.entry")
                    if DataScannerViewController.isSupported {
                        Button("Read a printed sticker") { camera = true }
                    }
                }
            } footer: {
                Text("Use up to six digits, with optional letters or a color prefix. One tag per piece. New entries replace the whole list for this line.")
            }
            Section("Review") {
                switch preview {
                case .failure(let error):
                    Text(MoveWorkspace.message(error)).font(.subheadline).foregroundStyle(HomerTheme.warning)
                case .success(let tags):
                    if tags.isEmpty {
                        Text("Remove the current match. Earlier versions stay in history.")
                    } else {
                        Text("\(tags.count) of \(line.quantity) tagged").font(.subheadline)
                        Text(tags.joined(separator: ", ")).monospacedDigit()
                    }
                    if !line.needsReview && tags == line.codes {
                        Text("Already saved").font(.subheadline)
                    } else {
                        Toggle("I checked the stickers and this is the complete update", isOn: $edit.checked)
                    }
                }
            }
            if !line.history.isEmpty {
                Section {
                    Button("Erase all sticker history", role: .destructive) { confirmErase = true }
                        .confirmationDialog("Erase every sticker record for this line?", isPresented: $confirmErase, titleVisibility: .visible) {
                            Button("Erase sticker records", role: .destructive) { erase() }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("All \(line.history.count) versions will be removed from the household and synced devices. Inventory, QR labels and handoffs stay.")
                        }
                    if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
                }
            }
        }
        .openSheet(isPresented: $camera) {
            StickerCamera { tag in
                if edit.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { edit.text = tag }
                else { edit.text += "\n" + tag }
            }
        }
    }

    private func ready(_ preview: Result<[String], Error>) -> Bool {
        guard edit.checked, case .success(let tags) = preview else { return false }
        return edit.line.needsReview || tags != edit.line.codes
    }

    private func erase() {
        do {
            try work.record(.removal) {
                try work.app.store.eraseStickerHistory(edit, context: work.app.context())
            }
            dismiss()
        } catch { problem = MoveWorkspace.message(error) }
    }
}

private struct StickerCamera: View {
    let accept: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reader = LabelScanFlow()
    @State private var invalid = false
    @State private var candidate: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let candidate {
                        Text("Check every letter and leading zero against the printed number.")
                        Text(candidate).font(.largeTitle.monospacedDigit()).textSelection(.enabled)
                        Button("Use this number") { accept(candidate); close() }
                            .buttonStyle(HomerPrimaryButtonStyle())
                        Button("Scan again") {
                            self.candidate = nil
                            invalid = false
                            reader.start()
                        }.frame(minHeight: 44)
                    } else {
                        LabelReaderPanel(
                            flow: $reader, mode: .sticker,
                            guide: "Point only at the sticker. Tap the highlighted number or linear barcode.",
                            accessibility: "Read the sticker number"
                        ) { value in
                            guard candidate == nil else { return }
                            candidate = try? MoverSticker.read(value)
                            invalid = candidate == nil
                            if !invalid { reader.pause() }
                        }
                        if invalid {
                            Text("No supported sticker number here. Try another tap or type it.")
                                .foregroundStyle(HomerTheme.warning)
                        }
                        Text("Homer keeps no photo. No handoff is recorded.").font(.footnote)
                    }
                    Button("Enter by hand") { close() }.frame(minHeight: 44)
                }.frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .homerScreen()
            .navigationTitle("Read a sticker").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { close() } } }
            .onAppear { if reader.phase == .ready && candidate == nil { reader.start() } }
        }
    }

    private func close() {
        reader.pause()
        dismiss()
    }
}
