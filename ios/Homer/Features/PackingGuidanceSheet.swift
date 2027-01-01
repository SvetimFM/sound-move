import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// Review screens read the active household and its move together. A
/// deleted move or a failed observation also takes down the send button.
struct LivePacking<Content: View>: View {
    let app: AppEnvironment
    let move: UUID
    let owner: UUID
    @ViewBuilder var content: (MoveBoard) -> Content
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: MoveBoard?
    @State private var unavailable = false
    var body: some View {
        Group {
            if let snapshot {
                content(snapshot)
            } else if unavailable {
                ContentUnavailableView {
                    Label("Reopen the move", systemImage: "shippingbox")
                } description: {
                    Text("Homer couldn’t check the current household and packing list.")
                } actions: {
                    Button("Close") { dismiss() }
                }
            } else {
                ProgressView("Checking the packing list…")
            }
        }
        .task(id: move) {
            snapshot = nil
            unavailable = false
            app.refreshOnlineTools()
            do {
                for try await board in app.store.observeHelperBoard(id: move, household: owner) {
                    guard !Task.isCancelled else { return }
                    guard let board else { break }
                    app.packingSession.inventoryChanged(board, moveID: move)
                    snapshot = board
                }
            } catch {}
            guard !Task.isCancelled else { return }
            app.packingSession.inventoryChanged(nil, moveID: move)
            snapshot = nil
            unavailable = true
        }
    }
}

struct PackingGuidanceSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss
    let item: ItemProjection
    let moveId: UUID
    @State private var reviewing = false
    @AccessibilityFocusState private var resultFocus: Bool
    @State private var jumpToAdvice = false

    var body: some View {
        LivePacking(app: environment, move: moveId, owner: item.householdId) { board in
            NavigationStack {
                if !board.items.contains(item) {
                    ContentUnavailableView {
                        Label("Item changed", systemImage: "shippingbox")
                    } description: {
                        Text("Reopen it from the latest room list before using packing advice.")
                    } actions: {
                        Button("Done") { dismiss() }
                    }
                } else if reviewing {
                    PackingSubmission(app: environment, board: board, scope: .item(item)) { next in
                        reviewing = false
                        if case .advice = next { jumpToAdvice = true }
                    }
                } else {
                    checklist(board)
                }
            }
        }
    }

    private func checklist(_ board: MoveBoard) -> some View {
        let advice = environment.packingSession.current(item: item, board: board, settings: environment.onlineSettings)
        return ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    HomerSectionHeading(title: item.label, detail: "Packing checklist · on this device")
                    if !item.packingReasons.isEmpty {
                        PackingReminders(reasons: item.packingReasons, detail: true)
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(
                                Array(PackingBasics.steps(for: item, role: board.plan?.packing).enumerated()),
                                id: \.offset
                            ) { i, step in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text("\(i+1)").font(.headline.monospacedDigit()).foregroundStyle(HomerTheme.accent)
                                    Text(step).fixedSize(horizontal: false, vertical: true)
                                }.accessibilityElement(children: .combine)
                            }
                        }
                        Divider()
                        optionalAdvice(board, advice)
                    }
                }.homerContent()
            }
            .onAppear {
                if let advice, jumpToAdvice {
                    reader.scrollTo(advice.id, anchor: .top)
                    jumpToAdvice = false
                    resultFocus = true
                }
            }
        }
        .homerScreen()
        .navigationTitle("How to pack this").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }.accessibilityIdentifier("packing.item.done")
            }
        }
    }

    @ViewBuilder private func optionalAdvice(_ board: MoveBoard, _ advice: PackingAdvice?) -> some View {
        if !board.moving.contains(item) {
            Text("This piece is set aside. Review its status in Rooms if you plan to move it.")
        } else if !board.needsPacking.contains(item) {
            Label(
                "Already assigned to a box or marked packed separately. Check its label or packing status before asking for a new guide.",
                systemImage: "shippingbox")
        } else if board.stage != .planning {
            Text(PackingPlanError.handoff.localizedDescription)
        } else if !environment.onlineAvailable {
            OnlineToolsLink(manual: "The on-device checklist stays available above.")
        } else {
            if let advice {
                let input = advice.request.value
                PackingAnswerInfo(
                    practice: advice.practice, generatedAt: advice.generatedAt,
                    role: .init(rawValue: input.whoPacks.rawValue), pickup: input.moveDateWindow
                )
                .id(advice.id).accessibilityFocused($resultFocus)
                Text("Estimates apply to the entire group of \(item.quantity). Suggestions stay in this session.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                GuidanceCardListView(actions: advice.actions).id(advice.id.uuidString)
            } else {
                HomerSectionHeading(
                    title: "Optional item guide",
                    detail: AppEnvironment.usesSampleGateway
                        ? "Review a practice request on this device."
                        : "Check the details before asking for AI suggestions. Photos and notes stay out.")
            }
            Button(advice == nil ? "Review item details" : "Review a new request") { reviewing = true }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("packing.item.review")
        }
    }
}
