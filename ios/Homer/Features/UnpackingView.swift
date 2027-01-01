import HomerDomain
import SwiftUI

private struct UnpackingStart: Identifiable {
    let id = UUID()
    let move: MoveProjection
    let query: String
}

/// The link stays mounted after a successful count removes the last match.
/// Keep the query in this presentation, out of the household event stream.
struct UnpackingLink: View {
    let work: MoveWorkspace
    var query = ""
    var matches: Int? = nil
    var offLoad = false
    @State private var start: UnpackingStart?

    var body: some View {
        VStack(alignment: .leading) {
            if matches != 0 {
                Button {
                    start = .init(move: work.board.move, query: query)
                } label: {
                    Label(title, systemImage: "shippingbox")
                        .frame(minHeight: 44).multilineTextAlignment(.leading)
                }
                .accessibilityHint("Find a carton or count pieces in this delivery")
                .accessibilityIdentifier(matches == nil ? "unpack.open" : "home.unchecked")
            }
        }
        .openSheet(item: $start) {
            UnpackingView(work: work, start: $0)
        }
    }

    private var title: String {
        guard let matches else { return "Unpack and check" }
        if offLoad { return matches == 1 ? "Review 1 line kept off the load" : "Review \(matches) lines kept off the load" }
        return matches == 1 ? "1 match still to check" : "\(matches) matches still to check"
    }
}

private struct UnpackingView: View {
    let work: MoveWorkspace
    let start: UnpackingStart
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let board = work.board
        NavigationStack {
            Group {
                if work.app.household?.id != start.move.householdId || board.move != start.move {
                    Text("This move changed. Close the list and reopen it from the current household.").homerContent()
                } else if !board.stage.isArrival {
                    Text("Go to delivery to check arrivals. Your earlier counts stay on the move.").homerContent()
                } else {
                    UnpackingResults(work: work, index: UnpackingIndex(board), initial: start.query)
                }
            }
            .homerScreen()
            .navigationTitle("Unpack")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("unpack.done")
                }
                ToolbarItem(placement: .topBarTrailing) { TruckGuideShortcut(work: work) }
            }
            .moveAlert(work)
        }
    }
}

private struct UnpackingResults: View {
    let work: MoveWorkspace
    let index: UnpackingIndex
    @State private var query: String
    @State private var sticker = false
    @State private var filter: UnpackingIndex.Filter
    @State private var separate: SeparateReview?
    @State private var condition: ConditionReview?
    @State private var inspection: BoxInspection?
    @FocusState private var searching: Bool

    init(work: MoveWorkspace, index: UnpackingIndex, initial: String) {
        self.work = work
        self.index = index
        _query = .init(initialValue: initial)
        _filter = .init(initialValue: index.initialFilter(for: initial))
    }

    var body: some View {
        let results = index.find(query, filter: filter, sticker: sticker)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                    HomerSectionHeading(title: index.summary)
                    if !index.empty {
                        controls.id("unpack.top")
                        DisclosureGroup("Delivery totals") {
                            counts(index.items, title: index.estimated ? "Pieces · estimated list" : "Pieces")
                            counts(index.boxes, title: "Boxes")
                            Text("Damaged pieces count as received. A box and its contents need separate checks.")
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        }.frame(minHeight: 44)
                        Divider()
                    }
                    Text(verbatim: results.summary).font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("unpack.results")
                    if results.hasHiddenSeparate {
                        Button("See matching lines kept off the load") { filter = .separate }
                            .frame(minHeight: 44).accessibilityIdentifier("unpack.separate")
                    }
                    if results.showAll {
                        Button("Show all matching lines") { filter = .all }
                            .frame(minHeight: 44).accessibilityIdentifier("unpack.showAll")
                    }
                    LazyVStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        ForEach(Array(results.rows.enumerated()), id: \.element.id) { position, row in
                            UnpackingLine(row: row, number: position + 1) { inside in
                                open(row, inside: inside)
                            }
                            Divider()
                        }
                    }
                }.homerContent()
            }
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                if !index.empty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            proxy.scrollTo("unpack.top", anchor: .top)
                            searching = true
                        } label: {
                            Image(systemName: "magnifyingglass").frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel("Return to search")
                    }
                }
            }
        }
        .openSheet(item: $separate) { SeparateArrivalSheet(work: work, review: $0) }
        .openSheet(item: $condition) { ConditionSheet(work: work, review: $0) }
        .openSheet(item: $inspection) { InspectionSheet(work: work, review: $0) }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HStack {
                TextField(sticker ? "Exact sticker, including zeros" : "Box 2, lamp or room", text: $query)
                    .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .submitLabel(.search).focused($searching)
                    .accessibilityLabel(sticker ? "Mover sticker" : "Search by name, room or number")
                    .accessibilityIdentifier("unpack.query")
                if !query.isEmpty {
                    Button {
                        query = ""
                        searching = true
                    } label: {
                        Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                    }.accessibilityLabel("Clear search").accessibilityIdentifier("unpack.clear")
                }
            }
            if index.hasStickers || sticker {
                Toggle("Find a mover sticker", isOn: $sticker)
                    .frame(minHeight: 44).accessibilityIdentifier("unpack.sticker")
                    .onChange(of: sticker) {
                        query = ""
                        searching = true
                    }
            }
            Picker("Show", selection: $filter) {
                ForEach(UnpackingIndex.Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.menu).frame(minHeight: 44).accessibilityIdentifier("unpack.filter")
        }
    }

    private func counts(_ total: CargoCount, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(.subheadline.bold())
            Text(verbatim: total.unpackingSummary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
    }

    private func open(_ row: UnpackingIndex.Row, inside: Bool) {
        searching = false
        do {
            try work.refresh()
            guard work.app.household?.id == work.board.move.householdId else { throw CountError.stale }
            if inside {
                inspection = try index.inspect(row, on: work.board)
            } else if row.reviewSeparate {
                separate = try index.separateReview(row, on: work.board)
            } else {
                condition = try index.review(row, on: work.board)
            }
        } catch { work.problem = MoveWorkspace.message(error) }
    }
}

private struct UnpackingLine: View {
    let row: UnpackingIndex.Row
    let number: Int
    let open: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Text(verbatim: row.title).font(.headline).accessibilityAddTraits(.isHeader)
            if let note = row.labelNote { Text(verbatim: note).font(.subheadline) }
            if let current = row.currentRoom, current != row.originalRoom {
                Text(verbatim: "Now in \(current)").font(.subheadline)
                Text(verbatim: "Originally \(row.originalRoom)").font(.footnote).foregroundStyle(
                    HomerTheme.secondaryInk)
            } else {
                Text(verbatim: row.originalRoom).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            Text(verbatim: row.condition).foregroundStyle(row.report ? HomerTheme.warning : HomerTheme.ink)
            if row.fragile { Label("Fragile", systemImage: "wineglass").foregroundStyle(HomerTheme.warning) }
            if row.estimated { Text("Estimated quantity. Count the pieces.").font(.footnote) }
            if row.stickerReview {
                Label("Check the sticker assignments at the truck.", systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            InspectionStickers(codes: row.stickers)
            if let warning = row.warning {
                Text(verbatim: warning).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            if row.unavailable > 0 {
                Text(
                    verbatim: row.unavailable == 1
                        ? "1 link outside this load." : "\(row.unavailable) links outside this load."
                )
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            if row.pendingInside > 0 {
                Label(
                    row.pendingInside == 1
                        ? "1 linked piece unchecked" : "\(row.pendingInside) linked pieces unchecked",
                    systemImage: "checklist"
                ).font(.subheadline.weight(.semibold))
            }
            ForEach(row.links.prefix(3)) { link($0) }
            if row.links.count > 3 {
                DisclosureGroup("More links (\(row.links.count - 3))") {
                    ForEach(row.links.dropFirst(3)) { link($0) }
                }
            }
            if let inside = row.contents {
                Button {
                    open(true)
                } label: {
                    Label("Check contents of \(inside.title)", systemImage: "shippingbox")
                        .multilineTextAlignment(.leading).frame(minHeight: 44)
                }.accessibilityHint(row.title).accessibilityIdentifier("unpack.contents.\(number)")
            }
            Button {
                open(false)
            } label: {
                Label(row.reviewAction, systemImage: row.reviewSeparate ? "house" : row.carton ? "shippingbox" : "list.number")
                    .frame(minHeight: 44).multilineTextAlignment(.leading)
            }.accessibilityHint(row.title).accessibilityIdentifier("unpack.review.\(number)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
    }

    private func link(_ link: UnpackingIndex.Link) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: "Listed in \(link.title)").font(.subheadline.weight(.semibold))
            Text(verbatim: "\(link.room) · \(link.delivery)").font(.footnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
