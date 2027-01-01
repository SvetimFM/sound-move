import HomerData
import HomerDomain
import SwiftUI
import UIKit

struct LiveRoomView: View {
    let run: WalkthroughRun
    let practice: Bool
    let playing: Bool
    let back: () -> Void
    let manual: () -> Void

    private struct Editor: Identifiable {
        let question: WalkthroughSession.PendingQuestion
        var id: String { question.id }
    }

    @State private var lens = WalkthroughLens()
    @State private var editing: Editor?
    @State private var confirmExit = false
    @State private var useList = false
    @State private var preview: UIImage?
    @AppStorage("walkthrough.haptics") private var haptics = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var scene

    var body: some View {
        Group {
            switch run.phase {
            case .capturing: live
            case .interrupted, .paused: stopped
            case .finishing, .ready, .transferring, .closed: finishing
            }
        }
        .onChange(of: run.phase, initial: true) { _, phase in
            lens.refresh(run, practice: practice)
            if phase != .paused { editing = nil }
            if phase == .capturing { announce() }
            if phase == .interrupted {
                UIAccessibility.post(notification: .announcement, argument: run.currentStatus)
            }
        }
        .onChange(of: run.session.activeGuidance?.id) { _, _ in announce() }
        .onChange(of: run.session.stepIndex, initial: true) { _, step in
            #if DEBUG
            if practice, step > 0 { preview = UIImage(data: WalkthroughLens.practicePhoto(step - 1)) }
            #endif
        }
        .onChange(of: scene) { _, next in
            if next == .inactive, lens.hasPreview { pause() }
        }
        .onDisappear { lens.stop() }
        .openSheet(item: $editing) { editor in
            WalkthroughAnswerSheet(run: run, question: editor.question)
        }
        .confirmationDialog("Discard this walkthrough?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button(useList ? "Discard and type a list" : "Discard walkthrough", role: .destructive) {
                leave(usingList: useList)
            }
            Button("Stay here", role: .cancel) {}
        } message: {
            Text("The unsaved suggestions and photos will be removed. A request already sent can still finish.")
        }
    }

    private var live: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let device = lens.camera, !practice {
                WalkthroughCameraPreview(session: device).id(ObjectIdentifier(device))
                    .ignoresSafeArea().accessibilityHidden(true)
            } else if let preview, practice {
                Image(uiImage: preview).resizable().scaledToFit().accessibilityHidden(true)
            }
            GeometryReader { proxy in
                let wide = proxy.size.width > proxy.size.height && proxy.size.width > 500
                if wide {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        ScrollView {
                            VStack(spacing: HomerTheme.Space.medium) {
                                header
                                controls
                            }.padding(.bottom, HomerTheme.Space.inset)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(width: min(450, proxy.size.width * 0.48))
                    }
                } else {
                    VStack(spacing: 0) {
                        ScrollView { header }
                            .scrollBounceBehavior(.basedOnSize)
                            .frame(maxHeight: proxy.size.height * 0.31)
                        Spacer(minLength: proxy.size.height * 0.14)
                        ScrollView {
                            controls.padding(.vertical, HomerTheme.Space.small)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .defaultScrollAnchor(.bottom, for: .alignment)
                        .frame(maxHeight: proxy.size.height * 0.55)
                    }
                    .frame(maxWidth: HomerTheme.contentWidth)
                    .frame(maxWidth: .infinity)
                }
            }
        }.environment(\.colorScheme, .dark)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HStack(spacing: 8) {
                Text(verbatim: run.basis.room.name)
                    .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: pause) {
                    Image(systemName: "pause.fill").font(.title3)
                        .frame(width: 44, height: 44).background(HomerTheme.accentSurface, in: Circle())
                }
                .disabled(playing)
                .accessibilityLabel("Pause camera")
                .accessibilityIdentifier("walkthrough.pause")
                exitButton
            }
            Label {
                Text(verbatim: cameraStatus)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(
                    systemName: practice
                        ? "rectangle.inset.filled"
                        : run.session.isStepInFlight ? "arrow.triangle.2.circlepath" : "camera.fill")
            }
            .accessibilityIdentifier("walkthrough.status")
            if let line = WalkthroughCoverageCopy.line(for: run.session.roomStatus) {
                Text(verbatim: line).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !run.session.items.isEmpty { chips }
        }.foregroundStyle(HomerTheme.ink)
            .padding(.horizontal, HomerTheme.Space.medium)
            .padding(.vertical, HomerTheme.Space.small)
            .background(HomerTheme.canvas.opacity(0.96), in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
            .padding(.horizontal, HomerTheme.Space.medium)
    }

    private var cameraStatus: String {
        if practice {
            return playing ? "Playing the sample room…" : "Sample room · \(run.currentStatus)"
        }
        if let hint = lens.detailHint, !run.session.isStepInFlight && run.pendingCount == 0 { return hint }
        return lens.hasPreview ? run.currentStatus : "Starting camera…"
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            LazyHStack(spacing: 8) {
                ForEach(run.chips) { chip in
                    Text(verbatim: chip.title)
                        .font(.footnote.weight(.medium))
                        .frame(maxWidth: type.isAccessibilitySize ? 210 : 245, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityLabel(Text(verbatim: chip.announcement))
                }
            }.padding(.bottom, 5)
        }.accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: run.countLine))
    }

    private var controls: some View {
        VStack(spacing: HomerTheme.Space.small) {
            prompts
            if let pending = run.waitingAnswerLine {
                Text(verbatim: pending).font(.subheadline)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(HomerTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            }
            if !practice, run.canRequestAnother {
                Button("Check this view again") { run.requestAnother() }
                    .buttonStyle(RoomActionStyle()).accessibilityIdentifier("walkthrough.another")
            }
            #if DEBUG && HOMER_REHEARSAL
            if practice, !playing, run.session.stepIndex >= 2, run.session.stepIndex < 4 {
                Button("Show next sample") {
                    run.offer(.init(jpegData: WalkthroughLens.practicePhoto(run.session.stepIndex)))
                }
                .buttonStyle(RoomActionStyle())
                .disabled(run.session.isStepInFlight || run.pendingCount > 0)
                .accessibilityIdentifier("walkthrough.sample.next")
            }
            #endif
            finishButton
        }.foregroundStyle(HomerTheme.ink)
            .padding(.horizontal, HomerTheme.Space.medium)
    }

    private var prompts: some View {
        WalkthroughPrompts(run: run) { question in
            pause()
            editing = Editor(question: question)
        }.disabled(playing)
    }

    private var exitButton: some View {
        Button {
            exit()
        } label: {
            Image(systemName: "xmark").font(.headline)
                .frame(width: 44, height: 44).background(HomerTheme.accentSurface, in: Circle())
        }
        .accessibilityLabel("Close walkthrough")
        .accessibilityIdentifier("walkthrough.close")
    }
    private var finishButton: some View {
        Button(run.finishTitle) {
            lens.stop()
            run.finish()
        }.buttonStyle(HomerPrimaryButtonStyle())
            .disabled(playing).accessibilityIdentifier("walkthrough.finish")
    }

    private var stopped: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: run.basis.room.name).font(HomerTheme.heading)
                    Spacer()
                    exitButton
                }
                Text(verbatim: run.currentStatus).font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("walkthrough.paused.status")
                Text(verbatim: run.explanation)
                if run.phase == .paused || run.canRetry {
                    if run.pendingCount > 0 {
                        Text(verbatim: "\(run.queuedLine) Views stay in memory until you choose what to do.")
                            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    if run.replacedViews > 0 {
                        Text(
                            "During a busy moment, Homer kept the latest views and skipped some earlier ones. Check for missing items."
                        )
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    if let note = run.waitingAnswerLine { Text(verbatim: note).font(.subheadline.weight(.semibold)) }
                }
                if let line = WalkthroughCoverageCopy.line(for: run.session.roomStatus) {
                    Text(verbatim: line).foregroundStyle(HomerTheme.secondaryInk)
                }
                if run.phase == .paused && !run.coveragePause {
                    prompts
                }
                if !run.session.items.isEmpty {
                    DisclosureGroup {
                        ForEach(run.chips) { chip in
                            Text(verbatim: chip.title)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityLabel(Text(verbatim: chip.announcement))
                                .padding(.bottom, 6)
                        }
                    } label: {
                        Text(verbatim: run.countLine).font(.headline).frame(minHeight: 44)
                    }
                }
                if run.phase == .paused {
                    if run.coveragePause { finishButton }
                    Button(run.coveragePause ? "Continue walkthrough" : "Resume camera") { run.resume() }
                        .buttonStyle(RoomActionStyle())
                        .disabled(playing).accessibilityIdentifier("walkthrough.resume")
                    if !run.coveragePause { finishButton }
                    if run.canReviewReceived && run.pendingCount > 0 {
                        reviewOnly
                    }
                } else {
                    if run.canRetry {
                        Button(run.retryTitle) { run.retry() }.buttonStyle(HomerPrimaryButtonStyle())
                            .accessibilityIdentifier("walkthrough.retry")
                    }
                    if run.failure == .denied {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                            leave(usingList: false)
                        }.buttonStyle(RoomActionStyle())
                    }
                    if run.session.isStepInFlight { ProgressView("Waiting for the last request…") }
                    if run.canReviewReceived && run.expectedReview { reviewOnly }
                }

                Divider()
                Button("Type or paste a list") { exit(usingList: true) }
                    .buttonStyle(RoomActionStyle()).accessibilityIdentifier("walkthrough.manual")
                Button("Back to room") { exit() }.frame(maxWidth: .infinity, minHeight: 44)
            }.homerContent()
        }.homerScreen()
    }

    private var reviewOnly: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(run.reviewReceivedTitle) { run.reviewReceived() }
                .buttonStyle(RoomActionStyle()).accessibilityIdentifier("walkthrough.received")
            Text("Leave out unchecked views. Nothing else will be sent.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private var finishing: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                ProgressView().controlSize(.large)
                Text(verbatim: run.currentStatus).font(HomerTheme.display)
                if run.phase == .finishing {
                    Text(verbatim: run.explanation)
                    if run.pendingCount > 0 { Text(verbatim: run.queuedLine) }
                    Button("Pause checks") { run.pauseFinishing() }
                        .buttonStyle(RoomActionStyle())
                        .accessibilityIdentifier("walkthrough.pause.finish")
                }
            }.homerContent()
        }.homerScreen()
    }

    private func announce() {
        guard let phrase = run.takeAnnouncement() else { return }
        UIAccessibility.post(notification: .announcement, argument: phrase)
        if haptics { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }

    private func pause() {
        lens.stop()
        run.pause()
    }
    private func exit(usingList: Bool = false) {
        pause()
        if run.session.stepIndex == 0 && run.pendingCount == 0 && !run.session.isStepInFlight {
            leave(usingList: usingList)
        } else {
            useList = usingList
            confirmExit = true
        }
    }
    private func leave(usingList: Bool) {
        lens.stop()
        run.close()
        if usingList { manual() } else { back() }
    }
}
