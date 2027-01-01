import HomerContracts
import HomerDomain
import SwiftUI

/// Search is scoped to this screen. Only the chosen card constructs a
/// review with contacts, outcomes, linked papers and issue actions.
struct IncidentDirectoryView: View {
    let directory: IncidentDirectory
    let reader: ScrollViewProxy?
    let rowFocus: AccessibilityFocusState<UUID?>.Binding
    @Binding var filter: IncidentDirectory.Filter
    @Binding var reset: Bool
    let open: (UUID) -> Void
    @FocusState private var typing: Bool
    @AccessibilityFocusState private var resultFocus: Bool
    @AccessibilityFocusState private var searchFocus: Bool

    private func change<T>(_ path: WritableKeyPath<IncidentDirectory.Filter, T>) -> Binding<T> {
        Binding(
            get: { filter[keyPath: path] },
            set: { value in
                filter[keyPath: path] = value
                filter.page = 0
                reset = false
            })
    }

    var body: some View {
        let results = directory.results(filter)
        VStack(alignment: .leading, spacing: 12) {
            Text("Find an issue").font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            Text("Try Report 7, Box 12, an item or a room. Private notes aren’t searched.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            TextField("Report, item or room", text: change(\.query))
                .textFieldStyle(.roundedBorder).controlSize(.large).frame(minHeight: 44)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .focused($typing).submitLabel(.search).onSubmit { showResults() }
                .accessibilityFocused($searchFocus).accessibilityIdentifier("issues.find").id("issues.find")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { choices.fixedSize() }
                VStack(alignment: .leading) { choices }
            }
            if filter.applied {
                Button("Clear search and filters") {
                    filter = .init()
                    reset = false
                    searchFocus = true
                }.frame(minHeight: 44).accessibilityIdentifier("issues.clear")
            }
            if reset {
                Text("Showing all issues so you can find the updated report.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            Text(verbatim: results.description).font(.headline)
                .accessibilityFocused($resultFocus)
                .accessibilityIdentifier("issues.results").id("issues.results")
            if results.count == 0 {
                Text("Try a different number, type or status.")
            }
            ForEach(results.rows) { row in
                Divider()
                entry(row)
            }
            if results.pages > 1 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { turns(results).fixedSize() }
                    VStack(alignment: .leading) { turns(results) }
                }
                Button("Back to search") {
                    reader?.scrollTo("issues.find", anchor: .top)
                    searchFocus = true
                    typing = true
                }.frame(minHeight: 44)
            }
        }
        .homerSurface()
    }

    @ViewBuilder private var choices: some View {
        Picker("Type", selection: change(\.kind)) {
            Text("All issues").tag(IncidentDirectory.Kind?.none)
            ForEach(IncidentDirectory.Kind.allCases, id: \.self) { kind in
                Text(kind.label).tag(Optional(kind))
            }
        }.pickerStyle(.menu).frame(minHeight: 44).accessibilityIdentifier("issues.type")
        Picker("Status", selection: change(\.state)) {
            Text("All statuses").tag(MoveIssueUpdatedState?.none)
            Text("Open").tag(Optional(MoveIssueUpdatedState.open))
            Text("Submitted").tag(Optional(MoveIssueUpdatedState.submitted))
            Text("Resolved").tag(Optional(MoveIssueUpdatedState.resolved))
        }.pickerStyle(.menu).frame(minHeight: 44).accessibilityIdentifier("issues.status")
    }

    private func entry(_ row: IncidentDirectory.Row) -> some View {
        Button {
            typing = false
            open(row.id)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: row.label + " · " + row.state.rawValue.capitalized)
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    Text(verbatim: row.title).font(.headline).foregroundStyle(HomerTheme.ink)
                    if !row.room.isEmpty { Text(verbatim: row.room).font(.subheadline) }
                    Text(verbatim: "Recorded " + row.recorded.formatted(date: .abbreviated, time: .shortened))
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("issues.show")
        .accessibilityFocused(rowFocus, equals: row.id).id(row.id)
    }

    @ViewBuilder private func turns(_ current: IncidentDirectory.Results) -> some View {
        if current.filter.page > 0 {
            Button("Previous reports") {
                filter.page = current.filter.page - 1
                reset = false
                showResults()
            }.frame(minHeight: 44).accessibilityIdentifier("issues.previous")
        }
        if current.filter.page + 1 < current.pages {
            Button("Next reports") {
                filter.page = current.filter.page + 1
                reset = false
                showResults()
            }.frame(minHeight: 44).accessibilityIdentifier("issues.next")
        }
    }

    private func showResults() {
        typing = false
        reader?.scrollTo("issues.results", anchor: .top)
        resultFocus = true
    }
}
