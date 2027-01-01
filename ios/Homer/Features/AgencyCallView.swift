import HomerDomain
import SwiftUI

/// A private, read-only visit. The only editable values are temporary
/// checkmarks. There is no send action or free-form notes field.
struct AgencyCallView: View {
    private typealias Key = CallWords.Phrase
    let work: MoveWorkspace
    @State private var session: AgencyCallSession
    @State private var spanish = false
    @State private var ticket = UUID()
    @State private var expired = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @AccessibilityFocusState private var focus: Key?

    init(work: MoveWorkspace, initial: AgencyCallSession) {
        self.work = work
        _session = State(initialValue: initial)
    }

    private var current: Bool {
        !expired && work.problem == nil && work.saveStatus.pending == nil
            && work.app.household?.id == work.board.move.householdId && session.isCurrent(on: work.board)
    }
    private func available(_ displayed: UUID) -> Bool {
        phase == .active && ticket == displayed && current
    }
    private func conceal() {
        session.call.conceal()
        ticket = UUID()
    }

    private var words: CallWords { CallWords(spanish: spanish) }
    private var guide: TruckGuide { TruckGuide(spanish: spanish) }
    private func spoken(_ text: String, inSpanish: Bool? = nil) -> Text {
        var value = AttributedString(text)
        value.languageIdentifier = (inSpanish ?? spanish) ? "es" : "en"
        return Text(value)
    }
    private func phrase(_ key: Key) -> Text { spoken(words(key)) }
    private func heading(_ key: Key) -> some View {
        phrase(key).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            .accessibilityFocused($focus, equals: key)
    }

    var body: some View {
        let displayed = ticket
        NavigationStack {
            ScrollView {
                if phase == .active {
                    if current {
                        VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                            first
                            record(displayed)
                            papers(displayed)
                            followUp
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .homerContent()
                        .privacySensitive()
                    } else {
                        phrase(.stale).font(.headline).homerContent()
                    }
                }
            }
            .homerScreen()
            .navigationTitle(phrase(.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        conceal()
                        dismiss()
                    } label: {
                        phrase(.hide)
                    }.accessibilityIdentifier("agency.close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        guard available(displayed) else { return }
                        spanish.toggle()
                        ticket = UUID()
                    } label: {
                        spoken(spanish ? "English" : "Español", inSpanish: !spanish)
                    }
                    .barButton(off: !current)
                    .accessibilityIdentifier("agency.language")
                }
            }
            .id(displayed)
            .task(id: displayed) {
                await Task.yield()
                guard !Task.isCancelled, available(displayed) else { return }
                focus = .first
            }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .onChange(of: current) { _, valid in
            if !valid {
                expired = true
                conceal()
            }
        }
        .onChange(of: phase) { _, value in
            if value != .active { conceal() }
        }
        .onDisappear {
            expired = true
            conceal()
        }
    }

    private var first: some View {
        VStack(alignment: .leading, spacing: 10) {
            spoken(guide[.danger]).font(.headline).foregroundStyle(HomerTheme.danger)
            heading(.first)
            phrase(session.call.route)
            if let line = session.call.line { PublicTruckLine(text: guide, line: line) }
            spoken(guide[.interpret], inSpanish: false).font(.subheadline.weight(.medium))
            phrase(.speaker).font(.system(.title3, design: .serif))
            phrase(.onlyHere).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    private func record(_ displayed: UUID) -> some View {
        let call = session.call
        return VStack(alignment: .leading, spacing: 10) {
            heading(.recorded)
            ForEach(call.notes, id: \.self) { key in
                phrase(key).fontWeight(.semibold)
            }
            phrase(.checkNow)
            spoken(guide[.incidentDay])
            phrase(call.parties)
            if call.hasAmounts {
                Button {
                    guard available(displayed), call.disclosed == session.call.disclosed else { return }
                    session.call.showAmounts(!call.disclosed)
                    focus = call.disclosed ? .showMoney : .amounts
                } label: {
                    phrase(call.disclosed ? .hideMoney : .showMoney).frame(minHeight: 44)
                }
                .accessibilityFocused($focus, equals: .showMoney)
                .accessibilityIdentifier("agency.figures")
                if call.disclosed {
                    phrase(.amounts).font(.subheadline)
                        .accessibilityFocused($focus, equals: .amounts)
                    ForEach(call.figures, id: \.label) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            phrase(line.label).font(.subheadline)
                            Text(verbatim: MoveMoney.usd(line.cents)).font(.headline).monospacedDigit()
                        }.accessibilityElement(children: .combine)
                    }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }

    private func papers(_ displayed: UUID) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading(.originals)
            phrase(.papers)
            spoken(guide[session.call.agencyQuestion])
            if session.call.refusalQuestions { phrase(.conditional) }
            ForEach(session.call.papers, id: \.self) { key in
                Toggle(
                    isOn: Binding(
                        get: { session.call.checked.contains(key) },
                        set: { value in
                            guard available(displayed) else { return }
                            session.call.mark(key, value)
                        }
                    )
                ) {
                    phrase(key).fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 48)
                .accessibilityIdentifier("agency.paper." + key.rawValue)
            }
            Button {
                guard available(displayed) else { return }
                session.call.clearPapers()
                focus = .originals
            } label: {
                phrase(.reset).frame(minHeight: 44)
            }
            .disabled(session.call.checked.isEmpty)
            .accessibilityIdentifier("agency.reset")
        }
    }

    private var followUp: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading(.end)
            phrase(.finalQuestion).font(.system(.title3, design: .serif))
            spoken(guide[.nextContact])
            phrase(.noPromise)
            if !session.call.links.isEmpty {
                spoken(guide[.online]).font(.headline).accessibilityAddTraits(.isHeader)
                spoken(guide[.posted]).font(.footnote)
                ForEach(session.call.links, id: \.self) { key in
                    if let url = guide.site(key) {
                        Link(destination: url) { spoken(guide[key]).frame(minHeight: 44) }
                    }
                }
                if session.call.route == .federalRoute, let url = Key.federalQuestions.url {
                    Link(destination: url) { phrase(.federalQuestions).frame(minHeight: 44) }
                }
            }
        }
    }
}
