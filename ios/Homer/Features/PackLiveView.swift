import HomerData
import HomerDomain
import SwiftUI
import UIKit

/// Frame selection and network timing live in HomerData. The preview
/// is a client of the same hardware adapter that a room uses.
struct PackLiveView: View {
    let run: CartonRun
    let practice: Bool
    let app: AppEnvironment
    let complete: (CartonPass) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @State private var lens = WalkthroughLens()
    @State private var leaving = false
    @State private var preview: UIImage?
    @State private var started = false
    @AppStorage("walkthrough.haptics") private var haptics = false
    @AccessibilityFocusState private var feedback: Bool

    var body: some View {
        NavigationStack {
            Group {
                if run.sampling { live } else { stopped }
            }
            .navigationTitle("Box \(run.session.box.number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        pause()
                        leaving = true
                    } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel("Discard this camera pass").accessibilityIdentifier("pack.discard")
                }
                if run.sampling {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: pause) { Image(systemName: "pause.fill").frame(width: 44, height: 44) }
                            .accessibilityLabel("Pause camera").accessibilityIdentifier("pack.pause")
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .onChange(of: run.phase, initial: true) { _, phase in
            lens.refresh(run, practice: practice)
            if phase == .capturing {
                if practice && !started {
                    started = true
                    example()
                }
                announce()
            } else if phase == .interrupted || phase == .paused {
                feedback = true
            }
        }
        .task(id: run.phase) {
            guard run.phase == .ready, !Task.isCancelled, let pass = run.takeReview() else { return }
            complete(pass)
            dismiss()
        }
        .onChange(of: run.session.currentTip?.id) { _, _ in announce() }
        .onChange(of: run.session.currentQuestion?.id) { _, _ in announce() }
        .onChange(of: app.onlineAvailable) { _, available in
            if !available {
                lens.stop()
                run.withdrawAccess()
            }
        }
        .onChange(of: scene) { _, phase in
            if phase == .background {
                cancel()
            } else if phase == .inactive && (lens.hasPreview || run.phase == .finishing || practice) {
                pause()
            }
        }
        .onDisappear {
            lens.stop()
            run.close()
            preview = nil
        }
        .confirmationDialog("Discard this camera pass?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Discard this pass", role: .destructive, action: cancel)
                .accessibilityIdentifier("pack.discard.confirm")
            Button("Keep reviewing", role: .cancel) {}
        } message: {
            Text("The list will look the way it did before this pass. A request already sent can finish.")
        }
    }

    private var live: some View {
        GeometryReader { area in
            let wide = area.size.width > area.size.height && area.size.width > 520
            Group {
                if wide {
                    HStack(spacing: 0) {
                        camera
                        panel.frame(width: min(448, area.size.width * 0.49))
                    }
                } else {
                    VStack(spacing: 0) {
                        camera.frame(height: max(84, area.size.height * 0.38))
                        panel
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.background(HomerTheme.canvas)
    }

    private var camera: some View {
        ZStack {
            Color.black
            if let preview, practice {
                Image(uiImage: preview).resizable().scaledToFit()
            } else if let camera = lens.camera, !practice {
                WalkthroughCameraPreview(session: camera).id(ObjectIdentifier(camera))
            } else {
                ProgressView().tint(.white)
            }
        }.clipped().accessibilityHidden(true)
    }

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                status
                if practice {
                    Button("Show next sample") { example() }
                        .disabled(run.sending || run.pendingCount > 0 || !run.hasRoom)
                        .buttonStyle(RoomActionStyle()).accessibilityIdentifier("pack.sample")
                }
                prompts
                if run.canLookAgain && !practice {
                    Button("Check this view again") { run.requestAnother() }
                        .buttonStyle(RoomActionStyle()).accessibilityIdentifier("pack.look")
                }
                finish
                recent
            }.homerContent()
        }.scrollBounceBehavior(.basedOnSize)
    }

    private var stopped: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                status
                switch run.phase {
                case .paused:
                    if run.canResume {
                        Button("Resume camera") { run.resume() }
                            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("pack.resume")
                    }
                    prompts
                    finish
                    if run.pendingCount > 0 || run.sending { partial }
                case .interrupted:
                    if run.canRetry {
                        Button(run.retryLabel) { run.retry() }
                            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("pack.retry")
                    }
                    partial
                case .finishing:
                    Button("Pause checks", action: pause)
                        .buttonStyle(RoomActionStyle()).accessibilityIdentifier("pack.pauseChecks")
                case .ready, .closed, .capturing: EmptyView()
                }
                recent
            }.homerContent()
        }.homerScreen()
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            HStack(alignment: .top) {
                if run.sending || run.preparing || run.waitingForInterval && run.sampling { ProgressView() }
                Text(verbatim: run.operation).font(HomerTheme.heading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("pack.status").accessibilityFocused($feedback)
            }
            if !run.session.reviewReasons.isEmpty {
                PackingReminders(reasons: run.session.reviewReasons, detail: true)
                Text("A suggested description may be wrong. Homer discarded waiting views. Review the written record from safety.")
                    .font(.subheadline)
            }
            Text(verbatim: (practice ? "Practice · " : "") + run.progress)
                .font(.subheadline.weight(.medium)).foregroundStyle(HomerTheme.secondaryInk)
            if let problem = run.interruption {
                Label(problem.localizedDescription, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.warning)
            }
            if let note = run.waitingNote { Text(verbatim: note).font(.subheadline) }
            if run.sampling && !practice {
                Label(
                    lens.hasPreview ? "Online camera · Keep just the box in view" : "Opening the camera…",
                    systemImage: "video"
                ).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                if let hint = lens.detailHint {
                    Text(verbatim: hint).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
            }
            if run.phase == .paused && !run.session.canRequest {
                Text("Make any remaining changes by hand.").font(.subheadline)
            }
        }
    }

    private var finish: some View {
        Button(run.finishLabel) {
            lens.stop()
            run.finish()
        }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("pack.finish")
    }
    private var partial: some View {
        Button(run.partialLabel) {
            lens.stop()
            run.reviewReceived()
        }.buttonStyle(RoomActionStyle()).accessibilityIdentifier("pack.received")
    }

    @ViewBuilder private var prompts: some View {
        if let tip = run.session.currentTip {
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                HomerEyebrow(title: "Packing tip")
                Text(verbatim: tip.text).font(.headline)
                ChoiceRow {
                    Button("Done") { run.finishTip(tip, done: true) }
                        .accessibilityIdentifier("pack.tip.done")
                    Button("Skip") { run.finishTip(tip, done: false) }
                        .accessibilityIdentifier("pack.tip.skip")
                }
            }.promptSurface().id(tip.id)
        }
        if let question = run.session.currentQuestion {
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                Text(verbatim: question.text).font(.headline)
                ChoiceRow {
                    ForEach(Array(question.options.enumerated()), id: \.offset) { index, answer in
                        Button {
                            run.answer(question, with: answer)
                        } label: {
                            Text(verbatim: answer)
                        }
                        .accessibilityIdentifier("pack.answer.\(index)")
                    }
                }
                Button("Skip question") { run.answer(question, with: nil) }
                    .frame(minHeight: 44).accessibilityIdentifier("pack.question.skip")
            }.promptSurface().id(question.id)
        }
    }

    @ViewBuilder private var recent: some View {
        if let estimate = run.session.viewEstimate {
            Text(verbatim: estimate).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("pack.estimate")
        }
        if !run.session.findings.isEmpty {
            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                HomerEyebrow(title: "Recent suggestions")
                ForEach(run.session.findings.suffix(3)) { entry in
                    Text(verbatim: entry.label)
                }
            }
        }
        ForEach(run.session.warnings, id: \.self) { text in
            Label(text, systemImage: "exclamationmark.triangle").font(.subheadline).foregroundStyle(HomerTheme.warning)
        }
    }

    private func example() {
        #if DEBUG && HOMER_REHEARSAL
        guard practice, run.sampling else { return }
        let data = CartonDrawing.view(run.session.stepIndex)
        preview = UIImage(data: data)
        run.offer(.init(jpegData: data))
        #endif
    }
    private func pause() {
        lens.stop()
        run.pause()
    }
    private func cancel() {
        lens.stop()
        run.close()
        dismiss()
    }
    private func announce() {
        guard let line = run.takeAnnouncement() else { return }
        UIAccessibility.post(notification: .announcement, argument: line)
        if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    }
}

#if DEBUG && HOMER_REHEARSAL
/// A top-down carton for offline rehearsals. Draw a second layer on
/// the next sample so the resident can compare two distinct photos.
private enum CartonDrawing {
    static func view(_ step: Int) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 800, height: 540), format: format)
            .jpegData(withCompressionQuality: 0.85) { _ in
                func rounded(
                    _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ color: UIColor
                ) {
                    color.setFill()
                    UIBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius).fill()
                }
                func shade(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
                    .init(red: r / 255, green: g / 255, blue: b / 255, alpha: 1)
                }
                let blue = shade(82, 140, 174)
                rounded(0, 0, 800, 540, 0, shade(35, 61, 49))
                rounded(85, 67, 630, 406, 16, shade(193, 132, 78))
                rounded(162, 8, 476, 524, 14, shade(221, 173, 114))
                rounded(162, 50, 476, 440, 12, shade(122, 74, 44))
                rounded(179, 68, 442, 406, 8, shade(228, 209, 178))
                for x: CGFloat in [289, 493] {
                    for y: CGFloat in [164, 362] {
                        rounded(x + 34, y - 34, 63, 82, 30, blue)
                        rounded(x + 44, y - 21, 41, 56, 23, shade(228, 209, 178))
                        rounded(x - 70, y - 63, 151, 151, 75, shade(178, 153, 123))
                        rounded(x - 72, y - 72, 144, 144, 72, blue)
                        rounded(x - 64, y - 64, 128, 128, 64, shade(223, 235, 241))
                        rounded(x - 59, y - 59, 118, 118, 59, shade(38, 81, 112))
                        rounded(x - 43, y - 39, 86, 86, 43, shade(53, 104, 135))
                    }
                }
                if step > 0 {
                    rounded(211, 232, 378, 185, 14, shade(185, 83, 52))
                    rounded(206, 222, 378, 176, 14, shade(225, 129, 91))
                    for x: CGFloat in [240, 254, 528, 542] {
                        rounded(x, 222, 6, 176, 2, shade(249, 214, 181))
                    }
                }
            }
    }
}
#endif
