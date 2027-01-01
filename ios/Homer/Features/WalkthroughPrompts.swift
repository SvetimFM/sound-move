import HomerData
import HomerDomain
import SwiftUI
import UIKit

struct RoomActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 10)
            .foregroundStyle(HomerTheme.ink)
            .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}

struct ChoiceRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder let content: () -> Content
    var body: some View {
        Group {
            if type.isAccessibilitySize {
                VStack(spacing: HomerTheme.Space.small) { content() }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: HomerTheme.Space.small) { content() }.fixedSize(horizontal: true, vertical: true)
                    VStack(spacing: HomerTheme.Space.small) { content() }
                }
            }
        }.buttonStyle(RoomActionStyle())
    }
}

struct WalkthroughPrompts: View {
    let run: WalkthroughRun
    let typeAnswer: (WalkthroughSession.PendingQuestion) -> Void
    @State private var feedback: String?

    var body: some View {
        if let target = run.following {
            VStack(alignment: .leading, spacing: 8) {
                Label("Next clear view", systemImage: "viewfinder").font(.headline)
                Text(verbatim: target).fixedSize(horizontal: false, vertical: true)
                Button("Cancel follow-up") { run.cancelFollowThrough() }
                    .buttonStyle(RoomActionStyle())
                    .accessibilityIdentifier("walkthrough.follow.cancel")
            }.promptSurface()
        } else if let guide = run.session.activeGuidance {
            ViewRequest(run: run, card: guide).id(guide)
        }
        if let question = run.session.activeQuestion {
            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                Label {
                    Text(verbatim: question.question)
                } icon: {
                    Image(systemName: "questionmark.circle")
                }
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                ChoiceRow {
                    if question.options.isEmpty {
                        Button(run.sampling ? "Pause to answer" : "Answer") { typeAnswer(question) }
                            .accessibilityIdentifier("walkthrough.write")
                    } else {
                        ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                            Button {
                                answer(question, option)
                            } label: {
                                Text(verbatim: option)
                            }
                            .accessibilityIdentifier("walkthrough.option.\(index)")
                        }
                    }
                    Button("Skip") { answer(question, nil) }
                        .accessibilityLabel("Skip question")
                        .accessibilityIdentifier("walkthrough.question.skip")
                }
                if let feedback { Text(verbatim: feedback).foregroundStyle(HomerTheme.warning) }
            }.promptSurface()
        }
    }
    private func answer(_ question: WalkthroughSession.PendingQuestion, _ value: String?) {
        do {
            try run.reply(to: question, answer: value)
            feedback = nil
        } catch { feedback = error.localizedDescription }
    }
}

private struct ViewRequest: View {
    let run: WalkthroughRun
    let card: WalkthroughSession.GuidanceEntry
    @Environment(\.dynamicTypeSize) private var type
    @State private var photo: UIImage?
    @State private var checked = false

    var body: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            if type.isAccessibilitySize || run.phase == .paused {
                description
                picture
            } else {
                HStack(alignment: .top, spacing: 12) {
                    picture
                    description
                }
            }
            ChoiceRow {
                Button("Use next view") { run.respond(to: card, outcome: .done) }
                    .accessibilityHint("Links the next clear view to this suggestion.")
                    .accessibilityIdentifier("walkthrough.follow")
                Button("Skip") { run.respond(to: card, outcome: .skipped) }
                    .accessibilityLabel("Skip guidance")
                    .accessibilityIdentifier("walkthrough.guide.skip")
            }
        }.promptSurface()
            .task(id: run.preparedViews) {
                let data = await run.picture(for: card)
                guard !Task.isCancelled else { return }
                photo = data.flatMap { UIImage(data: $0) }
                checked = true
            }
    }

    private var description: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "\(WalkthroughGuidanceCopy.verbPhrase(for:card.kind)) \(card.target)")
                .font(.headline)
            Text(verbatim: card.reason).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var picture: some View {
        if let photo {
            let expanded = run.phase == .paused
            let marked = card.frameReference?.boundingBox != nil
            Image(uiImage: photo).resizable().scaledToFit()
                .overlay {
                    if let box = card.frameReference?.boundingBox {
                        GeometryReader { proxy in walkthroughBoundingBoxOverlay(box, in: proxy.size) }
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: expanded ? .infinity : 102, maxHeight: expanded ? 286 : 102)
                .accessibilityLabel(
                    Text(
                        verbatim: marked
                            ? "Highlighted area in the earlier view of \(card.target)"
                            : "Earlier view of \(card.target)")
                )
                .accessibilityIdentifier("walkthrough.guide.image")
        } else if checked, card.frameReference != nil {
            Text("Earlier photo unavailable").font(.caption)
                .foregroundStyle(HomerTheme.secondaryInk)
                .frame(maxWidth: 130, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    func promptSurface() -> some View {
        self.frame(maxWidth: .infinity, alignment: .leading)
            .padding(HomerTheme.Space.medium)
            .foregroundStyle(HomerTheme.ink)
            .background(HomerTheme.surface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: HomerTheme.cornerRadius).strokeBorder(
                    HomerTheme.separator, lineWidth: 0.5)
            }
    }
}

/// Only the exact original question can accept this draft. Closing the
/// editor leaves the room paused and the draft off the network.
struct WalkthroughAnswerSheet: View {
    let run: WalkthroughRun
    let question: WalkthroughSession.PendingQuestion
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var issue: String?
    @FocusState private var typing: Bool
    @AccessibilityFocusState private var problem: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    Text(verbatim: question.question).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                    if run.phase == .paused, run.session.activeQuestion == question {
                        Text(
                            "The camera is paused. This answer goes with the next view you choose to send. Leave out names, addresses and codes."
                        )
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Short answer", text: $draft, axis: .vertical)
                                .lineLimit(1...4).textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled().focused($typing)
                                .accessibilityIdentifier("walkthrough.answer")
                            Text(
                                verbatim:
                                    "\(draft.unicodeScalars.count) of \(WalkthroughStep.maxAnswerTextLength) characters"
                            )
                            .font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                        }
                        if let issue {
                            Text(verbatim: issue).foregroundStyle(HomerTheme.warning).accessibilityFocused($problem)
                        }
                        Button("Use answer") { submit(draft) }.buttonStyle(HomerPrimaryButtonStyle())
                            .accessibilityIdentifier("walkthrough.answer.use")
                        Button("Skip question") { submit(nil) }.buttonStyle(RoomActionStyle())
                            .accessibilityIdentifier("walkthrough.answer.skip")
                    } else {
                        Text("This question changed. Return to the room to see the latest suggestion.")
                        Button("Back to room") { dismiss() }.buttonStyle(HomerPrimaryButtonStyle())
                    }
                }.homerContent()
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Answer").navigationBarTitleDisplayMode(.inline)
            .homerScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { typing = false }
                }
            }
            .onChange(of: draft) { _, _ in issue = nil }
            .onChange(of: issue) { _, message in if message != nil { problem = true } }
        }
    }

    private func submit(_ answer: String?) {
        typing = false
        do {
            try run.reply(to: question, answer: answer)
            dismiss()
        } catch { issue = error.localizedDescription }
    }
}
