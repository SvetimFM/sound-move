import HomerDomain
import SwiftUI

/// The only inputs are language and a way back to public help.
struct PriceChangePanel: View {
    enum Exit { case higher, held, close }
    private typealias Key = PriceChangeReview.Key
    private typealias Page = PriceChangeReview.Page

    @State private var check: PriceChangeReview
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    @AccessibilityFocusState private var question: Bool
    private let leave: (Exit, Bool) -> Void

    init(spanish: Bool, leave: @escaping (Exit, Bool) -> Void) {
        _check = State(initialValue: PriceChangeReview(spanish: spanish))
        self.leave = leave
    }

    private var words: PriceChangeWords { PriceChangeWords(spanish: check.spanish) }
    private var guide: TruckGuide { TruckGuide(spanish: check.spanish) }

    private func speech(_ line: String, spanish: Bool? = nil) -> Text {
        var phrase = AttributedString(line)
        phrase.languageIdentifier = (spanish ?? check.spanish) ? "es" : "en"
        return Text(phrase)
    }
    private func phrase(_ key: Key) -> Text { speech(words(key)) }

    var body: some View {
        let shown = check.revision
        NavigationStack {
            ScrollView {
                if let page = check.page {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                        speech(guide[.danger]).font(.headline).foregroundStyle(HomerTheme.danger)
                            .accessibilityIdentifier("price.danger")
                        if !check.path.isEmpty { navigation(shown) }
                        phrase(page.title).font(HomerTheme.heading)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("price.question")
                            .accessibilityFocused($question)
                        if page.script.isEmpty { question(page, shown) } else { request(page) }
                        exits(shown)
                        if !page.notes.isEmpty { sources(page) }
                        ForEach(TruckLine.both()) { line in
                            PublicTruckLine(text: guide, line: line)
                        }
                        phrase(.personal).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .homerContent()
                }
            }
            .id(shown)
            .task(id: shown) {
                await Task.yield()
                guard !Task.isCancelled, phase == .active, check.revision == shown, check.page != nil else { return }
                question = true
            }
            .homerScreen()
            .navigationTitle(phrase(.short))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        exit(.close, shown)
                    } label: {
                        speech(guide[.close])
                    }
                    .accessibilityIdentifier("price.close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        follow(.switchLanguage, shown)
                    } label: {
                        speech(guide[check.spanish ? .english : .spanish], spanish: !check.spanish)
                    }
                    .accessibilityIdentifier("price.language")
                }
            }
        }
        .privacySensitive()
        .environment(\.locale, Locale(identifier: check.spanish ? "es_US" : "en_US"))
        .accessibilityAction(.escape) { exit(.higher, shown) }
        .accessibilityHidden(phase != .active)
        .overlay { if phase != .active { HomerTheme.canvas.ignoresSafeArea() } }
    }

    private func navigation(_ shown: UUID) -> some View {
        let layout =
            size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            Button {
                follow(.back, shown)
            } label: {
                Label {
                    phrase(.back)
                } icon: {
                    Image(systemName: "arrow.left")
                }.frame(minHeight: 44)
            }.accessibilityIdentifier("price.back")
            if !size.isAccessibilitySize { Spacer(minLength: 0) }
            Button {
                follow(.restart, shown)
            } label: {
                phrase(.restart).frame(minHeight: 44)
            }
            .accessibilityIdentifier("price.restart")
        }.font(.subheadline.weight(.medium))
    }

    @ViewBuilder private func question(_ page: Page, _ shown: UUID) -> some View {
        phrase(page.note)
        VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            ForEach(page.options, id: \.self) { pick in
                Button {
                    follow(.choose(pick), shown)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        phrase(pick).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("price.choose." + pick.rawValue)
            }
        }
        if page.title == .first {
            phrase(.unsure).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    @ViewBuilder private func request(_ page: Page) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            speech("“" + page.request(spanish: check.spanish) + "”")
                .font(.system(.title3, design: .serif))
                .accessibilityIdentifier("price.request")
            if check.spanish {
                speech(guide[.show]).font(.subheadline.weight(.medium)).foregroundStyle(HomerTheme.secondaryInk)
                speech("“" + page.request(spanish: false) + "”", spanish: false)
                    .environment(\.locale, Locale(identifier: "en_US"))
                    .accessibilityIdentifier("price.request.en")
            }
        }.textSelection(.enabled).homerSurface()
        phrase(page.note)
        speech(words(.safety) + " " + words(.hold)).font(.subheadline)
    }

    private func exits(_ shown: UUID) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Button {
                exit(.higher, shown)
            } label: {
                Label {
                    phrase(.returnHelp)
                } icon: {
                    Image(systemName: "arrow.left")
                }.frame(minHeight: 44)
            }.accessibilityIdentifier("price.return")
            Button {
                exit(.held, shown)
            } label: {
                Label {
                    phrase(.held)
                } icon: {
                    Image(systemName: "lifepreserver")
                }.frame(minHeight: 44)
            }.accessibilityIdentifier("price.held")
        }.font(.body.weight(.medium))
    }

    private func sources(_ page: Page) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            phrase(.why).font(.headline).accessibilityAddTraits(.isHeader)
            speech(check.path.map { words($0) }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                .accessibilityLabel(phrase(.heading))
                .accessibilityValue(speech(check.path.map { words($0) }.joined(separator: ". ")))
            ForEach(page.notes, id: \.self) { note in
                phrase(note).accessibilityIdentifier("price.note." + note.rawValue)
            }
            phrase(.record)
            phrase(.scopeNote).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if !page.sites.isEmpty {
                phrase(.links).font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(page.sites, id: \.self) { key in
                    if let url = key.url {
                        Link(destination: url) {
                            Label {
                                phrase(key)
                            } icon: {
                                Image(systemName: "arrow.up.right")
                            }.frame(minHeight: 44)
                        }.accessibilityIdentifier("price.reference." + key.rawValue)
                    }
                }
            }
            phrase(.date).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }
    private func follow(_ action: PriceChangeReview.Action, _ shown: UUID) {
        guard phase == .active, check.apply(action, from: shown) else { return }
        question = false
    }
    private func exit(_ destination: Exit, _ shown: UUID) {
        guard phase == .active, check.apply(.leave, from: shown) else { return }
        leave(destination, check.spanish)
    }
}
