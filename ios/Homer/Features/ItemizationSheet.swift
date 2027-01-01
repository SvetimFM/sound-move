import HomerData
import HomerDomain
import SwiftUI

/// Short draft with no inventory opt-in. An acknowledgment preserves
/// editing. A new revision, a removed request or another household
/// retires this sheet, even if a later deletion restores the numbers.
struct ItemizationSheet: View {
    @Environment(\.dismiss) private var dismiss
    let work: MoveWorkspace
    let source: ItemizationRequest
    @State private var ready = false
    @State private var expired = false

    var body: some View {
        Group {
            if expired || work.app.household?.id != source.request.householdID || !source.current(on: work.board) {
                NavigationStack {
                    ContentUnavailableView(
                        "The request changed", systemImage: "exclamationmark.circle",
                        description: Text("Check the latest offer and figures before opening another draft.")
                    )
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { dismiss() }
                        }
                    }
                }
            } else if ready {
                DraftSheet(title: "Request an itemization", text: source.text)
            } else {
                ProgressView("Checking the figures…")
            }
        }
        .task(id: source.id) {
            do {
                for try await board in work.app.store.observeHelperBoard(
                    id: source.request.moveID, household: source.request.householdID)
                {
                    guard !Task.isCancelled else { return }
                    guard source.current(on: board), source.request.householdID == work.app.household?.id else {
                        expired = true
                        return
                    }
                    ready = true
                }
            } catch {
                if !Task.isCancelled { expired = true }
            }
        }
    }
}

extension MoveWorkspace {
    func itemization(_ charge: Charge) -> ItemizationRequest? {
        guard let request = ItemizationRequest(charge, in: board), request.request.householdID == app.household?.id
        else {
            problem = "This request changed. Open the current entry to check the figures."
            return nil
        }
        return request
    }
}
