import HomerDomain
import SwiftUI

struct MoveHomePackingSection: View {
    let work: MoveWorkspace

    var body: some View {
        let board = work.board
        let next = board.packingDates.first { !board.done.contains($0.taskKey) }
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            if board.plan?.packing == .mover {
                Text("Confirm the packing schedule with the crew. Ask which materials they supply before buying any.")
                    .font(.subheadline)
            } else {
                timeline(next: next)
            }
            NavigationLink {
                PackingMaterialsChecklistView(work: work)
            } label: {
                Label("Packing materials checklist", systemImage: "shippingbox").frame(minHeight: 44)
            }
        }.homerSurface()
    }

    private func timeline(next: PackingTimelineEntry?) -> some View {
        NavigationLink {
            PackingTimelineView(work: work)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Label("Packing timeline", systemImage: "calendar.badge.clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(HomerTheme.accent)
                if let next {
                    Text("\(work.board.packingTask(next.roomName)) by \(next.startByOn.human)")
                        .font(.headline).foregroundStyle(HomerTheme.ink)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PackingCheck: View {
    let work: MoveWorkspace
    let key: String
    let title: String
    let detail: String

    var body: some View {
        let done = work.board.done.contains(key)
        Button {
            work.perform(.task(key, done: !done))
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).strikethrough(done)
                    Text(detail).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .multilineTextAlignment(.leading)
        .accessibilityLabel(title + ", " + detail)
        .accessibilityValue(done ? "Completed" : "Incomplete")
        .accessibilityHint(done ? "Mark incomplete" : "Mark complete")
    }
}
