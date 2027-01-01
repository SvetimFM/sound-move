import HomerData
import HomerDomain
import SwiftUI

/// Keep the review private and fixed. A different selection, including
/// another carton with the same printed number, needs a fresh decision.
struct BoxRemovalView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.scenePhase) private var scene
    @Environment(\.dismiss) private var dismiss
    let review: BoxRemoval
    let removed: () -> Void

    @State private var confirming = false
    @State private var matched = false
    @State private var status = Status.checking
    private enum Status { case checking, current, changed, failed }

    private var ownsReview: Bool { app.household?.id == review.box.householdId }
    private var canDelete: Bool {
        ownsReview && status == .current && review.canDelete(matched: matched) && scene == .active
    }

    var body: some View {
        NavigationStack {
            Form {
                if !ownsReview || status == .changed {
                    Section {
                        Text("The box or its records changed. Go back and check again.").accessibilityIdentifier(
                            "box.remove.changed")
                    }
                } else if status == .failed {
                    Section {
                        Text("Couldn’t finish the deletion. Go back and check the box before trying again.")
                    }
                } else if status == .checking {
                    ProgressView("Checking the box…")
                } else {
                    contents
                }
                Section {
                    Button("Keep this box") { dismiss() }
                        .frame(minHeight: 44).accessibilityIdentifier("box.remove.keep")
                }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("Review box removal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.accessibilityIdentifier("box.remove.cancel")
                }
            }
            .alert("Delete \(review.title) permanently?", isPresented: $confirming) {
                Button("Delete permanently", role: .destructive) { erase() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This also removes the box’s mover stickers and scan history. You cannot undo this.")
            }
            .task(id: app.household?.id) {
                guard ownsReview else {
                    invalidate()
                    return
                }
                do {
                    for try await matches in app.store.observeBoxRemoval(review) {
                        guard !Task.isCancelled, status == .checking || status == .current else { return }
                        guard ownsReview && matches else {
                            invalidate()
                            return
                        }
                        status = .current
                    }
                } catch { if !Task.isCancelled { invalidate() } }
            }
            .onChange(of: scene) { _, next in
                if next == .background {
                    invalidate()
                    dismiss()
                }
            }
        }
    }

    @ViewBuilder private var contents: some View {
        Section {
            Text(verbatim: review.title).font(.headline)
            Text(verbatim: review.room ?? "Room unavailable")
            if let summary = review.box.contentsSummary, !summary.isEmpty { Text(verbatim: summary) }
            if let sticker = review.sticker, !sticker.history.isEmpty { Text(verbatim: sticker.summary) }
            if let conflict = review.conflict {
                Label(conflict.warning, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                Text("If only the number is wrong, go back to review a new number. That keeps this history.")
                Toggle("I matched this record to the physical box", isOn: $matched)
                    .accessibilityIdentifier("box.remove.matched")
            }
        } header: {
            Text("Check the carton")
        }
        Section {
            Text("The label, contents history and earlier edits will be erased.")
            LabeledContent("QR custody records", value: String(review.custodyRecords))
            LabeledContent("Mover sticker records", value: String(review.stickerRecords))
            if review.separateRecords > 0 {
                LabeledContent("Off-load checks and corrections", value: String(review.separateRecords))
            }
            if review.moves > 1 {
                Text("This box appears in \(review.moves) moves from the same home. Deletion affects all of them.")
            }
            if review.custodyRecords > 0 || review.stickerRecords > 0 || review.conditionRecords > 0 || review.separateRecords > 0 {
                Label(
                    "You could lose evidence you need for a claim. Check your records before continuing.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(HomerTheme.warning)
            }
            Text(
                review.local
                    ? "This household is on this device only."
                    : "Homer removes the box here immediately. iCloud and other devices update when sync succeeds.")
        } header: {
            Text("What will be erased")
        }
        Section {
            if !review.box.itemIds.isEmpty {
                LabeledContent("Inventory links removed", value: String(review.box.itemIds.count))
            }
            if !review.box.captureIds.isEmpty {
                LabeledContent("Photo links removed", value: String(review.box.captureIds.count))
            }
            if review.conditionRecords > 0 {
                LabeledContent("Condition records kept", value: String(review.conditionRecords))
            }
            Text(
                "The items, original photos and separate condition reports stay. Check their own records for details you want to remove."
            )
            Text(
                "Printed labels and copies already shared stay wherever they went. Homer keeps a marker to prevent this box from coming back."
            )
        } header: {
            Text("What stays")
        }
        Section {
            Button("Delete this box", role: .destructive) { confirming = true }
                .frame(minHeight: 44).disabled(!canDelete).accessibilityIdentifier("box.remove.ask")
        }
    }

    private func invalidate() {
        status = .changed
        confirming = false
        matched = false
    }

    private func erase() {
        guard canDelete else {
            invalidate()
            return
        }
        do {
            try app.deleteBox(review, matched: matched)
            removed()
        } catch is BoxRemoval.Error { invalidate() } catch { status = .failed }
    }
}
