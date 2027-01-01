import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// The user chooses a move before opening this screen. The target stays
/// fixed while a review is pending, including if another device adds a move.
struct MoveRemovalView: View {
    @Environment(AppEnvironment.self) private var app
    let id: UUID
    @State private var snapshot: MoveRemoval?
    @State private var acknowledged = false
    @State private var confirming = false
    @State private var saving = false
    @State private var problem: String?
    @State private var reload = 0

    var body: some View {
        Group {
            if let snapshot {
                review(snapshot)
            } else if let problem {
                ContentUnavailableView {
                    Label("Nothing erased here", systemImage: "lock")
                } description: {
                    Text(problem)
                } actions: {
                    Button("Check again") { reload += 1 }
                }
            } else {
                ProgressView("Counting records and checking for shared homes…")
            }
        }
        .navigationTitle("Review erasure")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(saving)
        .interactiveDismissDisabled(saving)
        .task(id: reload) { await load() }
        .homerScreen()
    }

    private func review(_ move: MoveRemoval) -> some View {
        let route = "\(move.origin.shortLabel) → \(move.destination.shortLabel)"
        return Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(route).font(.headline)
                    Text("\(move.stage.label) · \(move.pickup?.human ?? "Pickup date open")")
                    Text("Move \(id.uuidString.prefix(8))").font(.footnote).foregroundStyle(.secondary)
                }
                if move.issues > 0 {
                    Label("Open issues · \(move.issues)", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(HomerTheme.warning)
                }
                Text("You may need these records for a dispute or claim. Save the evidence you want to keep first.")
            } header: {
                Text("Only this move")
            }
            Section {
                LabeledContent("Rooms", value: String(move.roomCount))
                LabeledContent("Inventory lines", value: String(move.itemCount))
                LabeledContent("Individual pieces", value: String(move.pieceCount))
                LabeledContent("Boxes", value: String(move.boxCount))
                LabeledContent("Home histories", value: String(move.homeItems))
            } header: {
                Text("Both addresses and their contents")
            } footer: {
                Text(
                    "Includes items you set aside, belongings added later, warranties, private notes and care history.")
            }
            Section {
                LabeledContent("Mover offers", value: String(move.offers))
                LabeledContent("Transport reservations", value: String(move.bookings))
                LabeledContent("Date records", value: String(move.dateBookings))
                LabeledContent("Money records", value: String(move.charges))
                LabeledContent("Documents", value: String(move.documentCount))
                LabeledContent("Photos and scans", value: String(move.captureCount))
                LabeledContent("Condition and journal entries", value: String(move.reports))
                LabeledContent("Crew logs and their history", value: String(move.crewLogs))
                LabeledContent("Local suggestion sets", value: String(move.suggestions))
                if move.hasReminders { Text("Phone reminders for this move will stop.") }
            } header: {
                Text("Plans and evidence")
            } footer: {
                Text(
                    "Older versions, company checks, comparisons, drafts and claims for this move go too. Erasing a record doesn’t cancel a reservation or change what you owe."
                )
            }
            Section {
                Text(
                    "Your household, other moves and any items copied into them stay. Homer keeps identifiers to prevent removed records coming back."
                )
                Text(
                    "Original emails, unassigned shared files, saved guides, calendar exports, printouts and copies held by others stay separate."
                )
                Text(
                    "Erasure applies here first. Other devices and iCloud update when sync succeeds, including changes made to this move while offline."
                )
            } header: {
                Text("What stays")
            }
            Section {
                Toggle(
                    "I understand this erases the whole move and its evidence. I can’t undo it.", isOn: $acknowledged
                )
                .accessibilityIdentifier("move.erase.acknowledge")
                if saving {
                    ProgressView("Erasing this move…")
                } else {
                    Button("Erase this move…", role: .destructive) { confirming = true }
                        .disabled(!acknowledged)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("move.erase.ask")
                }
            } footer: {
                Text("Go back to keep every record.")
            }
        }
        .disabled(saving)
        .scrollContentBackground(.hidden)
        .alert("Permanently erase this move?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Erase permanently", role: .destructive) { remove(move) }
        } message: {
            Text(
                "\(route) · \(id.uuidString.prefix(8))\nThis includes documents, photos, payment records and open issues. You can’t undo it."
            )
        }
    }

    private func load() async {
        problem = nil
        acknowledged = false
        guard let household = app.household?.id else {
            problem = MoveErasureError.unavailable.errorDescription
            return
        }
        do {
            let store = app.store
            let target = id
            let result = try await Task.detached(priority: .userInitiated) {
                try store.reviewMoveRemoval(target, in: household)
            }.value
            try Task.checkCancellation()
            guard app.household?.id == household else { throw MoveErasureError.unavailable }
            snapshot = result
        } catch {
            if !Task.isCancelled { show(error) }
        }
    }

    private func remove(_ move: MoveRemoval) {
        guard acknowledged, !saving, move.move.id == id, snapshot == move else { return }
        saving = true
        Task {
            do { try await app.eraseMove(move) } catch { show(error) }
        }
    }

    private func show(_ error: Error) {
        saving = false
        acknowledged = false
        snapshot = nil
        problem =
            (error as? MoveErasureError)?.errorDescription
            ?? "Couldn’t finish checking the local records. Open the move again before retrying."
    }
}
