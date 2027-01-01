import HomerContracts
import HomerDomain
import MessageUI
import SwiftUI

/// "Questions to send this mover" (docs/briefs/phase-2c-questions-to-send.md, journey stage 6:
/// "one tap drafts a short email from the structured facts"): the questions as toggles, a
/// preview of the resulting text the user can edit before sending, and "Send from Mail" -
/// `MFMailComposeViewController` when a mail account is configured, a share sheet otherwise.
/// Homer never sends mail itself; this view only ever hands the drafted text to the user's own
/// mail app and records what it reports back.
struct QuestionsToSendSheetView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    let documentId: UUID
    let moveId: UUID

    @State private var letter: QuoteLetter?
    private var content: MessageDraftContent? { letter?.content }
    @State private var selectedQuestionIds: Set<String> = []
    /// The editable preview (brief: "a preview of the editable text"). Regenerated from
    /// `content.body(selectedQuestionIds:)` whenever a toggle changes - a toggle made after the
    /// user has already hand-edited the text re-derives from the template again, the simplest
    /// rule that still keeps "what you see is what gets sent" true at every point.
    @State private var bodyText: String = ""
    @State private var isMailComposerPresented = false
    @State private var isShareSheetPresented = false
    /// The draft this sheet already committed, once the user has tapped "Send from Mail" -
    /// `message.sent` is recorded against this id once the composer reports back.
    @State private var pendingMessageId: UUID?
    @State private var statusMessage: String?
    @State private var noticeMessage: String?
    @State private var isSending = false
    /// Set after the share-sheet fallback completes: Homer can't know whether that reached the
    /// mover, so it stays a draft until the user says "I sent it".
    @State private var sharedUnconfirmedMessageId: UUID?
    /// Set when the mail went out but recording `message.sent` failed, so a retry saves the same
    /// message instead of composing a new one.
    @State private var unsavedSentMessageId: UUID?

    var body: some View {
        NavigationStack {
            Group {
                if let content {
                    form(for: content)
                } else {
                    unavailableNotice
                }
            }
            .homerScreen()
            .navigationTitle("Questions to send")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { load() }
        .openSheet(isPresented: $isMailComposerPresented) {
            MailComposeView(subject: content?.finalizedSubject ?? "", body: bodyText, recipientEmail: content?.recipientEmail) { result in
                handleMailResult(result)
            }
        }
        .openSheet(isPresented: $isShareSheetPresented) {
            ShareSheetView(items: [shareText]) { completed in
                handleShareResult(completed: completed)
            }
        }
    }

    private var unavailableNotice: some View {
        VStack(spacing: HomerTheme.Space.small) {
            Text("Couldn't build a draft yet")
                .font(.headline)
            Text("This quote doesn't have enough information yet to draft questions.")
                .font(.footnote)
                .foregroundStyle(HomerTheme.secondaryInk)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func load() {
        guard content == nil else { return }
        guard let review = try? environment.store.quoteLetter(documentId), review.moveID == moveId else { return }
        letter = review
        let built = review.content
        selectedQuestionIds = Set(built.questions.map(\.id))
        bodyText = built.body(selectedQuestionIds: selectedQuestionIds)
    }

    @ViewBuilder
    private func form(for content: MessageDraftContent) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                if !content.questions.isEmpty {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                        HomerSectionHeading(title: "Questions", detail: "Untick any you don't want to ask.")
                        ForEach(content.questions) { question in
                            Toggle(isOn: toggleBinding(for: question.id, content: content)) {
                                Text(question.text)
                            }
                            .toggleStyle(.switch)
                        }
                    }
                    .homerSurface()
                }

                VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                    HomerSectionHeading(title: "Preview")
                    TextEditor(text: $bodyText)
                        .frame(minHeight: 240)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .accessibilityLabel("Email preview")
                        .accessibilityHint("Editable")
                }
                .homerSurface()

                if let noticeMessage {
                    Label(noticeMessage, systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(HomerTheme.secondaryInk)
                }

                if let statusMessage {
                    Label(statusMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(HomerTheme.danger)
                }

                if let unsavedSentMessageId {
                    Button("Try saving again") { recordSent(messageId: unsavedSentMessageId) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }

                if let sharedUnconfirmedMessageId {
                    Button("I sent it") { recordSent(messageId: sharedUnconfirmedMessageId) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }

                let allowed = ClassERedaction.canShareDraft(bodyText) && ClassERedaction.canShareDraft(content.finalizedSubject)
                if !allowed && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Remove access codes and hidden control characters before sharing. Your changes are still here to edit.")
                        .font(.footnote).foregroundStyle(HomerTheme.danger)
                }
                Button("Send from Mail") { send(content: content) }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .disabled(isSending || !allowed)
            }
            .homerContent()
        }
    }

    private func toggleBinding(for id: String, content: MessageDraftContent) -> Binding<Bool> {
        Binding(
            get: { selectedQuestionIds.contains(id) },
            set: { isOn in
                if isOn {
                    selectedQuestionIds.insert(id)
                } else {
                    selectedQuestionIds.remove(id)
                }
                bodyText = content.body(selectedQuestionIds: selectedQuestionIds)
            },
        )
    }

    /// Commits the draft (`message.drafted`) with exactly what's on screen right now, then opens
    /// whichever composer is actually available - never pretends to have sent anything itself
    /// (CLAUDE.md invariant 9's "we assist" extends to this: the mail app, not Homer, sends it).
    private func send(content: MessageDraftContent) {
        guard ClassERedaction.canShareDraft(bodyText), ClassERedaction.canShareDraft(content.finalizedSubject) else {
            statusMessage = "Review the draft for access codes and hidden control characters before sharing."
            return
        }
        isSending = true
        defer { isSending = false }
        let finalized = FinalizedMessageBody.finalize(bodyText)
        guard !finalized.removedAccessCode else { return }
        noticeMessage = nil
        sharedUnconfirmedMessageId = nil
        guard let letter, letter.content == content else { return }
        do {
            let messageId = try environment.commitMessageDraft(letter, keeping: selectedQuestionIds, text: finalized.text)
            pendingMessageId = messageId
            statusMessage = nil
            if MFMailComposeViewController.canSendMail() {
                isMailComposerPresented = true
            } else {
                isShareSheetPresented = true
            }
        } catch MoveInputError.reference {
            statusMessage = "This quote or move changed. Keep a copy of your edits and reopen the questions before sharing."
        } catch {
            statusMessage = "Couldn't save this draft. Check the text and try again."
        }
    }

    private func handleMailResult(_ result: MFMailComposeResult) {
        isMailComposerPresented = false
        guard result == .sent, let messageId = pendingMessageId else { return }
        recordSent(messageId: messageId)
    }

    /// The share sheet's "completed" means the user finished some activity (Copy, Save to Files,
    /// AirDrop, Mail...), not that the mover got it. So it never records `message.sent` by itself:
    /// the message stays a draft until the user taps "I sent it" (review of PR #35).
    private func handleShareResult(completed: Bool) {
        isShareSheetPresented = false
        guard completed, let messageId = pendingMessageId else { return }
        sharedUnconfirmedMessageId = messageId
        noticeMessage = "Shared. Homer can't tell whether it reached the mover, so it's saved as a draft. Tap \u{201C}I sent it\u{201D} once you've emailed it."
    }

    private func recordSent(messageId: UUID) {
        do {
            try environment.recordMessageSent(documentId: documentId, messageId: messageId)
            unsavedSentMessageId = nil
            sharedUnconfirmedMessageId = nil
            dismiss()
        } catch {
            // The email already went out through the user's own mail app by this point - this
            // failure is only about this device's own history, never something to tell the user
            // "didn't send" about (that would be dishonest in the other direction). The retry
            // saves this same message; it never composes a second email.
            unsavedSentMessageId = messageId
            statusMessage = "Sent, but couldn't save it to this move's history."
        }
    }

    private var shareText: String {
        "\(content?.finalizedSubject ?? "")\n\n\(bodyText)"
    }
}
