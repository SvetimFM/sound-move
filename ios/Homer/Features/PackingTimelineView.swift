import HomerDomain
import SwiftUI

struct PackingTimelineView: View {
    let work: MoveWorkspace

    var body: some View {
        let entries = work.board.packingDates
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                let board = work.board
                let review = PackingAttention(board)
                HomerSectionHeading(title: "Packing timeline", detail: "Dates aim to leave two days before pickup. Confirm who packs each piece first. Checkmarks carry over to Timeline.")
                if !review.lines.isEmpty { PackingReminders(attention: review) }
                if board.plan?.packing == .mover {
                    Text("Confirm the packing day and scope with the crew.")
                    MoveRowLink(work: work, destination: .schedule)
                } else if !board.moving.isEmpty && board.itemsForPacking.isEmpty {
                    Text("Every moving item needs a separate check. Review each one before planning a packing day.")
                    MoveRowLink(work: work, destination: .rooms)
                } else if entries.isEmpty {
                    Text("Set a pickup date and confirm belongings to get room-by-room suggestions.")
                    MoveRowLink(work: work, destination: work.board.pickup == nil ? .schedule : .rooms)
                } else {
                    ForEach(entries) { entry in
                        PackingCheck(work: work, key: entry.taskKey, title: board.packingTask(entry.roomName), detail: "By \(entry.startByOn.human)")
                            .homerSurface()
                    }
                }
            }.homerContent()
        }
        .homerScreen()
        .navigationTitle("Packing timeline")
        .navigationBarTitleDisplayMode(.inline)
        .task { await work.observe() }
        .moveAlert(work)
    }
}
