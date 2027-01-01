import MessageUI
import SwiftUI

/// Wraps `MFMailComposeViewController` for "Send from Mail" (docs/briefs/
/// phase-2c-questions-to-send.md): Homer never sends mail itself - the user's own mail app does,
/// and this only ever hands it a subject, body and recipient and reports back what the user
/// actually did with it. `MFMailComposeViewController.canSendMail()` is `false` when no mail
/// account is configured (always the case in the simulator, and possible on a real device too);
/// `QuestionsToSendSheetView` falls back to `ShareSheetView` in that case, so this view is only
/// ever presented once that check has already passed.
struct MailComposeView: UIViewControllerRepresentable {
    let subject: String
    let body: String
    /// `nil` leaves the To field empty for the user to fill in (brief: "Otherwise the To field is
    /// left empty").
    let recipientEmail: String?
    let onFinish: @MainActor (MFMailComposeResult) -> Void

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.setSubject(subject)
        controller.setMessageBody(body, isHTML: false)
        if let recipientEmail {
            controller.setToRecipients([recipientEmail])
        }
        controller.mailComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    /// MessageUI calls its delegate on the main thread. Keep presentation and dismissal there.
    @MainActor final class Coordinator: NSObject, @preconcurrency MFMailComposeViewControllerDelegate {
        private let onFinish: @MainActor (MFMailComposeResult) -> Void

        init(onFinish: @escaping @MainActor (MFMailComposeResult) -> Void) {
            self.onFinish = onFinish
        }

        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            let onFinish = onFinish
            controller.dismiss(animated: true) {
                Task { @MainActor in onFinish(result) }
            }
        }
    }
}
