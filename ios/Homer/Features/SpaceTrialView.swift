import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// Adjust the private proposal first. The review assigns a destination
/// to each line and names the exact changes before a single transaction.
struct SpaceTrialView: View {
    let work: MoveWorkspace
    let ticket: SpaceTicket
    let saved: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: SpaceReview
    @State private var filter = ""
    @State private var reviewing = false
    @State private var saving = false
    @State private var problem: String?
    @State private var invalidated = false

    init(work: MoveWorkspace, ticket: SpaceTicket, saved: @escaping (String) -> Void) {
        self.work = work
        self.ticket = ticket
        self.saved = saved
        _draft = State(initialValue: ticket.review)
    }

    private var current: Bool {
        !invalidated && work.app.household?.id == ticket.review.householdID
            && draft.current(work.board) && work.problem == nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    if current { experiment } else { changed }
                }.homerContent()
            }
            .homerScreen()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Try a smaller load")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.accessibilityIdentifier("space.cancel")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if current && !draft.selected.isEmpty {
                    Button {
                        guard current, !reviewing else { return }
                        reviewing = true
                    } label: {
                        Text("Review \(draft.selected.count) \(draft.selected.count == 1 ? "choice" : "choices")")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("space.review")
                    .padding(.horizontal).padding(.vertical, 6)
                    .background(.bar)
                }
            }
            .navigationDestination(isPresented: $reviewing) { confirmation }
        }
        .interactiveDismissDisabled(saving)
        .alert("Couldn’t save those choices", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("OK") { problem = nil }
        } message: {
            Text($0)
        }
    }

    @ViewBuilder private var experiment: some View {
        let options = draft.suggestion
        let shown = draft
        VStack(alignment: .leading, spacing: 8) {
            Text("Home size is temporary. Item choices stay private to this trial until you review and save them.")
                .font(.subheadline)
            sizeMenu
            SpaceReadout(report: draft.comparison)
            if let caution = draft.boxCaution { Text(caution).foregroundStyle(HomerTheme.warning) }
            if ticket.shared { Text(SpaceReviewError.shared.localizedDescription).foregroundStyle(HomerTheme.warning) }
        }.homerSurface()
        if !options.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HomerSectionHeading(
                    title: "Try without these",
                    detail: "Up to three groups by estimated space impact. Only you can decide what to keep.")
                ForEach(options) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.title).font(.headline)
                        Text(row.context + " · " + row.volume)
                        if !row.clues.isEmpty { Text(row.clues.joined(separator: " · ")).font(.footnote) }
                    }.accessibilityElement(children: .combine)
                }
                Button(options.count == 1 ? "Try without this group" : "Try without \(options.count) groups") {
                    guard current, shown == draft, !reviewing else { return }
                    draft.trySuggestion()
                    announce()
                }.frame(minHeight: 44).accessibilityIdentifier("space.suggest")
            }.homerSurface()
        } else if !draft.selected.isEmpty {
            Button("Clear trial choices") {
                guard current, !reviewing, shown == draft else { return }
                draft.clear()
                announce()
            }.frame(minHeight: 44).accessibilityIdentifier("space.clear")
        }
        HomerSectionHeading(
            title: "Choose any group",
            detail: "A change covers the entire quantity. For part of a group, make separate lines in \(MoveDestination.rooms.label).")
        if draft.rows.count > 8 { SpaceFilter(text: $filter) }
        let text = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = draft.rows.filter { $0.matchesSpaceFilter(text) }
        if visible.isEmpty { Text("No matching items. Try the room or part of the name.") }
        ForEach(visible) { row in
            VStack(alignment: .leading, spacing: 8) {
                SpaceRowLabel(row: row)
                if row.blocked == nil {
                    let included = shown.selected.contains(row.id)
                    let action = row.moving ? "Try without" : "Try bringing back"
                    Button {
                        guard current, !reviewing, draft.selected.contains(row.id) == included else { return }
                        draft.include(row.id, inTrial: !included)
                        announce()
                    } label: {
                        Label(
                            included ? "In trial · Undo" : action,
                            systemImage: included ? "checkmark.circle.fill" : "circle"
                        )
                        .frame(minHeight: 44)
                    }
                    .accessibilityLabel(
                        (included ? "Undo trial change for " : action + " ") + row.title + ", " + row.context
                    )
                    .accessibilityIdentifier("space.try.\(row.number)")
                }
            }.homerSurface()
        }
    }

    private var changed: some View {
        VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: "Check the current list", detail: SpaceReviewError.changed.localizedDescription)
            Button("Back to current items") { dismiss() }.buttonStyle(HomerPrimaryButtonStyle())
        }
    }

    private var sizeMenu: some View {
        Menu {
            Button(draft.trialBand == nil ? "Use recorded size" : "Stop trying this size") {
                guard current && !reviewing else { return }
                draft.trySize(nil)
                announce()
            }
            ForEach(HomeSizeBand.allCases, id: \.self) { band in
                Button(band.displayLabel) {
                    guard current && !reviewing else { return }
                    draft.trySize(band)
                    announce()
                }
            }
        } label: {
            Label(
                draft.capacity == nil ? "Try a home size" : "Try another home size",
                systemImage: "house"
            ).frame(minHeight: 44)
        }
        .accessibilityIdentifier("space.band")
    }

    private func announce() {
        AccessibilityNotification.Announcement(draft.comparison.update).post()
    }

    private var confirmation: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                if saving {
                    ProgressView("Saving the choices…")
                } else if current {
                    review
                } else {
                    changed
                }
            }.homerContent()
        }
        .homerScreen()
        .navigationTitle("Review changes")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(saving)
    }

    @ViewBuilder private var review: some View {
        SpaceReadout(report: draft.comparison).homerSurface()
        if ticket.shared {
            Text(SpaceReviewError.shared.localizedDescription).foregroundStyle(HomerTheme.warning)
            Button("Close preview") { dismiss() }.buttonStyle(HomerPrimaryButtonStyle())
        } else {
            HomerSectionHeading(
                title: "Where will each group go?",
                detail:
                    "This saves item choices only. It won’t change the recorded home size, book a service or arrange disposal."
            )
            ForEach(draft.changed) { row in
                VStack(alignment: .leading, spacing: 9) {
                    SpaceRowLabel(row: row)
                    if row.moving {
                        choose(row)
                    } else {
                        Text("Put back on the moving list").font(.headline)
                    }
                }.homerSurface()
            }
            if draft.hasPaperwork {
                Text("Your estimates will still have the original counts. Ask for an updated written price.")
            }
            if draft.unanswered > 0 {
                Text("\(draft.unanswered) \(draft.unanswered == 1 ? "choice needs" : "choices need") a destination.")
                    .foregroundStyle(HomerTheme.warning)
            }
            let snapshot = draft
            Button("Save item choices") {
                guard current, snapshot == draft, snapshot.canSave, reviewing, !saving else { return }
                save(snapshot)
            }.disabled(!draft.canSave).buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("space.save")
        }
    }

    private func choose(_ row: SpaceReview.Row) -> some View {
        let before = draft.answers[row.id]
        return Menu {
            ForEach(SpaceReview.destinations, id: \.self) { choice in
                Button {
                    guard current, reviewing, !saving, draft.answers[row.id] == before else { return }
                    draft.choose(choice, for: row.id)
                    AccessibilityNotification.Announcement(choice.spaceTitle + " · " + row.title).post()
                } label: {
                    Label(choice.spaceTitle, systemImage: before == choice ? "checkmark" : choice.displayIcon)
                }
            }
        } label: {
            Label(before?.spaceTitle ?? "Choose a destination", systemImage: "chevron.up.chevron.down").frame(
                minHeight: 44)
        }
        .accessibilityLabel("Choose a destination for " + row.title + ", " + row.context)
        .accessibilityValue(before?.spaceTitle ?? "No choice yet")
        .accessibilityIdentifier("space.where.\(row.number)")
    }

    private func save(_ snapshot: SpaceReview) {
        saving = true
        Task {
            do {
                try await work.saveSpace(snapshot, ticket: ticket)
                let line = "Moving list updated. " + snapshot.comparison.remaining.pieces + " on the list."
                saved(line)
                dismiss()
                AccessibilityNotification.Announcement(line).post()
            } catch {
                if let reason = error as? SpaceReviewError, reason != .choices { invalidated = true }
                problem = MoveWorkspace.message(error)
            }
            saving = false
        }
    }
}
