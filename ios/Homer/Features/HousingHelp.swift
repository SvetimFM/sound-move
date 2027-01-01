import HomerDomain
import SwiftUI

private func spokenText(_ value: String, spanish: Bool) -> Text {
    var label = AttributedString(value)
    label.languageIdentifier = spanish ? "es" : "en"
    return Text(label)
}

struct HousingButton: View {
    let spanish: Bool
    @State private var showing = false
    @AccessibilityFocusState private var restore: Bool

    var body: some View {
        Button {
            showing = true
        } label: {
            Label {
                spokenText(HousingWords(spanish: spanish)(.title), spanish: spanish)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "house")
            }.frame(minHeight: 44)
        }
        .accessibilityIdentifier(spanish ? "rent.es" : "rent.open")
        .accessibilityFocused($restore)
        .openCover(isPresented: $showing, onDismiss: { restore = true }) {
            HousingHelp(spanish: spanish)
        }
    }
}

/// This view takes a language and an optional public topic. It cannot
/// open a household, receive a draft or include either in a share.
struct HousingHelp: View {
    private enum Focus: Hashable {
        case title
        case menu(HousingTopic)
    }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    @State private var guide: HousingGuide
    @State private var restore: HousingTopic?
    @AccessibilityFocusState private var spoken: Focus?
    @FocusState private var keyboard: HousingTopic?

    init(spanish: Bool, topic: HousingTopic? = nil) {
        _guide = State(initialValue: HousingGuide(spanish: spanish, topic: topic))
    }

    private var w: HousingWords { guide.words }
    private func line(_ key: HousingWords.Phrase) -> Text {
        spokenText(w(key), spanish: guide.spanish)
    }

    var body: some View {
        let shown = guide.epoch
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        heading
                        if let topic = guide.topic {
                            detail(topic.page, shown)
                        } else {
                            index(proxy, shown)
                        }
                        footer
                    }
                    .multilineTextAlignment(.leading)
                    .homerContent()
                }
                .id(shown)
                .task(id: shown) {
                    await Task.yield()
                    guard guide.epoch == shown, !guide.closed, phase == .active else { return }
                    if let restore {
                        focus(restore, proxy)
                    } else {
                        spoken = .title
                    }
                }
            }
            .homerScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        leave()
                    } label: {
                        line(.close)
                    }.accessibilityIdentifier("rent.close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        follow(.language, shown)
                    } label: {
                        spokenText(w(.language), spanish: !guide.spanish)
                    }.accessibilityIdentifier("rent.language")
                }
            }
        }
        .privacySensitive()
        .environment(\.locale, Locale(identifier: guide.spanish ? "es_US" : "en_US"))
        .accessibilityAction(.escape) {
            if guide.topic != nil { follow(.all, shown) } else { leave() }
        }
        .accessibilityHidden(phase != .active)
        .overlay { if phase != .active { HomerTheme.canvas.ignoresSafeArea() } }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 8) {
            spokenText(guide.title, spanish: guide.spanish)
                .font(HomerTheme.display)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($spoken, equals: .title)
                .accessibilityIdentifier("rent.title")
            line(guide.topic?.page.scope ?? .area)
                .font(.headline).foregroundStyle(HomerTheme.secondaryInk)
            spokenText(guide.danger, spanish: guide.spanish)
                .font(.body.weight(.semibold)).foregroundStyle(HomerTheme.warning)
        }
    }

    @ViewBuilder private func index(_ proxy: ScrollViewProxy, _ shown: UUID) -> some View {
        Button {
            focus(.court, proxy)
        } label: {
            Label {
                line(.action)
            } icon: {
                Image(systemName: "arrow.down")
            }.frame(minHeight: 44)
        }.accessibilityIdentifier("rent.skip")
        VStack(alignment: .leading, spacing: 10) {
            section(HousingTopic.court.page.title)
            contact(.screening)
            line(.quick)
            Divider().padding(.vertical, 6)
            section(HousingTopic.shelter.page.title)
            contact(.family)
            contact(.referral)
            line(.daily)
        }
        VStack(alignment: .leading, spacing: 8) {
            section(.action)
            line(.purpose)
            line(.noData).foregroundStyle(HomerTheme.secondaryInk)
        }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(HousingTopic.allCases) { topic in
                Divider()
                Button {
                    follow(.show(topic), shown)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            line(topic.page.title).font(.headline).foregroundStyle(HomerTheme.accent)
                            line(topic.page.summary)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        if !size.isAccessibilitySize {
                            Image(systemName: "chevron.right")
                                .foregroundStyle(HomerTheme.secondaryInk).accessibilityHidden(true)
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 14).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("rent.topic." + topic.rawValue)
                .accessibilityFocused($spoken, equals: .menu(topic))
                .focused($keyboard, equals: topic)
                .id(topic)
            }
            Divider()
        }
        contact(.backup)
        line(.phoneHours)
        interpreter
    }

    private func section(_ key: HousingWords.Phrase) -> some View {
        line(key).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
    }

    private var interpreter: some View {
        VStack(alignment: .leading, spacing: 6) {
            line(.interpreter).foregroundStyle(HomerTheme.secondaryInk)
            spokenText(w(.interpreterLine), spanish: false).font(.headline)
        }
    }

    @ViewBuilder private func detail(_ page: HousingPage, _ shown: UUID) -> some View {
        back(shown, "rent.all")
        if guide.offersCourt {
            Button {
                follow(.show(.court), shown)
            } label: {
                Label {
                    line(.showCourt)
                } icon: {
                    Image(systemName: "arrow.right")
                }.frame(minHeight: 44)
            }.accessibilityIdentifier("rent.court")
        }
        line(page.lead).font(.body.weight(.medium))
        if !page.contacts.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(page.contacts) { phone in contact(phone) }
                if page.contacts.contains(.referral) { line(.phoneHours) }
                interpreter
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            line(.script).font(.headline).foregroundStyle(HomerTheme.accent)
                .accessibilityAddTraits(.isHeader)
            line(page.script).font(.system(.title3, design: .serif)).textSelection(.enabled)
        }.padding(.leading, 14)
            .overlay(alignment: .leading) { Rectangle().fill(HomerTheme.accent).frame(width: 3) }
        ForEach(page.detail, id: \.self) { line($0) }
        VStack(alignment: .leading, spacing: 10) {
            section(.links)
            line(.inBrowser).foregroundStyle(HomerTheme.secondaryInk)
            ForEach(page.resources) { site in
                let name = site.label(guide.spanish)
                if let url = name.url {
                    Link(destination: url) {
                        VStack(alignment: .leading, spacing: 4) {
                            line(name).underline()
                            if guide.spanish && !site.hasSpanishPage {
                                line(.english).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                            }
                        }.frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("rent.link." + site.rawValue)
                }
            }
        }
        back(shown, "rent.again")
    }

    private func contact(_ key: HousingPhone) -> some View {
        let phone = key.number
        let label = VStack(alignment: .leading, spacing: 4) {
            line(phone.label).font(.headline).foregroundStyle(HomerTheme.ink)
            Text(verbatim: phone.digits).font(.title3.weight(.semibold))
                .monospacedDigit().underline()
                .speechSpellsOutCharacters()
        }.frame(minHeight: 44)
        return Group {
            if let url = phone.link {
                Link(destination: url) { label }
                    .accessibilityIdentifier("rent.call." + key.rawValue)
            } else {
                label
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            if let copy = BlankGuide(.renter) {
                ShareLink(item: copy, preview: SharePreview(line(.sheetLabel))) {
                    Label {
                        line(.sheet)
                    } icon: {
                        Image(systemName: "printer")
                    }.frame(minHeight: 44)
                }.accessibilityIdentifier("rent.share")
                line(.sheetHint)
            } else {
                line(.sheetMissing)
            }
            line(.note)
            line(.reminder)
            line(.check)
        }.font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }

    private func back(_ shown: UUID, _ id: String) -> some View {
        Button {
            follow(.all, shown)
        } label: {
            Label {
                line(.all)
            } icon: {
                Image(systemName: "arrow.left")
            }.frame(minHeight: 44)
        }.accessibilityIdentifier(id)
    }

    private func focus(_ topic: HousingTopic, _ proxy: ScrollViewProxy) {
        guard phase == .active, guide.topic == nil, !guide.closed else { return }
        proxy.scrollTo(topic, anchor: .top)
        spoken = .menu(topic)
        keyboard = topic
    }

    private func follow(_ action: HousingGuide.Action, _ shown: UUID) {
        guard phase == .active else { return }
        let previous = guide.topic
        guard guide.follow(action, from: shown) else { return }
        keyboard = nil
        spoken = nil
        restore = guide.topic == nil ? previous : nil
    }

    private func leave() {
        guide.close()
        dismiss()
    }
}
