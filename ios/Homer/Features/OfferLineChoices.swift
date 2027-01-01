import HomerDomain
import SwiftUI

/// Show exceptions before the happy path. Each bucket carries the
/// original line identity even after mapping a row moves it elsewhere.
struct OfferLineChoices: View {
    let work: MoveWorkspace
    @State var review: OfferListReview
    let original: OfferListSource?
    let back: () -> Void
    let apply: (OfferListReview) throws -> Void

    private enum Part: String, CaseIterable {
        case different = "Count gaps"
        case unused = "Unused mover lines"
        case open = "Unchecked on my list"
        case same = "Same count"
        func count(_ list: OfferListSummary) -> Int {
            switch self {
            case .different: list.gaps.count
            case .unused: list.unused.count
            case .open: list.open.count
            case .same: list.same.count
            }
        }
    }
    private enum Detail: Identifiable {
        case assign(OfferRow)
        case source(OfferRow)
        case confirm
        var id: String {
            switch self {
            case .assign(let row): "assign-\(row.id)"
            case .source(let row): "source-\(row.id)"
            case .confirm: "confirm"
            }
        }
    }

    @State private var group: Part?
    @State private var sheet: Detail?
    @State private var edited = false
    @State private var discard = false
    @State private var search = ""
    @State private var problem: String?

    var body: some View {
        let list = review.summary
        let part = group ?? Part.allCases.first { $0.count(list) > 0 } ?? .unused
        ScrollViewReader { proxy in
            Form {
                Section {
                    Text("\(list.changes.count) proposed · \(list.gaps.count) different · \(list.open.count) unchecked")
                        .font(.headline).monospacedDigit()
                        .id("start")
                    if review.kind != .paste {
                        Label(
                            "Check the original for missed rows, scan errors, exclusions and repeats. These lines are suggestions.",
                            systemImage: "doc.text.magnifyingglass"
                        )
                        .font(.subheadline)
                    }
                    if list.unused.count > 0 {
                        Text("\(list.unused.count) mover lines left out. Check whether any belong on your list.")
                            .font(.subheadline).foregroundStyle(HomerTheme.warning)
                    }
                    Picker(
                        "Show",
                        selection: Binding(
                            get: { part },
                            set: {
                                group = $0
                                search = ""
                            })
                    ) {
                        ForEach(Part.allCases, id: \.self) { choice in
                            Text("\(choice.rawValue) · \(choice.count(list))").tag(choice)
                        }
                    }.accessibilityIdentifier("scope.show")
                    if part.count(list) > 8 || !search.isEmpty {
                        TextField("Search these lines", text: $search)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("scope.search")
                    }
                }
                Section {
                    entries(part, list)
                } header: {
                    Text(part.rawValue)
                } footer: {
                    Text(
                        "Only empty fields can receive counts. Clear an earlier answer in the comparison if you want to replace it."
                    )
                }
                if part.count(list) > 8 {
                    Button("Back to filters") { proxy.scrollTo("start", anchor: .top) }
                }
            }
            .scrollDismissesKeyboard(.interactively).scrollContentBackground(.hidden).homerScreen()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) {
                if list.changes.isEmpty {
                    Text("Choose a line or mark a verified omission first.").font(.footnote)
                }
                Button(list.changes.count == 1 ? "Check 1 proposed count" : "Check \(list.changes.count) proposed counts") { sheet = .confirm }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .disabled(list.changes.isEmpty)
                    .accessibilityIdentifier("scope.check")
            }.padding(.horizontal).padding(.vertical, 8).background(.regularMaterial)
        }
        .navigationTitle("Review counts").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Source") { if edited { discard = true } else { back() } }
                    .accessibilityIdentifier("scope.source")
            }
        }
        .confirmationDialog(
            "Discard these choices and return to the source?", isPresented: $discard, titleVisibility: .visible
        ) {
            Button("Return to source", role: .destructive, action: back)
            Button("Keep reviewing", role: .cancel) {}
        }
        .alert("Check the count", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("OK") { problem = nil }
        } message: {
            Text($0)
        }
        .openSheet(item: $sheet) { detail in
            switch detail {
            case .assign(let row):
                OfferTargetChooser(row: row, review: review) { id in
                    sheet = nil
                    assign(row, to: id)
                }
            case .source(let row):
                if let original, let page = row.page {
                    OriginalPDFSheet(
                        work: work, documentID: original.id, page: page, excerpt: row.text, digest: original.digest)
                }
            case .confirm:
                ConfirmOfferCounts(review: review, commit: apply)
            }
        }
    }

    @ViewBuilder private func entries(_ part: Part, _ list: OfferListSummary) -> some View {
        if part.count(list) == 0 {
            Text("Nothing in this group. Choose another group above.")
        } else {
            switch part {
            case .different, .same:
                let rows = (part == .different ? list.gaps : list.same).filter { change in
                    visible(change.title) || change.lines.contains(where: { visible($0.text) })
                }
                if rows.isEmpty { noMatches }
                ForEach(rows) { change in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(change.title).font(.headline)
                        if change.absent {
                            Button("Undo omission") { omit(change.target) }
                            .accessibilityLabel("Undo omission for " + change.target.name)
                                .frame(minHeight: 44)
                        }
                        ForEach(change.lines) { row in
                            line(row)
                            Button("Leave this line out") { assign(row, to: nil) }
                                .accessibilityLabel("Leave out \(row.summary), \(row.place)")
                                .frame(minHeight: 44)
                        }
                    }.buttonStyle(.borderless)
                }
            case .unused:
                let rows = list.unused.filter { visible($0.row.text) || visible($0.row.summary) }
                if rows.isEmpty { noMatches }
                ForEach(rows) { skipped in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(skipped.reason.message).foregroundStyle(HomerTheme.warning)
                        line(skipped.row)
                    }.buttonStyle(.borderless)
                }
            case .open:
                let rows = list.open.filter { visible($0.name) }
                if rows.isEmpty { noMatches }
                ForEach(rows) { target in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(target.name).font(.headline)
                        Text(target.plan)
                        if target.isCartonTotal {
                            Text("Use a mover’s line or enter the number of boxes in the comparison.").font(.footnote)
                        } else {
                            Button("I checked the whole list. Record 0.") { omit(target) }
                                .frame(minHeight: 44)
                                .accessibilityLabel("I checked the whole list. Record zero for \(target.name)")
                        }
                    }.buttonStyle(.borderless)
                }
            }
        }
    }

    private var noMatches: some View { Button("No results. Clear search") { search = "" } }
    private func visible(_ value: String) -> Bool { search.isEmpty || value.localizedStandardContains(search) }

    @ViewBuilder private func line(_ row: OfferRow) -> some View {
        if let page = row.page, original != nil {
            Button {
                sheet = .source(row)
            } label: {
                Label("See original · \(row.place)", systemImage: "doc.text.magnifyingglass")
                    .frame(minHeight: 44)
            }.accessibilityIdentifier("scope.page.\(page)")
        } else {
            Text(row.place).font(.caption)
        }
        Text(verbatim: row.text).font(.body).textSelection(.enabled)
        if row.issue == nil {
            Button(review.links[row.id] == nil ? "Choose a match" : "Change match") { sheet = .assign(row) }
                .frame(minHeight: 44)
                .accessibilityLabel((review.links[row.id] == nil ? "Choose a match" : "Change match") + ", " + row.place + ", " + row.summary)
                .accessibilityIdentifier("scope.choose.\(row.id)")
        }
    }

    private func assign(_ row: OfferRow, to id: String?) {
        do {
            try review.connect(row.id, to: id)
            edited = true
        } catch { problem = MoveWorkspace.message(error) }
    }

    private func omit(_ target: OfferListTarget) {
        do {
            try review.omit(target.id)
            edited = true
        } catch { problem = MoveWorkspace.message(error) }
    }
}

private struct OfferTargetChooser: View {
    let row: OfferRow
    let review: OfferListReview
    let choose: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let options = review.choices(for: row).filter { query.isEmpty || $0.name.localizedStandardContains(query) }
        NavigationStack {
            List {
                Section(row.place) {
                    Text(row.summary).font(.headline)
                    Text("Pick the same item on your list. Each loose item can use only one count.")
                }
                Section("Available on your list") {
                    if options.isEmpty {
                        Text("No available match. Check your search or clear the other count first.")
                    }
                    ForEach(options) { target in
                        Button {
                            choose(target.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                if review.links[row.id] == target.id {
                                    Label(target.name, systemImage: "checkmark").font(.headline)
                                } else {
                                    Text(target.name).font(.headline)
                                }
                                Text(target.plan).font(.subheadline)
                            }.frame(minHeight: 44)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .searchable(text: $query, prompt: "Item or room")
            .navigationTitle("Match a count").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }.privacySensitive()
    }
}

private struct ConfirmOfferCounts: View {
    @State var review: OfferListReview
    let commit: (OfferListReview) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var errorText: String?
    @State private var finished = false

    var body: some View {
        let list = review.summary
        NavigationStack {
            Form {
                Section {
                    Text(
                        "Fill \(list.changes.count) empty fields. \(list.open.count) will stay unchecked. \(list.unused.count) mover lines won’t be used."
                    )
                    Text(
                        "Review the counts in the form, then save. Your own quantities and the offer price stay the same."
                    )
                    .font(.footnote)
                }
                if !list.gaps.isEmpty {
                    Section("Different or missing") {
                        ForEach(list.gaps) { change in Text(change.title) }
                    }
                }
                if list.cartonLines > 1 {
                    Section("Multiple carton lines") {
                        ForEach(list.changes.first(where: { $0.target.isCartonTotal })?.lines ?? []) { row in
                            Text(row.place + " · " + row.summary)
                        }
                        Toggle(
                            "These are separate groups. I left out totals and duplicate lines.", isOn: $review.combined
                        )
                        .accessibilityIdentifier("scope.separate")
                    }
                }
                if !list.same.isEmpty {
                    Section {
                        DisclosureGroup("Same count · \(list.same.count)") {
                            ForEach(list.same) { change in Text(change.title) }
                        }
                    }
                }
                Section {
                    Toggle("I checked these counts against this version of the written offer.", isOn: $review.approved)
                        .accessibilityIdentifier("scope.checked")
                    Button("Apply to empty fields") {
                        guard !finished else { return }
                        do {
                            try commit(review)
                            finished = true
                        } catch { errorText = MoveWorkspace.message(error) }
                    }
                    .disabled(finished || !review.approved || (list.cartonLines > 1 && !review.combined))
                    .accessibilityIdentifier("scope.apply")
                }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("Confirm counts").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back") { dismiss() } } }
            .alert("Couldn’t apply these counts", isPresented: .constant(errorText != nil), presenting: errorText) {
                _ in
                Button("OK") { errorText = nil }
            } message: {
                Text($0)
            }
        }
        .privacySensitive()
    }
}
