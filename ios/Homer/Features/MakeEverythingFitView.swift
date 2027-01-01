import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// Read a current list on entry and on return from a sheet. Menu actions
/// always belong to the ticket that supplied their numbered line.
struct MakeEverythingFitView: View {
    let work: MoveWorkspace
    @State private var ticket: SpaceTicket?
    @State private var trial: SpaceTicket?
    @State private var asking: SpaceTicket?
    @State private var packing: ItemProjection?
    @State private var loading = false
    @State private var saving = false
    @State private var editingSize: HomeSizeCard.Selection?
    @State private var notice: String?
    @State private var failure: String?
    @State private var search = ""

    var body: some View {
        let stale = ticket?.review.current(work.board) == false
        ScrollView {
            LazyVStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                if let ticket, !stale {
                    contents(ticket)
                } else if let failure {
                    HomerSectionHeading(title: "Reopen the list", detail: failure)
                    Button("Try again") { Task { await load() } }
                        .buttonStyle(HomerPrimaryButtonStyle())
                } else {
                    ProgressView("Checking the current list…")
                }
            }.homerContent()
        }
        .homerScreen()
        .navigationTitle("Make everything fit")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: stale) { if ticket == nil || stale { await load() } }
        .task { await work.observe() }
        .openSheet(item: $trial, onDismiss: { Task { await load() } }) { original in
            SpaceTrialView(work: work, ticket: original) { message in
                notice = message
            }
        }
        .openSheet(item: $editingSize, onDismiss: { Task { await load() } }) { selection in
            HomeSizeCard(work: work, opening: selection.opening) { message in
                notice = message
            }
        }
        .openSheet(item: $asking) { source in
            DraftSheet(
                title: "Update the estimate", text: SpaceReview.followUp,
                current: source.review.current(work.board) && work.problem == nil,
                note:
                    "Check the current list with your mover. This draft includes no inventory details or quoted prices."
            )
        }
        .openSheet(item: $packing) { item in
            PackingGuidanceSheet(item: item, moveId: work.board.move.id)
        }
        .moveAlert(work)
    }

    private func load() async {
        guard !loading, !saving, trial == nil, editingSize == nil else { return }
        loading = true
        defer { loading = false }
        do {
            let current = try await work.prepareSpace()
            ticket = current
            failure = nil
        } catch {
            failure = MoveWorkspace.message(error)
        }
    }

    private func active(_ source: SpaceTicket) -> Bool {
        !loading && !saving && trial == nil && editingSize == nil && asking == nil && packing == nil
            && source.id == ticket?.id
            && source.review.current(work.board) && work.problem == nil
    }

    private func homeSizes(_ ticket: SpaceTicket) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                Text(
                    "Both sizes are optional. The moving list uses the bedroom estimate for the new home. Check the actual rooms before deciding."
                )
                .font(.subheadline)
                ForEach(HomeSizeEdit.Role.allCases, id: \.self) { role in
                    Button {
                        guard active(ticket) else { return }
                        do {
                            editingSize = HomeSizeCard.Selection(opening: try HomeSizeEdit(work.board, role: role))
                        } catch {
                            work.problem = HomeSizeIssue.changed.localizedDescription
                        }
                    } label: {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(role.label).font(.headline)
                                Text(role.summary(on: work.board)).font(.subheadline)
                            }.fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Image(systemName: "pencil").accessibilityHidden(true)
                        }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityHint("Review the size of your " + role.place)
                    .accessibilityIdentifier("space.home." + role.rawValue)
                }
            }.padding(.top, 8)
        } label: {
            Label("Home sizes", systemImage: "house").font(.headline).frame(minHeight: 44)
        }
        .homerSurface()
        .disabled(loading || saving)
        .accessibilityElement(children: .contain).accessibilityIdentifier("space.size")
    }

    @ViewBuilder private func contents(_ current: SpaceTicket) -> some View {
        let list = current.review
        let report = list.comparison
        if let notice {
            Label(notice, systemImage: "checkmark").font(.subheadline.weight(.medium))
                .accessibilityIdentifier("space.status")
        }
        VStack(alignment: .leading, spacing: 10) {
            SpaceReadout(report: report)
            if let caution = list.boxCaution { Text(caution).font(.subheadline).foregroundStyle(HomerTheme.warning) }
            if list.ready {
                Button {
                    guard active(current) else { return }
                    trial = current
                } label: {
                    Label("Try a smaller load", systemImage: "rectangle.on.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("space.try")
                .disabled(loading || saving)
                Text("Compare different items and home sizes first. Choose what to save after you see the result.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        }.homerSurface()
        if list.ready {
            homeSizes(current)
        }
        if current.shared {
            Text(SpaceReviewError.shared.localizedDescription).foregroundStyle(HomerTheme.warning)
        } else if !list.ready {
            Text(SpaceReviewError.closed.localizedDescription).foregroundStyle(HomerTheme.warning)
        }
        if report.setAside.lines > 0 || (list.hasPaperwork && notice != nil) {
            VStack(alignment: .leading, spacing: 8) {
                if report.setAside.lines > 0 {
                    HomerSectionHeading(title: "Set aside · " + report.setAside.volume, detail: report.setAside.pieces)
                    Text(report.setAside.basis).font(.footnote)
                }
                if list.hasPaperwork {
                    Text(
                        "An earlier estimate can still include items you set aside. Confirm the updated list and price in writing."
                    )
                    Button("Draft an update for a mover") {
                        guard active(current) else { return }
                        asking = current
                    }.frame(minHeight: 44).accessibilityIdentifier("space.ask")
                }
            }.homerSurface()
        }
        let filter = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = list.rows.filter { $0.matchesSpaceFilter(filter) }
        let moving = visible.filter(\.moving)
        let held = visible.filter { !$0.moving }
        if list.rows.count > 8 || !search.isEmpty {
            SpaceFilter(text: $search)
        }
        if visible.isEmpty {
            Text(list.rows.isEmpty ? "No items on this list." : "No matching items. Try the room or part of the name.")
        }
        if !held.isEmpty {
            DisclosureGroup("Set aside · \(held.count) \(held.count == 1 ? "line" : "lines")") {
                ForEach(held) { row in single(row, on: current) }
            }.frame(minHeight: 44).accessibilityIdentifier("space.aside")
        }
        if !moving.isEmpty {
            HomerSectionHeading(
                title: "Ranked by space impact",
                detail:
                    "Volume comes first, with extra weight for storage rooms, possible repeats and guest or spare labels. Only you know what’s worth keeping."
            )
            Text(
                "Each menu changes the whole line now. Put a group back under Set aside. No sale, pickup or donation is arranged."
            )
            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            ForEach(moving) { row in single(row, on: current) }
        }
    }

    private func single(_ row: SpaceReview.Row, on source: SpaceTicket) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SpaceRowLabel(row: row)
            if row.blocked == nil && !source.shared {
                if row.moving {
                    Menu {
                        ForEach(SpaceReview.destinations, id: \.self) { choice in
                            Button {
                                choose(row, choice, on: source)
                            } label: {
                                Label(choice.spaceTitle, systemImage: choice.displayIcon)
                            }
                        }
                    } label: {
                        Label("Set aside this group", systemImage: "chevron.up.chevron.down").frame(minHeight: 44)
                    }
                    .accessibilityLabel("Set aside " + row.title + ", " + row.context)
                    .accessibilityIdentifier("space.change.\(row.number)")
                } else {
                    Button {
                        choose(row, .move, on: source)
                    } label: {
                        Label("Put back on moving list", systemImage: "arrow.uturn.backward").frame(minHeight: 44)
                    }
                    .accessibilityLabel("Put back " + row.title + ", " + row.context)
                    .accessibilityIdentifier("space.restore.\(row.number)")
                }
            }
            if row.moving {
                Button("How to pack this") {
                    guard active(source) else { return }
                    packing = row.item
                }
                .buttonStyle(.bordered).frame(minHeight: 44)
                .accessibilityLabel("How to pack " + row.title)
            }
        }.disabled(saving || loading).homerSurface()
    }

    private func choose(_ row: SpaceReview.Row, _ choice: ItemDisposition, on source: SpaceTicket) {
        guard active(source) else { return }
        var update = source.review
        update.include(row.id, inTrial: true)
        if row.moving { update.choose(choice, for: row.id) }
        guard update.canSave && update.answers == [row.id: choice] else { return }
        saving = true
        let message =
            row.moving ? "Group set aside. You can put it back from Set aside." : "Group returned to the moving list."
        Task {
            do {
                try await work.saveSpace(update, ticket: source)
                notice = message
                AccessibilityNotification.Announcement(message).post()
            } catch { work.problem = MoveWorkspace.message(error) }
            saving = false
            await load()
        }
    }
}

extension ItemDisposition {
    var spaceTitle: String {
        switch self {
        case .storage: "Store separately"
        case .discard: "Discard before moving"
        case .move: "Take it"
        case .undecided: "Moving for now"
        default: displayName
        }
    }
}

extension SpaceReview.Row {
    func matchesSpaceFilter(_ text: String) -> Bool {
        text.isEmpty || item.label.localizedCaseInsensitiveContains(text) || room.localizedCaseInsensitiveContains(text)
            || String(number) == text
    }
}

struct SpaceFilter: View {
    @Binding var text: String
    var body: some View {
        HStack {
            TextField("Item, room or line number", text: $text).textFieldStyle(.roundedBorder)
                .autocorrectionDisabled().frame(minHeight: 44).accessibilityIdentifier("space.filter")
            if !text.isEmpty {
                Button("Clear") { text = "" }.frame(minHeight: 44)
            }
        }
    }
}

struct SpaceRowLabel: View {
    let row: SpaceReview.Row
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HomerEyebrow(title: row.context)
            Text(row.title).font(.headline)
            Text(row.volume + " · " + row.item.disposition.spaceTitle).monospacedDigit()
            Text(row.basis).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            if let reason = row.blocked {
                Text(reason).font(.subheadline).foregroundStyle(HomerTheme.warning)
            } else if !row.clues.isEmpty {
                Text(row.clues.joined(separator: " · ")).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        }.fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
    }
}

struct SpaceReadout: View {
    let report: SpaceReview.Comparison
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HomerEyebrow(title: report.home)
            HomerSectionHeading(
                title: report.remaining.volume,
                detail: (report.trial ? "Would move · " : "Moving · ") + report.remaining.pieces)
            if let verdict = report.after {
                Text(verdict.headline).font(.headline)
                    .foregroundStyle(verdict.verdict == .comfortable ? HomerTheme.ink : HomerTheme.warning)
            }
            if report.trial {
                Text("Moving now · " + report.current.volume)
                if report.leaving.lines > 0 { Text("Would leave out · " + report.leaving.volume) }
                if report.returning.lines > 0 { Text("Would bring back · " + report.returning.volume) }
            }
            if let capacity = report.capacity { Text(capacity).font(.subheadline) }
            Text(report.coverage).font(.subheadline)
            DisclosureGroup("How to read this estimate") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(report.remaining.basis)
                    if let verdict = report.after {
                        Text("At the midpoints · " + verdict.share + " of estimated capacity")
                    }
                    Text(SpaceReview.Comparison.note)
                }.font(.footnote).padding(.top, 8)
            }.frame(minHeight: 44)
        }.fixedSize(horizontal: false, vertical: true)
    }
}
