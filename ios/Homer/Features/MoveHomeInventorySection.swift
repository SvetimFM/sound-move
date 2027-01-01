import HomerDomain
import SwiftUI

/// Move home's "estimated belongings" total (docs/briefs/phase-1c-inventory-review.md
/// deliverable 3: "the move shows its estimated belongings as a range ('1,120-1,390 ft3')"),
/// summed across every room in the move's origin home - "Scan my home" is the only thing that
/// can add items to a home right now, and it always scans the origin home
/// (`RoomsListView(homeId: move.originHomeId)`). Its own file, with one insertion in
/// `MoveHomeView` (docs/briefs/phase-1c-inventory-review.md "Ownership": "add your section as
/// its own view file plus a one-line insertion"), so 1d's own move-home section (risk cards, a
/// later wiring phase) can be added independently without colliding here.
struct MoveHomeInventorySection: View {
    @Environment(AppEnvironment.self) private var environment
    let homeId: UUID

    @State private var items: [ItemProjection] = []

    var body: some View {
        Group {
            if let total = InventoryTotals.totalVolume(items) {
                InfoCard(
                    icon: "shippingbox",
                    title: "Estimated belongings \(Self.rangeText(total))",
                    subtitle: "\(items.count) item\(items.count == 1 ? "" : "s") confirmed so far",
                )
            } else {
                EmptyView()
            }
        }
        .task { await observe() }
    }

    private func observe() async {
        do {
            for try await updated in environment.store.observeItems(homeId: homeId) {
                items = updated
            }
        } catch {
            // `ValueObservation` only fails if the database itself becomes unreadable; there's
            // nothing more specific to do here than stop updating.
        }
    }

    private static func rangeText(_ total: InventoryVolumeTotal) -> String {
        "\(InventoryPrecision.range(total.lowCuFt, total.highCuFt)) ft³"
    }
}
