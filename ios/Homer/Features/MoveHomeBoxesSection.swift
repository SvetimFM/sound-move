import HomerDomain
import SwiftUI

/// Move home's entry point into the box manifest (docs/briefs/phase-2d-diy-and-container-moves.md
/// part 2d-2). Its own file, with one insertion in `MoveHomeView`, the same ownership pattern
/// `MoveHomeInventorySection`/`MoveHomeFitSection` already use.
struct MoveHomeBoxesSection: View {
    @Environment(AppEnvironment.self) private var environment
    let homeId: UUID
    let moveId: UUID

    @State private var boxes: [BoxProjection] = []

    var body: some View {
        Group {
            if !boxes.isEmpty {
                NavigationLink(destination: BoxManifestView(homeId: homeId, moveId: moveId)) {
                    InfoCard(
                        icon: "shippingbox",
                        title: "\(boxes.count) box\(boxes.count == 1 ? "" : "es") labeled",
                        subtitle: "\(BoxManifest.unaccountedCount(boxes, at: .loaded)) not yet loaded",
                    )
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink(destination: BoxManifestView(homeId: homeId, moveId: moveId)) {
                    InfoCard(icon: "shippingbox", title: "Label your boxes", subtitle: "Print QR labels and track custody as you pack.")
                }
                .buttonStyle(.plain)
            }
        }
        .task { await observe() }
    }

    private func observe() async {
        do {
            for try await updated in environment.store.observeBoxes(homeId: homeId) {
                boxes = updated
            }
        } catch {
            // `ValueObservation` only fails if the database itself becomes unreadable.
        }
    }
}
