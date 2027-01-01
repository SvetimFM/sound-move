import HomerDomain
import SwiftUI

extension MoveWorkspace {
    static let stageRefreshMessage = "Stage saved. Reopen the move to see the latest checks."
}

/// The identifier belongs to the disclosure button only. Presented editors
/// and their children keep independent focus and accessibility identifiers.
struct MoveToolGroup<Content: View>: View {
    let title: String
    let id: String
    @ViewBuilder let content: () -> Content
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                expanded.toggle()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(title).font(.headline).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.subheadline).accessibilityHidden(true)
                }.frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(id)
            if expanded {
                VStack(alignment: .leading, spacing: 8) { content() }
                    .multilineTextAlignment(.leading)
                    .padding(.leading, HomerTheme.Space.inset)
                    .padding(.bottom, HomerTheme.Space.small)
            }
        }
    }
}

struct TruckStageSheet: View {
    let work: MoveWorkspace
    let review: TruckStageReview
    let seeRemaining: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var submitted = false
    @State private var trouble: String?
    @AccessibilityFocusState private var problem: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        HomerEyebrow(title: review.from.label)
                        Text(review.summary).font(HomerTheme.heading)
                            .accessibilityAddTraits(.isHeader)
                            .fixedSize(horizontal: false, vertical: true)
                        if review.openReports != 0 {
                            Label(
                                review.openReports == 1 ? "1 open report" : "\(review.openReports) open reports",
                                systemImage: "doc.text"
                            ).foregroundStyle(HomerTheme.warning)
                        }
                        Text(review.effect).fixedSize(horizontal: false, vertical: true)
                        if let trouble {
                            Label(trouble, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(HomerTheme.warning)
                                .accessibilityFocused($problem).id("stale")
                            Button("Return to the list") { dismiss() }.frame(minHeight: 44)
                        } else {
                            if review.remainingLines > 0 {
                                Button {
                                    seeRemaining()
                                    dismiss()
                                } label: {
                                    Label(
                                        review.remainingLines == 1
                                            ? "Show the unchecked line"
                                            : "Show all \(review.remainingLines) unchecked lines",
                                        systemImage: "checklist"
                                    ).frame(minHeight: 44)
                                }
                                .accessibilityHint("Clears search and photo filters. Keeps this stage.")
                                .accessibilityIdentifier("truck.remaining")
                            }
                            Button(review.action, action: save)
                                .buttonStyle(HomerPrimaryButtonStyle())
                                .disabled(submitted)
                                .accessibilityIdentifier("truck.confirm")
                        }
                    }.homerContent()
                }.onChange(of: trouble) { _, message in
                    if message != nil {
                        reader.scrollTo("stale", anchor: .center)
                        problem = true
                    }
                }
            }
            .homerScreen()
            .navigationTitle(review.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.accessibilityIdentifier("truck.cancel")
                }
                ToolbarItem(placement: .topBarTrailing) { TruckGuideShortcut() }
            }
        }
    }

    private func save() {
        guard !submitted else { return }
        submitted = true
        do {
            if try work.saveStage(review) {
                dismiss()
            } else {
                trouble = MoveWorkspace.stageRefreshMessage
            }
        } catch {
            trouble = MoveWorkspace.message(error)
            try? work.refresh()
        }
    }
}
