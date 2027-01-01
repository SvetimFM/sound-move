import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct OnlinePlanSheet: View {
    let work: MoveWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var choice: PackingSubmission.Next?
    var body: some View {
        switch choice {
        case .boxes(let approval):
            CartonReview(work: work, approval: approval)
        case .local(let room):
            CartonReview(work: work, roomID: room)
        default:
            LivePacking(app: work.app, move: work.board.move.id, owner: work.board.move.householdId) { board in
                NavigationStack {
                    PackingSubmission(app: work.app, board: board, scope: .boxes(room: nil)) { next in
                        if case .close = next { dismiss() } else { choice = next }
                    }
                }
            }
        }
    }
}

struct PlanDetails: View {
    let approval: ReviewedPackingPlan
    let cartons: [Carton]
    let numbers: [Int]
    var body: some View {
        let suggestion = approval.suggestion
        let input = approval.request.value
        Section {
            PackingAnswerInfo(
                practice: approval.practice, generatedAt: approval.generatedAt, role: input.whoPacks,
                pickup: input.dateWindow)
            Text(
                "Review the proposed contents, change box types or move pieces between boxes. Only the labels you create will be saved. Unassigned lines stay loose."
            )
            .font(.subheadline)
            ForEach(Array(suggestion.notes.enumerated()), id: \.offset) { _, note in Text(note) }
            if !suggestion.unassignedDescriptions.isEmpty {
                Label(
                    "Homer couldn’t match these descriptions to your inventory. They won’t be added.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(HomerTheme.warning)
                ForEach(Array(suggestion.unassignedDescriptions.enumerated()), id: \.offset) { _, note in Text(note) }
            }
        }
        if !suggestion.questions.isEmpty {
            Section("Decide as you edit") {
                ForEach(Array(suggestion.questions.enumerated()), id: \.offset) { _, ask in
                    VStack(alignment: .leading, spacing: 8) {
                        if let ref = ask.relatedBoxRef {
                            Text(context(ref)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        }
                        PackingQuestion(question: ask.question, options: ask.options)
                    }
                }
            }
        }
        if !suggestion.materials.isEmpty {
            Section("Supplies for the original proposal") {
                Text(
                    "These estimates don’t update when you change the boxes. Check what you have and what the movers will provide."
                )
                .font(.footnote)
                ForEach(Array(suggestion.materials.enumerated()), id: \.offset) { _, item in
                    let q = item.quantity
                    VStack(alignment: .leading, spacing: 6) {
                        PackingEstimate(
                            label: "\(q.low)–\(q.high) × \(item.name)", confidence: q.confidence, method: q.method, basis: .supplies)
                        Text(item.why).font(.subheadline)
                    }
                }
            }
        }
    }

    private func context(_ ref: String) -> String {
        guard let index = cartons.firstIndex(where: { $0.proposedReference == ref }), numbers.indices.contains(index)
        else {
            return "This question refers to an earlier proposal with no matching box."
        }
        return "For Box \(numbers[index])"
    }
}
