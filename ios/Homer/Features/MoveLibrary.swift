import HomerData
import HomerDomain
import SwiftUI

struct MoveLibrary: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    let current: UUID
    let select: (UUID) -> Void
    @State private var rows: [Summary] = []
    @State private var problem = false

    private struct Summary: Sendable, Identifiable {
        let id: UUID
        let title: String
        let detail: String
        let count: String
        let canCopy: Bool
        init(_ board: MoveBoard) {
            id = board.move.id
            canCopy = board.canReviewNextMove
            let origin = board.origin?.address.shortLabel ?? "Origin"
            let destination = board.destination?.address.shortLabel ?? "Destination"
            title = "\(origin) → \(destination)"
            let dates = OpeningDays.summary(pickup: board.pickup, delivery: board.delivery) ?? "Dates open"
            detail = [board.stage.label, board.plan?.method.label, dates].compactMap { $0 }.joined(separator: " · ")
            count = board.householdStarted ? HomeOverview(board, today: .civil(Date())).summary :
                "\(board.items.count) lines · \(board.boxes.count) boxes · \(board.offers.count) offers"
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if rows.first(where: { $0.id == current })?.canCopy == true {
                        NavigationLink {
                            NextMoveView(source: current, select: select)
                        } label: { Label("Move again from this home", systemImage: "house.and.flag") }
                    }
                    NavigationLink {
                        WhereAreYouMovingView(householdID: app.household?.id, onMoveCreated: select)
                            .id(app.household?.id)
                    } label: { Label("Start a blank move", systemImage: "plus") }
                    .accessibilityIdentifier("move.blank")
                    SeattleImportButton(onMoveCreated: select)
                    OnlineToolsLink()
                }
                Section("In this household") {
                    ForEach(rows) { row in
                        Button { select(row.id) } label: {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(row.title).font(.headline)
                                    Text(row.detail).font(.subheadline)
                                    Text(row.count).font(.footnote).foregroundStyle(.secondary)
                                    Text("Move \(row.id.uuidString.prefix(8))").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if row.id == current {
                                    Image(systemName: "checkmark").accessibilityLabel("Current")
                                }
                            }.frame(minHeight: 44)
                        }
                        .accessibilityAddTraits(row.id == current ? .isSelected : [])
                    }
                    if problem { Text("Couldn’t list every move. Close this screen and try again.") }
                    else if rows.isEmpty { ProgressView("Opening moves…") }
                }
                if let row = rows.first(where: { $0.id == current }) {
                    Section {
                        NavigationLink { MoveRemovalView(id: current) } label: {
                            Label("Review move for erasure", systemImage: "trash")
                        }
                        .accessibilityIdentifier("move.erase.review")
                    } header: {
                        Text("Current move")
                    } footer: {
                        Text("\(row.title) · \(row.detail)\nTo review a different move, open it first.")
                    }
                }
            }
            .navigationTitle("Your moves")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .task(id: app.moves) {
                let store = app.store, moves = app.moves, household = app.household?.id
                do {
                    let result = try await Task.detached(priority: .userInitiated) {
                        try moves.filter { $0.householdId == household }.compactMap { try store.moveBoard(id: $0.id) }
                    }.value
                    guard !Task.isCancelled else { return }
                    rows = result.map(Summary.init)
                    problem = false
                } catch { if !Task.isCancelled { problem = true } }
            }
        }
    }
}
