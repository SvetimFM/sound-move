import HomerDomain
import SwiftUI
import UIKit

extension View {
    /// Leave the navigation stack intact so the person can still go back.
    /// The old totals and controls are unavailable to touch and VoiceOver.
    func moveSaveNotice(_ work: MoveWorkspace?) -> some View {
        let waiting = work?.saveStatus.pending != nil
        return
            self
            .opacity(waiting ? 0 : 1)
            .allowsHitTesting(!waiting)
            .accessibilityHidden(waiting)
            .overlay {
                if let work, let change = work.saveStatus.pending, let detail = work.saveStatus.detail {
                    SavedMoveNotice(work: work, title: change.title, detail: detail)
                }
            }
    }
}

private struct SavedMoveNotice: View {
    let work: MoveWorkspace
    let title: String
    let detail: String
    @AccessibilityFocusState private var heading: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                Label(title, systemImage: "checkmark.circle")
                    .font(HomerTheme.heading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($heading)
                    .accessibilityIdentifier("move.saved")
                Text(detail)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("move.reload.reason")
                Button("Reload move") {
                    work.reloadSavedMove()
                    if let message = work.saveStatus.detail {
                        UIAccessibility.post(notification: .announcement, argument: message)
                    }
                }
                .buttonStyle(HomerPrimaryButtonStyle())
                .accessibilityIdentifier("move.reload")
                PublicHelpButton()
            }
            .homerContent()
        }
        .homerScreen()
        .onAppear { heading = true }
    }
}
