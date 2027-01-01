import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct ItemRemovalView: View {
    let work: MoveWorkspace
    let expected: ItemProjection
    let onRemoved: () -> Void
    @State private var review: ItemRemoval?
    @State private var selected = Set<UUID>()
    @State private var confirming = false
    @State private var problem: String?

    var body: some View {
        Form {
            if let review {
                consequences(review)
                if !review.evidence.isEmpty {
                    Section {
                        ForEach(review.evidence) { evidence in
                            let capture = evidence.capture
                            VStack(alignment: .leading, spacing: 10) {
                                if capture.mediaType != .roomplanSummary {
                                    ProofThumbnail(work: work, id: evidence.id)
                                }
                                Text(capture.takenAt.formatted(date: .abbreviated, time: .standard))
                                    .font(.subheadline)
                                if evidence.shared {
                                    Label("Also linked to another record. Removing this file affects all uses.", systemImage: "exclamationmark.triangle")
                                        .foregroundStyle(HomerTheme.warning)
                                }
                                Toggle(isOn: included(evidence.id)) {
                                    Text(capture.mediaType == .roomplanSummary ? "Also erase room scan" : "Also erase \(purpose(capture)) photo")
                                }
                            }
                        }
                    } header: {
                        Text("Related photos and scans")
                    } footer: {
                        Text("Kept files can show this item and may lead to new suggestions if you scan again. A photo can show other belongings too. Review the whole room for other copies.")
                    }
                }
                Section {
                    Text("Copies made for other moves, original documents, separately written notes, saved messages and financial records stay. Check them separately for names or descriptions. Printed labels and exported copies stay wherever you put them.")
                    Text("The change applies here immediately. Other devices and iCloud update when sync succeeds. A record of the removal remains without the item’s contents.")
                } header: {
                    Text("What stays")
                }
                Section {
                    Button("Erase item and selected records", role: .destructive) { confirming = true }
                        .frame(minHeight: 44)
                } footer: {
                    Text("This can remove evidence you need for a claim. You can go back without erasing anything.")
                }
            } else if let problem {
                Section { Text(problem) }
            } else {
                ProgressView("Checking links…")
            }
        }
        .navigationTitle("Review removal")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .homerScreen()
        .task { load() }
        .alert("Permanently erase \(expected.label)?", isPresented: $confirming) {
            Button("Erase permanently", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The line includes \(expected.quantity) pieces. Its linked reports and claim details will be erased. Additional photos and scans selected for removal · \(selected.count). This cannot be undone.")
        }
    }

    @ViewBuilder private func consequences(_ review: ItemRemoval) -> some View {
        Section {
            Text("\(expected.quantity) × \(expected.label)").font(.headline)
            Text("The name, size, notes, all earlier edits and packing details will be removed from this inventory and future totals.")
            if review.reports + review.issueRecords + review.privateDetails > 0 {
                LabeledContent("Pickup and delivery records", value: String(review.reports))
                LabeledContent("Claim and value records", value: String(review.issueRecords))
                LabeledContent("Home and warranty records", value: String(review.privateDetails))
            }
            if review.separateRecords > 0 {
                LabeledContent("Off-load checks and corrections", value: String(review.separateRecords))
            }
            if review.suggestionBatches > 0 {
                Text("Related scan reviews and their notes will be cleared, including \(review.pendingSuggestions) unconfirmed suggestions. Other saved items stay.")
            }
            if review.stickerRecords > 0 { LabeledContent("Mover tag records", value: String(review.stickerRecords)) }
            if review.comparisons > 0 {
                Text("Homer will clear affected quote calculations and try to update them from the remaining inventory.")
            }
        } header: {
            Text("What will be erased")
        }
        if !review.boxNumbers.isEmpty {
            Section("Boxes to relabel") {
                Text(review.boxNumbers.map { "Box \($0)" }.joined(separator: ", ")).font(.headline)
                Text("The whole contents label and its older versions will be cleared, even where the item used to be packed. Box numbers, QR codes, other inventory and custody records stay.")
            }
        }
    }

    private func purpose(_ capture: CaptureProjection) -> String {
        switch capture.custodyPoint {
        case .pickup: "pickup"
        case .delivery: "delivery"
        case .other: "box"
        default: "room"
        }
    }

    private func included(_ id: UUID) -> Binding<Bool> {
        Binding(get: { selected.contains(id) }, set: { value in
            if value { selected.insert(id) } else { selected.remove(id) }
        })
    }

    private func load() {
        do { review = try work.app.store.reviewRemoval(of: expected) }
        catch { problem = MoveWorkspace.message(error) }
    }

    private func remove() {
        guard let review else { return }
        do {
            let cleaned = try work.app.removeItem(review, photos: selected)
            if !cleaned { work.problem = "Item removed. An encrypted file still needs cleanup. Homer will retry during sync." }
            do { try work.refresh() } catch { work.problem = "Item removed. Reopen this move to refresh your list." }
            onRemoved()
        } catch {
            self.review = nil
            selected.removeAll()
            problem = MoveWorkspace.message(error)
        }
    }
}
