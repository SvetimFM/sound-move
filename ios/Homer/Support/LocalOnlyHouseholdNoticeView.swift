import HomerData
import SwiftUI

/// A local move remains usable while account checks are in flight.
/// Leaving the screen cancels an unfinished confirmation.
struct LocalOnlyHouseholdNoticeView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.scenePhase) private var scene
    let household: UUID
    @State private var working: Task<Void, Never>?
    @State private var selection: HouseholdBootstrapper.SyncChoice?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Only on this device", systemImage: "icloud.slash")
                .font(.headline)
            Text("Keep your own copies of evidence. Removing Sound Move or losing this device can erase this household.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if app.canOfferSync {
                if working != nil {
                    ProgressView("Checking your Apple Account…")
                    Button("Cancel check") { cancel() }.frame(minHeight: 44)
                } else {
                    Button("Review iCloud sync") { check() }
                        .font(.body.weight(.medium))
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("sync.review")
                }
                if failed {
                    Label(
                        "Sync couldn’t start. Check the Apple Account in Settings and try again. You can keep working here.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.subheadline).foregroundStyle(HomerTheme.warning)
                    .accessibilityIdentifier("sync.checkFailed")
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .homerSurface()
        .accessibilityElement(children: .contain)
        .confirmationDialog(
            "Use this device’s current Apple Account?",
            isPresented: Binding(get: { selection != nil }, set: { if !$0 { selection = nil } }),
            titleVisibility: .visible, presenting: selection
        ) { choice in
            Button("Sync this household") { check(choice) }
                .accessibilityIdentifier("sync.confirm")
            Button("Keep on this device", role: .cancel) { app.cancelLocalSync(choice) }
        } message: { _ in
            Text(
                "All moves, records, photos, documents and the file key can sync to this account’s private iCloud storage and other devices using it. Check the Apple Account in Settings first if you share this device. Online analysis stays separate."
            )
        }
        .onChange(of: scene) { _, value in if value == .background { cancel() } }
        .onDisappear { cancel() }
    }

    private func check(_ choice: HouseholdBootstrapper.SyncChoice? = nil) {
        guard working == nil else { return }
        failed = false
        working = Task {
            defer { if !Task.isCancelled { working = nil } }
            do {
                if let choice {
                    try await app.confirmLocalSync(choice, for: household)
                } else {
                    let result = try await app.prepareLocalSync(household)
                    guard !Task.isCancelled else {
                        app.cancelLocalSync(result)
                        return
                    }
                    selection = result
                }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }

    private func cancel() {
        working?.cancel()
        working = nil
        if let selection { app.cancelLocalSync(selection) }
        selection = nil
    }
}
