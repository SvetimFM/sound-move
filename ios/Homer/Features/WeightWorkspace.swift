import HomerDomain
import SwiftUI

struct WeightButton: View {
    var work: MoveWorkspace? = nil
    var spanish = false
    var request: UUID? = nil
    var urgent = false
    @State private var presented = false
    @State private var receipt: (id: UUID, words: WeightWords)?
    @AccessibilityFocusState private var restore: Bool

    var body: some View {
        Button {
            presented = true
        } label: {
            Label {
                Text(verbatim: WeightWords(spanish: spanish)[urgent ? .live : .open])
            } icon: {
                Image(systemName: "scalemass")
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier(request == nil ? "weight.open" : "weight.request")
        .accessibilityFocused($restore)
        .openCover(isPresented: $presented, onDismiss: { restore = true }) {
            WeightWorkspace(work: work, spanish: spanish, request: request) { id, words in
                receipt = (id, words)
            }
        }
        if let work, let receipt, work.board.journal.contains(where: { $0.id == receipt.id }) {
            WeightHistoryLink(work: work, words: receipt.words)
        }
    }
}

struct WeightHistoryLink: View {
    let work: MoveWorkspace
    let words: WeightWords

    var body: some View {
        MoveRowLink(
            work: work, destination: .history, title: words[.saved],
            detail: TruckWords(spanish: words.spanish)[.activity]
        )
        .accessibilityIdentifier("weight.receipt")
    }
}

struct WeightWorkspace: View {
    typealias Key = WeightWords.Key
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.scenePhase) private var phase
    @State var desk: WeightPresentation
    @State private var discarding = false
    @State private var resetting = false
    @FocusState var writing: WeightField?
    @AccessibilityFocusState private var heading: Bool
    @AccessibilityFocusState private var warning: Bool

    private let receipt: (UUID, WeightWords) -> Void
    init(work: MoveWorkspace?, spanish: Bool, request: UUID?, receipt: @escaping (UUID, WeightWords) -> Void) {
        self.receipt = receipt
        _desk = State(initialValue: WeightPresentation(work: work, spanish: spanish, request: request))
    }
    var w: WeightWords { desk.w }
    var flow: WeightSession { desk.session }
    private var sticky: Bool { !size.isAccessibilitySize && height != .compact && writing == nil }
    var body: some View {
        @Bindable var desk = desk
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        if !desk.ready {
                            ProgressView(w[.loading])
                        } else if !desk.open {
                            heading(.stale).accessibilityIdentifier("weight.stale")
                        } else {
                            if desk.practice {
                                Text(verbatim: w[.sample]).font(.headline).foregroundStyle(HomerTheme.warning)
                            }
                            heading(flow.step == .guide ? .live : flow.title)
                                .id("top").accessibilityFocused($heading)
                                .accessibilityIdentifier("weight.heading")
                            if let issue = desk.issue, issue.field == nil {
                                Label {
                                    Text(verbatim: w[issue.reason])
                                } icon: {
                                    Image(systemName: "exclamationmark.triangle")
                                }
                                .foregroundStyle(HomerTheme.danger).accessibilityFocused($warning)
                                .accessibilityIdentifier("weight.problem").id("problem")
                            }
                            content
                            if !sticky { controls }
                        }
                    }.homerContent()
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if sticky && desk.open && desk.ready {
                        controls.homerContent().padding(.vertical, -8)
                            .background(HomerTheme.canvas)
                            .overlay(alignment: .top) { Divider() }
                    }
                }
                .onChange(of: desk.focusChange) { _, _ in
                    writing = nil
                    if let field = desk.focusField, flow.step == .readings {
                        proxy.scrollTo(field, anchor: .center)
                        writing = field
                    } else if desk.issue != nil {
                        proxy.scrollTo("problem", anchor: .top)
                        warning = true
                    } else {
                        proxy.scrollTo("top", anchor: .top)
                        heading = true
                    }
                }
            }
            .homerScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(w[.closeSheet], action: close).accessibilityIdentifier("weight.close")
                }
                if desk.open && desk.ready {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            writing = nil
                            desk.language()
                        } label: {
                            Text(verbatim: w[.switchLang])
                        }
                        .accessibilityIdentifier("weight.language")
                    }
                }
            }
            .navigationTitle(w[.heading]).navigationBarTitleDisplayMode(.inline)
        }
        .environment(\.locale, Locale(identifier: flow.spanish ? "es_MX" : "en_US"))
        .interactiveDismissDisabled()
        .accessibilityAction(.escape, close)
        .alert(w[.dismiss], isPresented: $discarding) {
            Button(w[.discard], role: .destructive) {
                desk.stop()
                dismiss()
            }
            Button(w[.cancel], role: .cancel) {}
        }
        .alert(w[.dismiss], isPresented: $resetting) {
            Button(w[.fresh], role: .destructive) { desk.change { $0.restart() } }
            Button(w[.cancel], role: .cancel) {}
        }
        .task(id: desk.owner) { await desk.observe() }
        .onChange(of: desk.savedID) { _, id in
            if let id { receipt(id, w) }
        }
        .onChange(of: phase) { _, now in
            if now == .background {
                writing = nil
                desk.suspend()
            }
        }
        .openSheet(item: $desk.activity) { share in
            if desk.open { HelperActivity(share: share) { if desk.activity?.id == share.id { desk.activity = nil } } }
        }
        .privacySensitive()
    }
    private func close() {
        writing = nil
        if flow.changed && desk.open {
            discarding = true
        } else {
            desk.stop()
            dismiss()
        }
    }
    func heading(_ key: Key) -> some View {
        Text(verbatim: w[key]).font(HomerTheme.heading)
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    func hint(_ key: Key) -> some View {
        Text(verbatim: w[key]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk).fixedSize(
            horizontal: false, vertical: true)
    }
    @ViewBuilder private var content: some View {
        switch flow.step {
        case .guide: timing
        case .readings: WeightReadings(desk: desk, focus: $writing)
        case .lines: matching
        case .result:
            if let result = flow.result { comparison(result) }
            Button(w[.fresh]) { resetting = true }.frame(minHeight: 44).accessibilityIdentifier("weight.restart")
        case .note, .question: preview
        case .saved:
            Text(verbatim: TruckWords(spanish: flow.spanish)[.activity]).accessibilityIdentifier("weight.saved")
        case .stale: EmptyView()
        }
    }
    private var controls: some View {
        let layout = sticky ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 8))
        return layout {
            if flow.step == .guide {
                Button(w[.goRead]) { desk.change { $0.enter() } }
                    .accessibilityIdentifier("weight.enter").frame(minHeight: 44)
            } else if flow.step != .saved {
                Button(w[flow.step == .result ? .edit : .back]) {
                    writing = nil
                    desk.change { $0.back() }
                }
                .frame(minHeight: 44).accessibilityIdentifier("weight.back")
            }
            switch flow.step {
            case .guide, .result:
                Button(w[.askQuestion]) { desk.change { $0.reviewQuestion() } }
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("weight.ask")
            case .readings:
                Button(w[.run]) {
                    writing = nil
                    desk.change { session throws(WeightProblem) in try session.compare() }
                }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("weight.compare")
            case .lines:
                Button(w[.takeReadings], action: desk.keepReadings)
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("weight.take")
            case .question:
                Button(w[.share], action: desk.share).disabled(!flow.approved)
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("weight.share")
            case .note:
                Button(w[.save], action: desk.save).disabled(!flow.approved)
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("weight.save")
            case .saved:
                Button(w[.closeSheet], action: close).buttonStyle(HomerPrimaryButtonStyle())
            case .stale: EmptyView()
            }
        }.fixedSize(horizontal: false, vertical: true)
    }
}
