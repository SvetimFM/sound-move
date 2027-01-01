import HomerContracts
import HomerDomain
import SwiftUI

/// The manual path uses the same current handoff policy as a QR tap.
/// A repeated paper number requires a separate physical match.
struct BoxHandoffPanel: View {
    @Environment(AppEnvironment.self) private var app
    let board: MoveBoard
    let index: BoxHandoffIndex
    let row: BoxHandoffIndex.Row
    let refresh: () -> Void
    @State private var identified: BoxHandoffIndex.Row?
    private var matched: Bool { identified == row }
    @State private var who: BoxCustodyRecordedWho = .me
    @State private var report: ConditionReview?
    @State private var problem: String?

    private var blocked: BoxHandoffError? {
        for point in BoxCustodyPoint.allKnown {
            if let reason = row.problem(at: point), reason == .condition || reason == .held {
                return reason
            }
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HomerSectionHeading(
                title: "Custody",
                detail:
                    "Choose who handled this carton, then tap the handoff to record it now. This won’t check any of the items inside."
            )
            if let reason = blocked {
                Label(reason.localizedDescription, systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            Button {
                report = ConditionReview(row.line, on: board)
            } label: {
                Label(
                    row.line.reviewSeparate ? "Review off-load choice" :
                    board.stage.isArrival ? "Check condition or report a loss" : "Review pickup or condition",
                    systemImage: "checklist"
                ).frame(minHeight: 44)
            }.accessibilityIdentifier("box.condition")
            if blocked == nil {
                Picker("Handled by", selection: $who) {
                    Text("Me").tag(BoxCustodyRecordedWho.me)
                    Text("Crew").tag(BoxCustodyRecordedWho.crew)
                }.pickerStyle(.segmented)
                if row.repeatedNumber {
                    Toggle("I matched the carton to this record", isOn: Binding(
                        get: { matched }, set: { identified = $0 ? row : nil }))
                        .accessibilityIdentifier("box.handoff.match")
                }
            }
            ForEach(BoxCustodyPoint.allKnown, id: \.self) { point in
                let reason = row.problem(at: point)
                let reached = reason == .duplicate
                Button {
                    record(point)
                } label: {
                    HStack(spacing: 10) {
                        Label(point.displayName, systemImage: point.displayIcon)
                        Spacer()
                        if reached {
                            Label("Recorded", systemImage: "checkmark.circle")
                                .font(.subheadline).foregroundStyle(HomerTheme.accent)
                        } else if reason == .later {
                            Text("Later step recorded").font(.footnote)
                        }
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(reached ? point.displayName + " recorded" : "Record " + point.displayName)
                    .accessibilityIdentifier("box.handoff." + point.rawValue)
                    .disabled(reason != nil || (row.repeatedNumber && !matched))
            }
            if let problem { Text(problem).font(.footnote).foregroundStyle(HomerTheme.danger) }
        }
        .onChange(of: index.reviewIdentity) { _, _ in
            identified = nil
            problem = nil
        }
        .openSheet(item: $report, onDismiss: refresh) { review in
            ConditionSheet(work: MoveWorkspace(app, board), review: review)
        }
    }

    private func record(_ point: BoxCustodyPoint) {
        do {
            guard app.household?.id == index.householdID else { throw BoxHandoffError.stale }
            var draft = try BoxHandoffs(in: index, point: point, who: who)
            try draft.byHand(row.id, matched: matched, in: index)
            try app.store.saveBoxHandoffs(draft, context: app.context())
            app.triggerSync()
            identified = nil
            problem = nil
            AccessibilityNotification.Announcement(row.name + " · " + point.displayName + " recorded").post()
            refresh()
        } catch {
            identified = nil
            problem = MoveWorkspace.message(error)
        }
    }
}
