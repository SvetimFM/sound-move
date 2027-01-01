import HomerContracts
import HomerDomain
import SwiftUI

/// With no workspace, this opens a blank, local letter. The public truck
/// guide never reaches through its cover to retrieve a private inventory.
struct LossButton: View {
    var work: MoveWorkspace? = nil
    var spanish = false
    var report: UUID? = nil
    @State private var presenting = false
    @AccessibilityFocusState private var restore: Bool
    var body: some View {
        let w = LossWords(spanish: spanish)
        Button {
            presenting = true
        } label: {
            Label {
                Text(verbatim: w[report == nil ? .start : .chooseReport])
            } icon: {
                Image(systemName: "doc.text")
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier(report == nil ? "claim.open" : "claim.report")
        .accessibilityFocused($restore)
        .openCover(isPresented: $presenting, onDismiss: { restore = true }) {
            LossWorkspace(work: work, spanish: spanish, report: report)
        }
    }
}

struct LossWorkspace: View {
    typealias Key = LossWords.Key
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.verticalSizeClass) private var height
    @State private var desk: LossPresentation
    @State private var discarding = false
    @State private var stopLine = false
    @FocusState private var focused: Key?
    @AccessibilityFocusState private var notice: Bool
    @AccessibilityFocusState private var heading: Bool

    init(work: MoveWorkspace?, spanish: Bool, report: UUID?) {
        _desk = State(initialValue: LossPresentation(work: work, spanish: spanish, report: report))
    }
    private var w: LossWords { desk.words }
    private var step: LossSession.Step { desk.flow.step }
    private var busy: Bool { desk.request != nil }
    private var sticky: Bool { !size.isAccessibilitySize && height != .compact }
    private var canUse: Bool { desk.ready && desk.open }

    var body: some View {
        @Bindable var desk = desk
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        if !desk.ready {
                            ProgressView(w[.viewing])
                        } else if !desk.open {
                            Text(verbatim: w[.missingStore]).font(HomerTheme.heading)
                                .accessibilityIdentifier("claim.stale")
                        } else {
                            top
                            if let issue = desk.issue {
                                Label {
                                    Text(verbatim: issue.message(w))
                                } icon: {
                                    Image(systemName: "exclamationmark.triangle")
                                }
                                .foregroundStyle(HomerTheme.danger)
                                .accessibilityFocused($notice)
                                .accessibilityIdentifier("claim.problem")
                                .id("notice")
                            }
                            contents
                            if !sticky { controls }
                        }
                    }.homerContent()
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if canUse && sticky {
                        controls.homerContent().padding(.vertical, -8)
                            .background(HomerTheme.canvas)
                            .overlay(alignment: .top) { Divider() }
                    }
                }
                .onChange(of: desk.revision) { _, _ in
                    let issue = desk.issue
                    focused = nil
                    if let issue {
                        if let field = issue.field, step == .line || step == .shipment {
                            proxy.scrollTo(field, anchor: .center)
                            focused = field
                        } else {
                            proxy.scrollTo("notice", anchor: .top)
                            notice = true
                        }
                    } else {
                        proxy.scrollTo("heading", anchor: .top)
                        heading = true
                    }
                }
            }
            .homerScreen()
            .navigationTitle(w[.letterShort]).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(w[.close], action: close).accessibilityIdentifier("claim.close")
                }
                if canUse {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            focused = nil
                            desk.changeLanguage()
                        } label: {
                            Text(verbatim: w[.language]).accessibilityHint(w[.switchHelp])
                        }.barButton(off: busy).accessibilityIdentifier("claim.language")
                    }
                }
            }
        }
        .privacySensitive()
        .environment(\.locale, desk.language)
        .interactiveDismissDisabled()
        .accessibilityAction(.escape, close)
        .alert(w[.discard], isPresented: $discarding) {
            Button(w[.leave], role: .destructive) {
                desk.request = nil
                dismiss()
            }
            Button(w[.cancel], role: .cancel) {}
        } message: {
            Text(verbatim: w[.forget])
        }
        .alert(w[.dropChanges], isPresented: $stopLine) {
            Button(w[.stopEdit], role: .destructive) { desk.transition { $0.back() } }
            Button(w[.cancel], role: .cancel) {}
        }
        .task(id: desk.owner) { await desk.observe() }
        .task(id: desk.request?.id) { if let job = desk.request { await desk.build(job) } }
        .openCover(item: $desk.packet) { packet in
            LossPacketSheet(desk: desk, packet: packet)
        }
        .openSheet(item: $desk.paper) { paper in
            if let work = desk.work { LossPageSheet(desk: desk, work: work, paper: paper) }
        }
        .openSheet(item: $desk.activity) { share in
            if desk.open { HelperActivity(share: share) { desk.activity = nil } }
        }
    }
    private func close() {
        focused = nil
        if desk.pending && desk.open {
            discarding = true
        } else {
            desk.request = nil
            dismiss()
        }
    }
    private var top: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Text(verbatim: "\(w[.progress]) \(step.number) / 4").font(.headline).foregroundStyle(
                HomerTheme.secondaryInk)
            Text(verbatim: w[step.title]).font(HomerTheme.display)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($heading).accessibilityIdentifier("claim.title")
            if desk.flow.letter.practice {
                Text(verbatim: w[.practice]).font(.headline).foregroundStyle(HomerTheme.warning)
            }
        }
        .id("heading")
    }
    @ViewBuilder private var contents: some View {
        switch step {
        case .guide: LossGuide(desk: desk)
        case .shipment: LossShipment(desk: desk, focus: $focused)
        case .property: LossProperty(desk: desk)
        case .line: LossItemEditor(desk: desk, focus: $focused)
        case .evidence:
            if let work = desk.work { LossEvidencePicker(desk: desk, work: work) }
        case .preview:
            if let check = desk.flow.consent { LossFinalReview(desk: desk, review: check.review) }
        case .stale: EmptyView()
        }
    }
    private func back() {
        focused = nil
        if step == .line && desk.flow.dirtyLine { stopLine = true } else { desk.transition { $0.back() } }
    }
    private var actionLabel: Key {
        switch step {
        case .line: desk.flow.updating ? .updatedRow : .saveRow
        case .evidence: .doneProof
        case .property: .preview
        default: .proceed
        }
    }
    private var controls: some View {
        let layout = sticky ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 10))
        return layout {
            if step != .guide && step != .evidence {
                Button(w[step == .preview ? .edit : step == .line ? .stopEdit : .back], action: back)
                    .frame(minHeight: 44).accessibilityIdentifier("claim.back")
            }
            if step != .preview {
                Button(w[actionLabel]) {
                    focused = nil
                    desk.advance()
                }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("claim.next")
            } else {
                Spacer(minLength: 0)
                Button(w[.close], action: close).frame(minHeight: 44).accessibilityIdentifier("claim.finish")
            }
        }
        .fixedSize(horizontal: false, vertical: true).disabled(busy)
    }
}
