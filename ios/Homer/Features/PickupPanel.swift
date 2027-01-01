import HomerDomain
import SwiftUI

/// This view has no reference to the work underneath the public guide.
/// Returning a topic reveals that discussion, without performing its action.
struct PickupPanel: View {
    private typealias Key = PickupWords.Phrase
    private typealias Field = PickupReview.Field
    private typealias Page = PickupReview.Page
    private enum Spot: Hashable {
        case title, result
        case field(Field)
    }

    @State private var plan: PickupReview
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    @AccessibilityFocusState private var focus: Spot?
    @FocusState private var editing: Field?
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 52
    private let leave: (TruckGuide.Phrase?, Bool) -> Void

    init(spanish: Bool, leave: @escaping (TruckGuide.Phrase?, Bool) -> Void) {
        _plan = State(initialValue: PickupReview(spanish: spanish))
        self.leave = leave
    }

    private var words: PickupWords { PickupWords(spanish: plan.spanish) }
    private var guide: TruckGuide { TruckGuide(spanish: plan.spanish) }
    private func speech(_ line: String, spanish: Bool? = nil) -> Text {
        var value = AttributedString(line)
        value.languageIdentifier = (spanish ?? plan.spanish) ? "es" : "en"
        return Text(value)
    }
    private func phrase(_ key: Key) -> Text { speech(words(key)) }

    var body: some View {
        let shown = plan.revision
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    if let page = plan.page {
                        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                            speech(guide[.danger]).font(.headline).foregroundStyle(HomerTheme.danger)
                                .accessibilityIdentifier("pickup.danger")
                            if !plan.path.isEmpty { navigation(shown) }
                            phrase(page.title)
                                .font(HomerTheme.heading)
                                .accessibilityAddTraits(.isHeader)
                                .accessibilityIdentifier("pickup.question")
                                .accessibilityFocused($focus, equals: .title)
                            phrase(page.note)
                            if page.sheet {
                                worksheet(shown)
                            } else if let script = page.script {
                                response(page, script, shown)
                            } else {
                                choices(page, shown)
                            }
                            Button {
                                finish(.pickup, shown)
                            } label: {
                                Label {
                                    phrase(.toHelp)
                                } icon: {
                                    Image(systemName: "arrow.left")
                                }.frame(minHeight: 44)
                            }.accessibilityIdentifier("pickup.return")
                            ForEach(TruckLine.both()) { line in PublicTruckLine(text: guide, line: line) }
                            phrase(.privacy).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .homerContent()
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .id(shown)
                .task(id: shown) {
                    await Task.yield()
                    guard !Task.isCancelled, phase == .active, plan.revision == shown, plan.page != nil else { return }
                    if let issue = plan.check?.errors.first,
                        let field = Field.allCases.first(where: { $0.matches(issue) })
                    {
                        proxy.scrollTo(Spot.field(field), anchor: .center)
                        editing = field
                        focus = .field(field)
                    } else if plan.check?.result != nil {
                        proxy.scrollTo(Spot.result, anchor: .top)
                        focus = .result
                    } else {
                        focus = .title
                    }
                }
            }
            .homerScreen()
            .navigationTitle(phrase(.short))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        finish(nil, shown)
                    } label: {
                        speech(guide[.close])
                    }.accessibilityIdentifier("pickup.close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        act(.switchLanguage, shown)
                    } label: {
                        speech(guide[plan.spanish ? .english : .spanish], spanish: !plan.spanish)
                    }.accessibilityIdentifier("pickup.language")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    if let field = editing {
                        if field != .need {
                            Button {
                                guard shown == plan.revision, phase == .active, editing == field else { return }
                                editing = field == .left ? .wait : .need
                            } label: {
                                phrase(.next)
                            }
                            .accessibilityIdentifier("pickup.next")
                        }
                        Spacer()
                        Button {
                            guard shown == plan.revision, phase == .active, editing == field else { return }
                            editing = nil
                        } label: {
                            phrase(.done)
                        }
                        .accessibilityIdentifier("pickup.done")
                    }
                }
            }
        }
        .privacySensitive()
        .environment(\.locale, Locale(identifier: plan.spanish ? "es_US" : "en_US"))
        .accessibilityAction(.escape) { finish(.pickup, shown) }
        .accessibilityHidden(phase != .active)
        .overlay { if phase != .active { HomerTheme.canvas.ignoresSafeArea() } }
        .onChange(of: phase) { _, next in
            guard next != .active else { return }
            editing = nil
            focus = nil
            plan.hide()
        }
    }

    private func navigation(_ shown: UUID) -> some View {
        let layout =
            size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            Button {
                act(.back, shown)
            } label: {
                Label {
                    phrase(.back)
                } icon: {
                    Image(systemName: "chevron.left")
                }.frame(minHeight: 44)
            }.accessibilityIdentifier("pickup.back")
            if !size.isAccessibilitySize { Spacer(minLength: 0) }
            Button {
                act(.restart, shown)
            } label: {
                phrase(.restart).frame(minHeight: 44)
            }.accessibilityIdentifier("pickup.restart")
        }.font(.subheadline.weight(.medium))
    }

    private func choices(_ page: Page, _ shown: UUID) -> some View {
        ForEach(page.options, id: \.self) { option in
            Button {
                act(.choose(option), shown)
            } label: {
                HStack(spacing: 12) {
                    phrase(option).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: option == .timing ? "clock" : "chevron.right").accessibilityHidden(true)
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("pickup.choose." + option.rawValue)
        }
    }

    private func request(_ script: Key) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            speech("“" + words(script) + "”")
                .font(.system(.title3, design: .serif))
                .accessibilityIdentifier("pickup.request." + script.rawValue)
            if plan.spanish {
                speech(guide[.show]).font(.subheadline.weight(.semibold)).foregroundStyle(HomerTheme.secondaryInk)
                speech("“" + PickupWords()(script) + "”", spanish: false)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityIdentifier("pickup.english." + script.rawValue)
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder private func response(_ page: Page, _ script: Key, _ shown: UUID) -> some View {
        speech(guide[.askOffice]).font(.headline)
        request(script)
        if page.access {
            phrase(.deposit)
            choices(page, shown)
            phrase(.timingHint).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            phrase(.access).font(.headline).accessibilityAddTraits(.isHeader)
            request(.accessAsk)
            phrase(.curb)
        }
        phrase(.keep)
        phrase(.toIssue).font(.headline).accessibilityAddTraits(.isHeader)
        ForEach(page.issues, id: \.self) { topic in
            Button {
                finish(topic, shown)
            } label: {
                Label {
                    speech(guide[topic])
                } icon: {
                    Image(systemName: "lifepreserver")
                }.frame(minHeight: 44)
            }
            .accessibilityIdentifier("pickup.issue." + topic.rawValue)
        }
        phrase(.route).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        DisclosureGroup {
            ForEach(PickupWords.references, id: \.self) { reference in
                if let url = reference.url {
                    Link(destination: url) {
                        Label {
                            phrase(reference)
                        } icon: {
                            Image(systemName: "arrow.up.right")
                        }.frame(minHeight: 44)
                    }.accessibilityIdentifier("pickup.reference." + reference.rawValue)
                }
            }
        } label: {
            phrase(.sources).font(.headline).frame(minHeight: 44)
        }
    }

    // Multiline editing preserves a pasted line break. Stripping it, or
    // truncating a long paste to four digits, could change the conclusion.
    private func field(_ key: Field, _ shown: UUID) -> some View {
        let binding = Binding<String>(
            get: { shown == plan.revision ? plan.text(key) : "" },
            set: { value in
                guard phase == .active else { return }
                plan.edit(key, value, from: shown)
            })
        let problem = plan.check?.errors.first { key.matches($0) }
        return VStack(alignment: .leading, spacing: 6) {
            phrase(key.label).font(.body.weight(.medium))
            phrase(key.hint).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            TextEditor(text: binding)
                .keyboard(.numberPad)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .writingToolsBehavior(.disabled)
                .privacySensitive()
                .scrollContentBackground(.hidden)
                .monospacedDigit()
                .frame(height: max(height, 44))
                .padding(.horizontal, 8)
                .background(HomerTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(
                            problem == nil ? HomerTheme.secondaryInk : HomerTheme.danger,
                            lineWidth: problem == nil ? 1 : 2
                        )
                        .allowsHitTesting(false)
                }
                .accessibilityLabel(phrase(key.label))
                .accessibilityHint(phrase(problem ?? key.hint))
                .accessibilityIdentifier("pickup." + key.rawValue)
                .accessibilityFocused($focus, equals: .field(key))
                .focused($editing, equals: key)
            if let problem {
                phrase(problem).font(.subheadline.weight(.medium))
                    .foregroundStyle(HomerTheme.danger)
                    .accessibilityIdentifier("pickup.error." + key.rawValue)
            }
        }.id(Spot.field(key))
    }

    @ViewBuilder private func worksheet(_ shown: UUID) -> some View {
        let revision = plan.entry
        phrase(.minutes).font(.headline)
        if plan.check?.errors.isEmpty == false {
            phrase(.invalid).font(.headline).foregroundStyle(HomerTheme.danger)
        }
        ForEach(Field.allCases, id: \.self) { key in field(key, shown) }
        Button {
            act(.calculate(revision), shown)
        } label: {
            phrase(.compute)
        }
        .buttonStyle(HomerPrimaryButtonStyle())
        .accessibilityIdentifier("pickup.calculate")
        if let result = plan.check?.result { reading(result) }
        phrase(.privateTime).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }

    private func reading(_ result: PickupReview.Reading) -> some View {
        let lines = result.details(words)
        return VStack(alignment: .leading, spacing: 10) {
            Divider()
            speech(result.summary(words)).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("pickup.result")
                .accessibilityFocused($focus, equals: .result)
            phrase(result.advice)
            ForEach(lines.indices, id: \.self) { i in
                LabeledContent {
                    speech(lines[i].duration).monospacedDigit().fontWeight(.semibold)
                } label: {
                    speech(lines[i].label)
                }
            }
            phrase(.estimate).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            Divider()
        }.id(Spot.result)
    }

    private func act(_ action: PickupReview.Action, _ shown: UUID) {
        guard phase == .active, plan.apply(action, from: shown) else { return }
        editing = nil
        focus = nil
    }

    private func finish(_ target: TruckGuide.Phrase?, _ shown: UUID) {
        let action: PickupReview.Action
        if let target, target != .pickup { action = .issue(target) } else { action = .leave }
        guard phase == .active, plan.apply(action, from: shown) else { return }
        editing = nil
        leave(target, plan.spanish)
    }
}
