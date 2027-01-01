import HomerDomain
import SwiftUI

struct PackingMaterialsChecklistView: View {
    let work: MoveWorkspace

    var body: some View {
        LivePacking(app: work.app, move: work.board.move.id, owner: work.board.move.householdId) { board in
            checklist(board)
        }
        .homerScreen().navigationTitle("Packing materials").navigationBarTitleDisplayMode(.inline)
        .task { await work.observe() }.moveAlert(work)
    }

    private func checklist(_ board: MoveBoard) -> some View {
        let supplies = board.supplies(cached: work.app.cachedPackingActions(for: board))
        let remaining = supplies.filter { !board.done.contains($0.id) }
        let practice = AppEnvironment.usesSampleGateway
        let crew = board.plan?.packing == .mover
        let review = PackingAttention(board)
        return ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                HomerSectionHeading(
                    title: "What’s still needed?",
                    detail: "Count what you have and what the crew supplies before buying anything.")
                if !board.boxes.isEmpty {
                    Label("\(board.boxes.count) boxes on your list", systemImage: "shippingbox")
                        .font(.headline)
                    Text("Pieces already assigned to a box or packed separately stay out of the ranges below.")
                }
                if !review.lines.isEmpty { PackingReminders(attention: review) }
                if crew { Text("Check supplies against the crew’s written estimate.") }
                if board.moving.isEmpty {
                    MoveRowLink(work: work, destination: .rooms, title: "Add moving items")
                } else if supplies.isEmpty {
                    Text(
                        review.lines.isEmpty
                            ? "There are no loose pieces left to estimate."
                            : "The remaining items need a separate check.")
                    MoveRowLink(work: work, destination: .rooms)
                } else {
                    if board.unpackedForSupplies.contains(where: { $0.currentVolume == nil }) {
                        Label("Review missing sizes in Rooms before relying on a box count.", systemImage: "ruler")
                            .foregroundStyle(HomerTheme.warning)
                    }
                    group(.basic, supplies)
                    group(.volume, supplies)
                    group(.guidance, supplies)
                    if !remaining.isEmpty {
                        let copy = PackingSupply.shoppingList(remaining, practice: practice)
                        DisclosureGroup("Review the remaining list") {
                            Text(copy).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                            ShareLink(item: copy) {
                                Label("Share remaining supplies", systemImage: "square.and.arrow.up").frame(
                                    minHeight: 44)
                            }
                        }
                    }
                }
                if !crew && !board.moving.isEmpty {
                    PackingCheck(
                        work: work, key: "supplies", title: "Supplies ready", detail: "Update the main checklist")
                }
            }.homerContent()
        }
    }

    @ViewBuilder private func group(_ source: PackingSupply.Source, _ supplies: [PackingSupply]) -> some View {
        let group = supplies.filter { $0.source == source }
        if !group.isEmpty {
            let practice = AppEnvironment.usesSampleGateway && source == .guidance
            let heading = practice ? "Practice suggestions" : source.rawValue
            VStack(alignment: .leading, spacing: 12) {
                switch source {
                case .basic: EmptyView()
                case .volume:
                    HomerSectionHeading(
                        title: "Estimate from remaining volume",
                        detail:
                            "Assumes 2–3 cubic feet per medium box. Furniture, appliances and items listed as boxes are excluded."
                    )
                case .guidance:
                    HomerSectionHeading(
                        title: practice ? "Practice item guides" : "From your item guides",
                        detail:
                            "These suggestions may overlap with the estimates above. Don’t add both totals. They cover your household’s latest item requests in this session."
                    )
                }
                ForEach(group) { entry in
                    PackingCheck(work: work, key: entry.id, title: entry.label, detail: heading).homerSurface()
                }
            }
        }
    }
}
