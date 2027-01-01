import HomerDomain
import SwiftUI

private func paymentText(_ value: String, spanish: Bool) -> Text {
    var words = AttributedString(value)
    words.languageIdentifier = spanish ? "es" : "en"
    return Text(words)
}

struct PaymentHelpButton: View {
    var work: MoveWorkspace?
    var offerID: UUID?
    var incoming: IncomingMessage?
    var spanish = false
    var start: PublicStart?
    var overDraft = false
    @State private var open = false

    enum PublicStart { case menu, request, recovery }

    private var prompt: PaymentWords.Phrase {
        switch start {
        case .recovery: .sentEntry
        case .request: .pressureEntry
        default: .entry
        }
    }
    private var identifier: String {
        switch start {
        case .recovery: "truck.sent.payment"
        case .request: "truck.pressure.payment"
        default: "payment.help"
        }
    }

    var body: some View {
        Button {
            open = true
        } label: {
            Label {
                paymentText(PaymentWords(spanish: spanish)(prompt), spanish: spanish)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "creditcard.trianglebadge.exclamationmark")
            }
            .frame(minHeight: 44)
            .multilineTextAlignment(.leading)
        }
        .accessibilityIdentifier(identifier)
        .openSheet(isPresented: $open) {
            PaymentHelp(
                work: start == nil ? work : nil, offerID: start == nil ? offerID : nil,
                incoming: start == nil ? incoming : nil, spanish: spanish,
                recovery: start == .recovery, fromGuide: start != nil, allowsExcerpt: !overDraft
            )
        }
    }
}

/// Public help takes no move data. An offer can add a private reminder to
/// this same review. Only topic keys outlive checking an excerpt.
private struct PaymentHelp: View {
    typealias Word = PaymentWords.Phrase
    let work: MoveWorkspace?
    let offerID: UUID?
    let fromGuide: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @State private var session: PaymentHelpSession
    @State private var company: CompanyAlert?
    @State private var showingGuide = false
    @State private var excerpt = ""
    @FocusState private var editing: Bool
    @AccessibilityFocusState private var focus: Focus?
    private enum Focus: Hashable { case top, review }

    init(
        work: MoveWorkspace?, offerID: UUID?, incoming: IncomingMessage?, spanish: Bool,
        recovery: Bool, fromGuide: Bool, allowsExcerpt: Bool
    ) {
        self.work = work
        self.offerID = offerID
        self.fromGuide = fromGuide
        _session = State(
            initialValue: .init(
                spanish: spanish, recovery: recovery, message: incoming, allowsExcerpt: allowsExcerpt))
    }

    private var t: PaymentWords { session.words }
    private func text(_ key: Word) -> Text { paymentText(t(key), spanish: session.spanish) }

    private func discardText() {
        editing = false
        excerpt = ""
    }

    private func finish() {
        discardText()
        session.close()
        dismiss()
    }

    var body: some View {
        let visit = session.screen
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    text(session.recovery ? .after : .before)
                        .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($focus, equals: .top)
                    text(session.recovery ? .sent : .first)
                    text(session.recovery ? .truth : .codeWarning).font(.subheadline.weight(.medium))
                    Button {
                        guard visit == session.screen else { return }
                        discardText()
                        session.changeTask(on: visit)
                    } label: {
                        text(session.recovery ? .switchRequest : .switchSent)
                            .frame(minHeight: 44).fixedSize(horizontal: false, vertical: true)
                    }.buttonStyle(.bordered).accessibilityIdentifier("payment.switch")
                    if session.recovery { afterPayment(visit) } else { beforePayment(visit) }
                    text(.privacy).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    Button {
                        finish()
                    } label: {
                        text(.finish).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("payment.end")
                }.homerContent()
            }
            .id(session.recovery ? "after-\(session.spanish)" : "before-\(session.spanish)")
            .scrollDismissesKeyboard(.interactively)
            .privacySensitive()
            .homerScreen()
            .navigationTitle(text(.helpTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        finish()
                    } label: {
                        text(.finish)
                    }.accessibilityIdentifier("payment.done")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        guard visit == session.screen else { return }
                        discardText()
                        session.switchLanguage(on: visit)
                    } label: {
                        paymentText(t(.language), spanish: !session.spanish)
                    }.accessibilityIdentifier("payment.language")
                }
                if !fromGuide {
                    ToolbarItem(placement: .topBarTrailing) {
                        TruckGuideShortcut(isPresented: $showingGuide, spanish: session.spanish)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button {
                        editing = false
                    } label: {
                        text(.finish)
                    }
                }
            }
        }
        .environment(\.locale, Locale(identifier: session.spanish ? "es_US" : "en_US"))
        .openSheet(item: $company) { alert in
            if let work { CompanyEvidenceSheet(work: work, alert: alert) }
        }
        .onChange(of: session.recovery) { _, _ in focus = .top }
        .onChange(of: session.spanish) { _, _ in focus = .top }
        .onChange(of: scene) { _, next in
            if next == .background {
                discardText()
                session.clear()
            }
        }
        .onChange(of: showingGuide) { _, visible in if visible { discardText() } }
        .onChange(of: company?.id) { _, id in
            if id != nil {
                discardText()
                session.clear()
            }
        }
        .onChange(of: work?.app.household?.id) { _, _ in finish() }
        .onDisappear {
            discardText()
            if !showingGuide && company == nil { session.clear() }
        }
    }

    private func question(_ key: Word) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            text(key).textSelection(.enabled)
            if session.spanish {
                text(.show).font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                paymentText(PaymentWords()(key), spanish: false).textSelection(.enabled)
            }
        }
    }

    @ViewBuilder private var office: some View {
        let context = PaymentContext(work?.board, offerID: offerID, now: Date())
        VStack(alignment: .leading, spacing: 10) {
            text(.office).font(.headline).accessibilityAddTraits(.isHeader)
            if context.missingOffer {
                Label {
                    text(.gone)
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .foregroundStyle(HomerTheme.warning)
            } else if context.company != nil {
                if session.spanish { text(.context).font(.subheadline.weight(.medium)) }
                if let company = context.company { Text(verbatim: company).font(.headline) }
                if let alert = context.reminder {
                    Label {
                        paymentText(alert, spanish: false)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle")
                    }
                    .foregroundStyle(HomerTheme.warning)
                }
                if let work, let alert = context.alert {
                    CompanyAlertButton(work: work, alert: alert, showing: $company)
                    text(.record).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            question(.verify)
            if let registry = context.registry {
                Link(destination: registry) { text(.registry).frame(minHeight: 44) }
            }
        }.homerSurface()
    }

    @ViewBuilder private func beforePayment(_ visit: UUID) -> some View {
        office
        if session.allowsExcerpt {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 12) {
                    text(.read).font(.subheadline)
                    text(.clears).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    TextField(text: $excerpt, axis: .vertical) { text(.excerpt) }
                        .lineLimit(2...4).textFieldStyle(.roundedBorder)
                        .focused($editing).accessibilityIdentifier("payment.excerpt")
                        .writingToolsBehavior(.disabled).textInputAutocapitalization(.never)
                        .autocorrectionDisabled().privacySensitive()
                    Button {
                        guard visit == session.screen, !showingGuide, company == nil, scene == .active else { return }
                        session.check(excerpt, on: visit)
                        discardText()
                        focus = .review
                    } label: {
                        text(.check).frame(minHeight: 44)
                    }.buttonStyle(.bordered).disabled(excerpt.isEmpty)
                        .accessibilityIdentifier("payment.check")
                }.padding(.top, 10)
            } label: {
                text(.reviewWords).frame(minHeight: 44)
            }
            .accessibilityElement(children: .contain).accessibilityIdentifier("payment.words")
        }
        VStack(alignment: .leading, spacing: 10) {
            text(.here).font(.headline).accessibilityAddTraits(.isHeader)
            text(.choose).font(.subheadline)
            if let feedback = session.feedback {
                paymentText(feedback, spanish: session.spanish).font(.subheadline)
                    .accessibilityFocused($focus, equals: .review)
                    .accessibilityIdentifier("payment.feedback")
            }
            ForEach(session.review.topics, id: \.self) { topic in
                Toggle(
                    isOn: Binding(
                        get: { session.review.chosen.contains(topic) },
                        set: { session.choose(topic, $0, on: visit) }
                    )
                ) {
                    VStack(alignment: .leading, spacing: 3) {
                        if session.review.matches?.contains(topic) == true {
                            text(.marked).font(.caption).foregroundStyle(HomerTheme.warning)
                        }
                        paymentText(session.spanish ? topic.nameES : topic.name, spanish: session.spanish)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(minHeight: 44).accessibilityIdentifier("payment.topic." + topic.rawValue)
                if session.review.chosen.contains(topic) {
                    paymentText(session.spanish ? topic.actionES : topic.action, spanish: session.spanish)
                        .font(.subheadline).textSelection(.enabled)
                }
                Divider()
            }
        }
        sources(PaymentWords.beforeLinks)
    }

    @ViewBuilder private func afterPayment(_ visit: UUID) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            text(.provider).font(.headline).accessibilityAddTraits(.isHeader)
            question(.request)
        }.homerSurface()
        text(.what).font(.headline).accessibilityAddTraits(.isHeader)
        ForEach(PaymentRecovery.allCases, id: \.self) { method in
            DisclosureGroup(
                isExpanded: Binding(
                    get: { session.expanded.contains(method) },
                    set: { session.reveal(method, $0, on: visit) }
                )
            ) {
                paymentText(session.spanish ? method.actionES : method.action, spanish: session.spanish)
                    .padding(.vertical, 8).textSelection(.enabled)
            } label: {
                paymentText(session.spanish ? method.nameES : method.name, spanish: session.spanish)
                    .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
            }.accessibilityIdentifier("payment.method." + method.rawValue)
        }
        text(.preserve).homerSurface()
        text(.also).font(.headline).accessibilityAddTraits(.isHeader)
        ForEach(PaymentWords.extra, id: \.self) { key in
            DisclosureGroup(
                isExpanded: Binding(
                    get: { session.more.contains(key) },
                    set: { session.revealMore(key, $0, on: visit) }
                )
            ) {
                if let step = t.step(key) {
                    paymentText(step, spanish: session.spanish)
                        .padding(.vertical, 8).textSelection(.enabled)
                }
            } label: {
                text(key).frame(minHeight: 44)
            }
            .accessibilityIdentifier("payment.more." + key.rawValue)
        }
        sources(PaymentWords.afterLinks)
    }

    private func sources(_ keys: [Word]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            text(.online).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            ForEach(keys, id: \.self) { key in
                if let url = t.reference(key) {
                    Link(destination: url) {
                        Label {
                            text(key)
                        } icon: {
                            Image(systemName: "arrow.up.right").accessibilityHidden(true)
                        }.frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("payment.source." + key.rawValue)
                }
            }
        }
    }
}
