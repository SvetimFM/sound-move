import HomerContracts
import HomerDomain
import SwiftUI

/// Read the same live board as Belongings and packing. The last line
/// set aside must still have a way back into the moving total.
struct MoveHomeFitSection: View {
    let work: MoveWorkspace

    var body: some View {
        let board = work.board
        if !board.items.isEmpty {
            let capacity = board.destination?.size.map {
                HomeCapacityEstimator.comfortableCapacity(bedrooms: $0.bedrooms)
            }
            let fit = FitEvaluator.evaluate(
                confirmedItems: board.items, totalRoomsCount: board.rooms.count,
                destinationCapacity: capacity, roomIDs: Set(board.rooms.map(\.id)))
            NavigationLink {
                MakeEverythingFitView(work: work)
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Will it fit?", systemImage: "ruler")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(HomerTheme.accent)
                    if board.moving.isEmpty {
                        Text("All items are set aside").font(.headline)
                        Text("Review what’s staying out or put an item back.").font(.subheadline)
                    } else {
                        description(fit)
                    }
                }
                .foregroundStyle(HomerTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .homerSurface()
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Make everything fit")
            .accessibilityIdentifier("space.open")
        }
    }

    @ViewBuilder private func description(_ fit: FitEvaluator.Result) -> some View {
        switch fit {
        case .assessed(let value):
            Text(value.headline).font(.headline)
            Text(
                InventoryPrecision.range(value.belongings.lowCuFt, value.belongings.highCuFt)
                    + " ft³ listed · " + InventoryPrecision.range(value.capacity.lowCuFt, value.capacity.highCuFt)
                    + " ft³ estimated capacity"
            )
            .font(.subheadline)
            if let caption = value.partialInventoryCaption {
                Text(caption).font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            Text("Bedroom estimate · Check the list and measure large pieces separately.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        case .reviewSizes:
            Text("Check the flagged sizes before relying on the total.").foregroundStyle(HomerTheme.warning)
        case .noInventoryYet, .destinationSizeUnknown:
            Text("Try a home size without saving it.").font(.headline)
        }
    }
}
