import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// Individual home records have their own save path. Trying a home
/// size in a load comparison never opens this editor.
struct HomeSizeCard: View {
    struct Selection: Identifiable {
        let id = UUID()
        let opening: HomeSizeEdit
    }

    @Environment(\.dismiss) private var dismiss
    let work: MoveWorkspace
    let opening: HomeSizeEdit
    let saved: (String) -> Void

    @State private var ticket: HomeSizeTicket?
    @State private var draft: HomeSizeEdit
    @State private var saving = false
    @State private var issue: String?
    @State private var stale = false

    init(work: MoveWorkspace, opening: HomeSizeEdit, saved: @escaping (String) -> Void) {
        self.work = work
        self.opening = opening
        self.saved = saved
        _draft = State(initialValue: opening)
    }

    private var current: Bool {
        !stale && opening.current(work.board) && work.app.household?.id == opening.householdID && work.problem == nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    if !current && !saving {
                        HomerSectionHeading(
                            title: "Review this home again", detail: HomeSizeIssue.changed.localizedDescription)
                        Button("Close") { dismiss() }.buttonStyle(HomerPrimaryButtonStyle())
                    } else if let ticket {
                        choices(ticket)
                    } else if let issue {
                        HomerSectionHeading(title: "Couldn’t open home sizes", detail: issue)
                        Button("Try again") { Task { await prepare() } }.buttonStyle(HomerPrimaryButtonStyle())
                    } else {
                        ProgressView("Checking this home…")
                    }
                }.homerContent()
            }
            .homerScreen()
            .navigationTitle(opening.role.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.barButton(off: saving).accessibilityIdentifier("space.home.cancel")
                }
            }
        }
        .interactiveDismissDisabled(saving)
        .task { await prepare() }
        .alert("Couldn’t save this size", isPresented: .constant(issue != nil && ticket != nil), presenting: issue) {
            _ in
            Button("OK") { issue = nil }
        } message: {
            Text($0)
        }
    }

    @ViewBuilder private func choices(_ ticket: HomeSizeTicket) -> some View {
        let snapshot = draft
        VStack(alignment: .leading, spacing: 10) {
            HomerSectionHeading(
                title: "How big is your " + opening.role.place + "?",
                detail: opening.role == .origin
                    ? "Optional reference. The new home sets the space estimate for this move."
                    : "Use this many bedrooms for the space estimate at your new home.")
            Text(ticket.scope).font(.subheadline.weight(.medium))
                .accessibilityIdentifier("space.home.scope")
            if let prior = opening.recorded {
                Text("On file · " + HomeSizeEdit.bedrooms(prior.bedrooms))
                if prior.bedrooms > 4 {
                    Button {
                        guard !saving, current else { return }
                        draft.band = nil
                    } label: {
                        Text("Keep \(prior.bedrooms) bedrooms").frame(minHeight: 44)
                    }
                    .accessibilityAddTraits(draft.band == nil ? .isSelected : [])
                }
            }
            ForEach(HomeSizeBand.allCases, id: \.self) { band in
                let chosen = (draft.band?.bedrooms ?? opening.recorded?.bedrooms) == band.bedrooms
                Button {
                    guard !saving, current else { return }
                    draft.band = band
                } label: {
                    HStack {
                        Text(HomeSizeEdit.bedrooms(band.bedrooms))
                        Spacer()
                        if chosen { Image(systemName: "checkmark").accessibilityHidden(true) }
                    }.frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("space.record.\(band.bedrooms)")
            }
            if draft.band == .fourPlusBedroom {
                Text("The 4+ band records four bedrooms.").font(.footnote)
            }
        }.homerSurface().disabled(saving)
        VStack(alignment: .leading, spacing: 8) {
            HomerSectionHeading(
                title: "Storage at this home", detail: "These details don’t add volume to the estimate.")
            Toggle("Garage", isOn: $draft.garage).frame(minHeight: 44)
            Toggle("Basement or attic", isOn: $draft.basement).frame(minHeight: 44)
            Toggle("Storage unit already rented", isOn: $draft.storage).frame(minHeight: 44)
        }.homerSurface().disabled(saving)
        VStack(alignment: .leading, spacing: 8) {
            HomerEyebrow(title: opening.role.label)
            Text(draft.summary).font(.headline).accessibilityIdentifier("space.home.preview")
            if let note = draft.areaNote, let count = draft.proposed?.bedrooms {
                let estimate = HomeCapacityEstimator.comfortableCapacity(bedrooms: count)
                if let confidence = estimate.confidence {
                    Text("Rough volume by bedroom count · " + confidence.formatted(.percent) + " confidence")
                        .font(.subheadline)
                } else {
                    Text("Rough volume by bedroom count · Confidence unknown").font(.subheadline)
                }
                Text(note).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            if ticket.moveCount > 1 { Text(ticket.scope).font(.subheadline.weight(.medium)) }
            Button(ticket.saveLabel) {
                guard current, !saving, snapshot == draft, snapshot.changed else { return }
                save(snapshot, from: ticket)
            }
            .buttonStyle(HomerPrimaryButtonStyle())
            .disabled(!draft.changed || saving)
            .accessibilityIdentifier("space.home.save")
            Button(opening.recorded == nil ? "Skip for now" : "Keep current settings") { dismiss() }
                .frame(maxWidth: .infinity, minHeight: 44).disabled(saving)
                .accessibilityIdentifier("space.home.skip")
        }.homerSurface()
    }

    private func prepare() async {
        issue = nil
        do {
            let source = try await work.prepareSize(opening)
            guard !Task.isCancelled else { return }
            ticket = source
        } catch {
            guard !Task.isCancelled else { return }
            if error as? HomeSizeIssue == .changed {
                stale = true
            } else {
                issue = "Check the current move and available storage, then try again."
            }
        }
    }

    private func save(_ change: HomeSizeEdit, from ticket: HomeSizeTicket) {
        saving = true
        Task {
            do {
                try await work.saveSize(change, from: ticket)
                guard work.app.household?.id == change.householdID, work.board.move.id == change.moveID else {
                    saving = false
                    dismiss()
                    return
                }
                let text = change.role.label + " · Home size saved"
                saved(text)
                AccessibilityNotification.Announcement(text).post()
                dismiss()
            } catch {
                saving = false
                if error as? HomeSizeIssue == .changed {
                    stale = true
                    AccessibilityNotification.Announcement(HomeSizeIssue.changed.localizedDescription).post()
                } else {
                    issue = "Your changes weren’t saved. Check available storage and try again."
                }
            }
        }
    }
}
