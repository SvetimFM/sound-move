import Foundation
import HomerDomain
import SwiftUI

/// "Multiple households found" (docs/briefs/testflight-document-sync-and-household-setup.md): a
/// chooser with enough to tell the households apart - created date, the destination city or move
/// date of the latest move when readable, and the number of rooms or documents
/// (`HouseholdSummaryBuilder`, in HomerData/HomerDomain). Choosing one adopts it and syncs; the
/// others stay untouched in iCloud - this view never merges or deletes anything itself, and
/// neither does anything it calls (`AppEnvironment.adoptHousehold`).
struct HouseholdChooserView: View {
    @Environment(AppEnvironment.self) private var environment
    let householdIds: [UUID]

    @State private var choices: [HouseholdChoice] = []
    @State private var isLoading = true
    @State private var isAdopting = false
    @State private var choiceFailed = false
    /// Fix round 1 (M3, security review): a real, explicit, confirmed switch - set only while
    /// the "use the household from iCloud" confirmation is up; `adoptHousehold` never runs
    /// without it.
    @State private var pendingAdoptionTarget: UUID?

    private var localHouseholdId: UUID? {
        householdIds.first { environment.isThisDevicesLocalHousehold($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                VStack(alignment: .leading, spacing: 12) {
                    HomerEyebrow(title: "iCloud has more than one")
                    Text("Which household is this?")
                        .font(HomerTheme.display)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Choose the one to keep using on this device. The others stay exactly as they are in iCloud.")
                        .font(.subheadline)
                        .foregroundStyle(HomerTheme.secondaryInk)
                }

                PublicHelpButton()
                QuickMoverButtons()
                MovingHelpButton()
                if choiceFailed {
                    Text("Couldn’t confirm that choice. Check your Apple Account and storage, then reopen Sound Move to refresh the list. Keep original documents and photos.")
                        .foregroundStyle(HomerTheme.warning)
                }

                if isLoading {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: 12) {
                        // Fix round 1 (M3): this device's own local household, labeled plainly,
                        // always first - never silently merged with, or hidden behind, a remote
                        // one.
                        if let localHouseholdId {
                            thisDeviceRow(householdId: localHouseholdId)
                        }
                        ForEach(choices, id: \.householdId) { choice in
                            householdRow(choice)
                        }
                    }
                }
            }
            .homerContent()
        }
        .homerScreen()
        .disabled(isAdopting)
        .task {
            choices = await environment.multipleHouseholdChoices()
            isLoading = false
            #if DEBUG
            // Fix round 1 (M3): opens the "use the household from iCloud" confirmation for a
            // screenshot - no UI automation in this environment to tap a row by hand (the same
            // reason every other `--homer-screenshot-*` flag in this app does this).
            if ProcessInfo.processInfo.arguments.contains("--homer-screenshot-household-switch-confirm"), let firstChoice = choices.first {
                pendingAdoptionTarget = firstChoice.householdId
            }
            #endif
        }
        // Fix round 1 (M3): plainly says this device's not-yet-synced household will be removed
        // from this device, with its counts - never a silent merge, and never fires without the
        // owner explicitly tapping "Use this household" below.
        .confirmationDialog(
            "Use the household from iCloud?",
            isPresented: Binding(get: { pendingAdoptionTarget != nil }, set: { if !$0 { pendingAdoptionTarget = nil } }),
            titleVisibility: .visible,
        ) {
            Button("Use this household", role: .destructive) {
                guard let target = pendingAdoptionTarget else { return }
                pendingAdoptionTarget = nil
                Task {
                    isAdopting = true
                    await environment.adoptHousehold(target)
                    if case .multipleHouseholdsFound = environment.householdLookupStatus { choiceFailed = true }
                    isAdopting = false
                }
            }
            Button("Cancel", role: .cancel) { pendingAdoptionTarget = nil }
        } message: {
            Text(localHouseholdRemovalWarning)
        }
    }

    /// Pending items have no destination until their individual review.
    private var localHouseholdRemovalWarning: String {
        SharedDestination.switching(
            local: localHouseholdId,
            summary: localHouseholdId.flatMap { environment.localHouseholdSummary(householdId: $0) })
    }

    /// "This device" (fix round 1, M3): its own summary, and "Keep using this device's
    /// household" instead of the switch-and-wipe flow every other row offers - closes the
    /// chooser outright (`AppEnvironment.keepUsingThisDevicesHousehold`), which also remembers
    /// the decision so it doesn't come back on every foreground for this same set of ids.
    private func thisDeviceRow(householdId: UUID) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "iphone")
                .font(.title3)
                .frame(width: 32)
                .foregroundStyle(HomerTheme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("This device")
                    .font(.headline)
                    .foregroundStyle(HomerTheme.ink)
                Text(localSummarySubtitle(householdId: householdId))
                    .font(.caption)
                    .foregroundStyle(HomerTheme.secondaryInk)
                Button("Keep using this device's household") {
                    environment.keepUsingThisDevicesHousehold()
                    if case .multipleHouseholdsFound = environment.householdLookupStatus { choiceFailed = true }
                }
                .font(.footnote.weight(.semibold))
                .frame(minHeight: 44)
            }
            Spacer(minLength: 0)
        }
        .homerSurface()
        .accessibilityElement(children: .contain)
    }

    private func localSummarySubtitle(householdId: UUID) -> String {
        guard let summary = environment.localHouseholdSummary(householdId: householdId) else { return "Not yet synced to iCloud" }
        return Self.subtitle(for: summary) + " \u{00B7} not yet synced to iCloud"
    }

    @ViewBuilder
    private func householdRow(_ choice: HouseholdChoice) -> some View {
        Button {
            // Fix round 1 (M3): never adopts directly - always through the confirmation above,
            // which is the only place `adoptHousehold` is ever called from this view, so a real
            // switch is never silent.
            pendingAdoptionTarget = choice.householdId
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "house")
                    .font(.title3)
                    .frame(width: 32)
                    .foregroundStyle(HomerTheme.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title(for: choice))
                        .font(.headline)
                        .foregroundStyle(HomerTheme.ink)
                    Text(subtitle(for: choice))
                        .font(.caption)
                        .foregroundStyle(HomerTheme.secondaryInk)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: 44)
            .homerSurface()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
        .accessibilityHint("Choose this household and sync it to this device")
    }

    private func title(for choice: HouseholdChoice) -> String {
        guard case .summary(let summary) = choice else { return "Household" }
        guard let createdAt = summary.createdAt else { return "Household" }
        return "Created \(Self.dateFormatter.string(from: createdAt))"
    }

    private func subtitle(for choice: HouseholdChoice) -> String {
        guard case .summary(let summary) = choice else { return "Details unavailable" }
        return Self.subtitle(for: summary)
    }

    /// Fix round 1 (M3): factored out of `subtitle(for: HouseholdChoice)` so `localSummarySubtitle`
    /// (the "This device" row) can format its own, locally-built `HouseholdSummary` the exact
    /// same way.
    private static func subtitle(for summary: HouseholdSummary) -> String {
        var pieces: [String] = []
        if let city = summary.destinationCity {
            pieces.append("Moving to \(city)")
        } else if let moveDate = summary.latestMoveDateOn {
            pieces.append(HumanDateFormatting.humanDateRange(from: moveDate, to: moveDate))
        }
        pieces.append("\(summary.roomCount) room\(summary.roomCount == 1 ? "" : "s")")
        pieces.append("\(summary.documentCount) document\(summary.documentCount == 1 ? "" : "s")")
        return pieces.joined(separator: " \u{00B7} ")
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
}

#Preview {
    if let environment = try? AppEnvironment() {
        HouseholdChooserView(householdIds: [UUID(), UUID()]).environment(environment)
    }
}
