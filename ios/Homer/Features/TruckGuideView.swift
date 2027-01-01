import HomerDomain
import SwiftUI

/// The cover sheet has its own state. Only an optional route category affects
/// the guide. Opening the separate move tools takes an explicit second tap.
struct TruckGuideStart: Identifiable {
    let id = UUID()
    let spanish: Bool
}

private func phrase(_ value: String, spanish: Bool) -> Text {
    var text = AttributedString(value)
    text.languageIdentifier = spanish ? "es" : "en"
    return Text(text)
}

struct PublicHelpButton: View {
    var work: MoveWorkspace? = nil
    var present: ((TruckGuideStart) -> Void)? = nil
    @State private var start: TruckGuideStart?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 18) { links.fixedSize() }
            VStack(alignment: .leading, spacing: 0) { links }
        }
        .buttonStyle(.borderless)
        .multilineTextAlignment(.leading)
        .openCover(item: $start) { PublicHelpSheet(spanish: $0.spanish, work: work) }
    }

    @ViewBuilder private var links: some View {
        Button {
            open(false)
        } label: {
            Label {
                phrase(TruckGuide()[work == nil ? .start : .compact], spanish: false)
            } icon: {
                Image(systemName: "lifepreserver")
            }
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier("move.public-help")
        Button {
            open(true)
        } label: {
            phrase(TruckGuide(spanish: true)[.entryES], spanish: true)
                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .environment(\.locale, Locale(identifier: "es_US"))
        .accessibilityIdentifier("move.help-es")
    }

    private func open(_ spanish: Bool) {
        let request = TruckGuideStart(spanish: spanish)
        if let present { present(request) } else { start = request }
    }
}

/// For somebody standing at the truck. It sits right under the first card on
/// the first screen and never waits for a move, a sign-in or a connection.
struct UrgentHelpCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HomerEyebrow(title: "Happening right now?")
            PublicHelpButton().font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, HomerTheme.Space.inset).padding(.vertical, 14)
        .overlay {
            RoundedRectangle(cornerRadius: HomerTheme.cornerRadius).strokeBorder(HomerTheme.danger.opacity(0.55), lineWidth: 1)
        }
    }
}

/// An independent detour. There is no route back through a save callback and
/// no way to open a second editor or request an analysis of the current draft.
struct TruckGuideShortcut: View {
    var work: MoveWorkspace? = nil
    var isPresented: Binding<Bool>? = nil
    var spanish = false
    @State private var showing = false
    private var presentation: Binding<Bool> { isPresented ?? $showing }
    var body: some View {
        Button {
            presentation.wrappedValue = true
        } label: {
            Image(systemName: "lifepreserver")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(
            Text(
                "\(phrase(TruckGuide()[.compact], spanish: false)) · \(phrase(TruckGuide(spanish: true)[.compact], spanish: true))"
            )
        )
        .accessibilityIdentifier(work == nil ? "move.help-draft" : "move.help-panel")
        .openCover(isPresented: presentation) {
            PublicHelpSheet(spanish: spanish, work: work, editing: work == nil)
        }
    }
}

struct PublicHelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var spanish: Bool
    @State private var showingPrivateTools = false
    @State private var expanded: Set<TruckGuide.Phrase>
    private enum Visit: Equatable { case price(UUID), pickup(UUID) }
    @State private var visit: Visit?
    @Environment(\.scenePhase) private var phase
    @State private var guideID = UUID()
    @State private var resume: TruckGuide.Phrase?
    private let editing: Bool
    private let work: MoveWorkspace?
    private let first: TruckGuide.Phrase?

    init(spanish: Bool = false, work: MoveWorkspace? = nil, editing: Bool = false, first: TruckGuide.Phrase? = nil,
         startPriceCheck: Bool = false) {
        // A comparison shortcut starts with a blank, public question.
        // It receives no route, price, offer or household reference.
        let editing = editing || startPriceCheck
        let selected = editing ? nil : first.flatMap { TruckGuide.topics.contains($0) ? $0 : nil }
        _visit = State(initialValue: startPriceCheck ? .price(UUID()) : nil)
        self.first = selected
        _expanded = State(initialValue: Set([selected].compactMap { $0 }))
        _spanish = State(initialValue: spanish)
        self.editing = editing
        self.work = editing ? nil : work
    }

    var body: some View {
        switch visit {
        case .price(let token):
            PriceChangePanel(spanish: spanish) { destination, language in
                guard visit == .price(token) else { return }
                resumeDirectory(destination == .held ? .held : .higher, language)
                if destination == .close { dismiss() }
            }.id(token)
        case .pickup(let token):
            // Neither the draft nor a household is passed to the plan.
            PickupPanel(spanish: spanish) { destination, language in
                guard visit == .pickup(token) else { return }
                resumeDirectory(destination ?? .pickup, language)
                if destination == nil { dismiss() }
            }.id(token)
        case nil:
            directory(guideID)
        }
    }

    private func resumeDirectory(_ target: TruckGuide.Phrase, _ language: Bool) {
        spanish = language
        resume = target
        expanded.insert(target)
        guideID = UUID()
        visit = nil
    }

    private func current(_ shown: UUID) -> Bool {
        phase == .active && visit == nil && guideID == shown && !showingPrivateTools
    }

    private func directory(_ shown: UUID) -> some View {
        let text = TruckGuide(spanish: spanish)
        return NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                        TruckGuideView(
                            text: text, route: work.flatMap { $0.board.usesMover ? $0.board.route : nil },
                            editing: editing, first: first, expanded: $expanded, resume: $resume, proxy: proxy,
                            openPrice: {
                                guard current(shown), expanded.contains(.higher) else { return }
                                visit = .price(UUID())
                            },
                            openPickup: {
                                guard current(shown), expanded.contains(.pickup) else { return }
                                visit = .pickup(UUID())
                            }
                        )
                        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
                        PaperGuide()
                        if editing {
                            Button {
                                guard current(shown) else { return }
                                dismiss()
                            } label: {
                                phrase(text[.returnToWork], spanish: spanish).frame(minHeight: 44)
                            }
                            .accessibilityIdentifier("truck.return")
                        } else if let work {
                            VStack(alignment: .leading, spacing: 8) {
                                phrase(text[.savedExplanation], spanish: spanish)
                                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                                Button {
                                    guard current(shown) else { return }
                                    showingPrivateTools = true
                                } label: {
                                    phrase(text[.saved], spanish: spanish)
                                }
                                .buttonStyle(HomerPrimaryButtonStyle())
                                .accessibilityIdentifier("truck.my-move")
                            }
                            .openSheet(isPresented: $showingPrivateTools) { TruckHelpSheet(work: work) }
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                phrase(text[.tools], spanish: spanish).font(.headline).accessibilityAddTraits(.isHeader)
                                PaymentHelpButton(spanish: spanish, start: .menu)
                                QuickMoverButtons()
                                ReadMessageButton()
                                DeliveryBillButton()
                                RateCalculatorButton()
                            }
                        }
                    }
                    .homerContent()
                }
            }
            .homerScreen()
            .navigationTitle(phrase(text[.compact], spanish: spanish))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        guard current(shown) else { return }
                        dismiss()
                    } label: {
                        phrase(text[.close], spanish: spanish)
                    }
                    .accessibilityIdentifier("truck.close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        guard current(shown) else { return }
                        guideID = UUID()
                        spanish.toggle()
                    } label: {
                        phrase(text[spanish ? .english : .spanish], spanish: !spanish)
                    }
                    .accessibilityIdentifier("truck.language")
                }
            }
        }
    }
}

private struct TruckGuideView: View {
    typealias Key = TruckGuide.Phrase
    let text: TruckGuide
    let route: MoveRoute?
    let editing: Bool
    let first: Key?
    @Binding var expanded: Set<Key>
    @Binding var resume: Key?
    let proxy: ScrollViewProxy
    let openPrice: () -> Void
    let openPickup: () -> Void
    @AccessibilityFocusState private var focus: Key?
    @FocusState private var keyboard: Key?
    @FocusState private var disclosure: Key?

    private func words(_ key: Key) -> Text {
        phrase(text[key], spanish: text.spanish && key != .interpret)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            words(.danger)
                .font(.headline).foregroundStyle(HomerTheme.danger)
                .accessibilityIdentifier("truck.danger")
            if let first { issue(first) }
            words(.carrier).font(.subheadline)
            ForEach(TruckLine.both(for: route)) { line in
                PublicTruckLine(text: text, line: line)
            }
            topic(.emergency) {
                words(.language)
                official(.cityEmergency)
            }
            topic(.limits) { words(.route) }
            if !editing {
                TruckCheckButton(spanish: text.spanish)
                WeightButton(spanish: text.spanish, urgent: true)
            }
            words(.issue).font(.title2.weight(.medium)).accessibilityAddTraits(.isHeader)
            ForEach(TruckGuide.topics.filter { $0 != first }, id: \.self) { key in
                issue(key)
            }
            topic(.talk) {
                words(.interpret).font(.headline).textSelection(.enabled)
                request(.call)
                words(.incidentDay)
                words(.waFacts)
                words(.billNumber)
                words(.nextContact)
            }
            topic(.keep) {
                ForEach(TruckGuide.evidence, id: \.self) { key in
                    HStack(alignment: .firstTextBaseline) {
                        Text("•").accessibilityHidden(true)
                        words(key)
                    }
                }
                words(.missing).font(.subheadline)
            }
            websites
            if !editing {
                RentalWalkButton(spanish: text.spanish)
                PackingReviewButton(spanish: text.spanish)
                CleanoutButton(spanish: text.spanish)
                LossButton(spanish: text.spanish)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            guard let target = resume else { return }
            await Task.yield()
            guard !Task.isCancelled, target == resume, expanded.contains(target) else { return }
            switch target {
            case .higher: proxy.scrollTo("truck-price", anchor: .center)
            case .pickup: proxy.scrollTo("truck-pickup-start", anchor: .center)
            default: proxy.scrollTo("truck-" + target.rawValue, anchor: .top)
            }
            focus = target
            if target == .higher || target == .pickup { keyboard = target }
            else { disclosure = target }
            resume = nil
        }
    }

    private var price: some View {
        Button(action: openPrice) {
            Label {
                phrase(PriceChangeWords(spanish: text.spanish)(.entry), spanish: text.spanish)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "doc.text.magnifyingglass")
            }.frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("truck.price")
        .accessibilityFocused($focus, equals: .higher)
        .focused($keyboard, equals: .higher)
        .id("truck-price")
    }

    private var pickup: some View {
        Button(action: openPickup) {
            Label {
                phrase(PickupWords(spanish: text.spanish)(.entry), spanish: text.spanish)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "clock")
            }.frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("truck.pickup")
        .accessibilityFocused($focus, equals: .pickup)
        .focused($keyboard, equals: .pickup)
        .id("truck-pickup-start")
    }

    private func issue(_ key: Key) -> some View {
        topic(key) {
            if let step = text.response(key) {
                words(step.action)
                if key == .higher { price }
                words(step.recipient).font(.headline)
                request(step.request)
                if key == .pickup { pickup }
                if key == .sent || key == .pressure {
                    PaymentHelpButton(
                        spanish: text.spanish, start: key == .sent ? .recovery : .request, overDraft: editing)
                }
                if key == .sent { official(.recover) }
                if key == .held { official(.federalRefusal) }
                if key == .higher {
                    let advice = WeightWords(spanish: text.spanish)
                    Text(verbatim: advice[.live]).font(.headline)
                    Text(verbatim: advice[.lead])
                    Text(verbatim: advice[.ask])
                }
            }
        }
    }

    private func topic<Content: View>(_ key: Key, @ViewBuilder _ content: @escaping () -> Content) -> some View {
        DisclosureGroup(
            isExpanded: Binding(
                get: { expanded.contains(key) },
                set: { enabled in
                    if enabled { expanded.insert(key) } else { expanded.remove(key) }
                })
        ) {
            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 8)
        } label: {
            if [.held, .crew, .pressure, .sent].contains(key) {
                words(key).font(.body.weight(.semibold)).frame(minHeight: 44)
                    .accessibilityFocused($focus, equals: key)
                    .id("truck-" + key.rawValue)
            } else {
                words(key).font(.body.weight(.semibold)).frame(minHeight: 44)
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("truck.topic." + key.rawValue)
        .focused($disclosure, equals: key)
    }

    @ViewBuilder private func request(_ key: Key) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            phrase("“" + text[key] + "”", spanish: text.spanish)
                .font(.system(.title3, design: .serif))
            if text.spanish {
                words(.show).font(.subheadline.weight(.semibold)).foregroundStyle(HomerTheme.secondaryInk)
                phrase("“" + TruckGuide()[key] + "”", spanish: false)
                    .environment(\.locale, Locale(identifier: "en_US"))
            }
        }
        .textSelection(.enabled)
        .homerSurface()
    }

    private var websites: some View {
        VStack(alignment: .leading, spacing: 6) {
            words(.online).font(.headline).accessibilityAddTraits(.isHeader)
            official(.waHelp)
            words(.waClosed).font(.subheadline)
            official(.federalHelp)
            official(.federalFAQ)
            words(.posted).font(.subheadline)
            words(.privacy).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    @ViewBuilder private func official(_ key: Key) -> some View {
        if let url = text.site(key) {
            Link(destination: url) {
                Label {
                    words(key)
                } icon: {
                    Image(systemName: "arrow.up.right")
                }
                .frame(minHeight: 44)
            }
            .accessibilityIdentifier("truck.source." + key.rawValue)
        }
    }
}

struct PublicTruckLine: View {
    let text: TruckGuide
    let line: TruckLine

    private func words(_ key: TruckGuide.Phrase) -> Text {
        phrase(text[key], spanish: text.spanish)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if line.forRoute { words(.chosen).font(.footnote).foregroundStyle(HomerTheme.secondaryInk) }
            words(line.id).font(.headline).accessibilityAddTraits(.isHeader)
            if let url = line.call {
                Link(destination: url) {
                    Label {
                        Text(verbatim: line.number).font(.title3.weight(.semibold)).monospacedDigit()
                    } icon: {
                        Image(systemName: "phone")
                    }
                    .frame(minHeight: 44)
                }
                .accessibilityLabel(phrase(text[line.name] + " · " + line.number, spanish: text.spanish))
                .accessibilityIdentifier("truck.call." + line.id.rawValue)
            }
            words(line.name).font(.subheadline.weight(.semibold))
            words(line.hours).font(.subheadline)
            words(line.clock).font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, HomerTheme.Space.inset)
        .padding(.vertical, 10)
        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
    }
}
