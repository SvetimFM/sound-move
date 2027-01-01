import SwiftUI
import UIKit

/// The fallback for "Send from Mail" when `MFMailComposeViewController.canSendMail()` is `false`
/// (no mail account configured - docs/briefs/phase-2c-questions-to-send.md: "a share sheet
/// otherwise"). Hands the composed subject and body to whichever app the user picks; Homer still
/// never sends anything itself.
struct ShareSheetView: UIViewControllerRepresentable {
    let items: [Any]
    let onFinish: @MainActor (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        let onFinish = onFinish
        controller.completionWithItemsHandler = { _, completed, _, _ in
            Task { @MainActor in onFinish(completed) }
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
