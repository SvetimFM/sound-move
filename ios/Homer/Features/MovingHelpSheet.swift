import HomerDomain
import SwiftUI

struct HelpStart: Identifiable {
    let id = UUID()
    let spanish: Bool
    let context: HelpContext
}

struct MovingHelpButton: View {
    var work: MoveWorkspace? = nil
    var spanish: Bool? = nil
    var present: ((HelpStart) -> Void)? = nil
    var receipt: ((UUID, WeightWords) -> Void)? = nil
    @Environment(\.locale) private var locale
    @State private var showing: HelpStart?
    @AccessibilityFocusState private var restore: Bool

    var body: some View {
        let name = spanish.map { HelpWords(spanish: $0)(.launch) } ?? "Find help · Buscar ayuda"
        Button {
            let useSpanish = spanish ?? (locale.language.languageCode?.identifier == "es")
            let start = HelpStart(spanish: useSpanish, context: HelpContext(work?.board))
            if let present { present(start) } else { showing = start }
        } label: {
            Label(name, systemImage: "magnifyingglass")
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
        }
        .accessibilityLabel(name)
        .accessibilityIdentifier(spanish == true ? "help.es" : "help.open")
        .accessibilityFocused($restore)
        .openCover(item: $showing, onDismiss: { restore = true }) {
            MovingHelpSheet(start: $0, work: work, receipt: receipt)
        }
    }
}

/// The destination replaces the search inside the same cover. Dismissing
/// it returns to the presenting screen. Only a deliberate tool selection
/// gives a destination access to the current move.
struct MovingHelpSheet: View {
    private enum Target: Hashable {
        case field, all
        case tool(HelpTool)
    }
    let work: MoveWorkspace?
    private let receipt: ((UUID, WeightWords) -> Void)?
    @State private var lookup: HelpSearch
    @State private var chosen: HelpDestination?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var keyboard: Target?
    @AccessibilityFocusState private var spoken: Target?

    init(start: HelpStart, work: MoveWorkspace? = nil, receipt: ((UUID, WeightWords) -> Void)? = nil) {
        self.work = work
        self.receipt = receipt
        _lookup = State(initialValue: HelpSearch(context: start.context, spanish: start.spanish))
    }

    private var w: HelpWords { lookup.words }
    private var context: HelpContext { HelpContext(work?.board) }

    var body: some View {
        Group {
            if let chosen {
                page(chosen)
            } else {
                search
                    .onChange(of: context, initial: true) { _, value in
                        if value != lookup.context { leave() }
                    }
                    .onChange(of: phase) { _, status in
                        if status != .active { keyboard = nil }
                    }
            }
        }
        .privacySensitive()
        .onDisappear { lookup.close() }
    }

    private var search: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        Text(verbatim: w(.title)).font(HomerTheme.display)
                            .accessibilityAddTraits(.isHeader)
                        input(proxy)
                        results(proxy)
                    }
                    .multilineTextAlignment(.leading)
                    .homerContent()
                }
                .scrollDismissesKeyboard(.interactively)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(w(.exit)) { leave() }.accessibilityIdentifier("help.close")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(w(.language)) {
                            let wasTyping = keyboard == .field
                            lookup.changeLanguage()
                            if wasTyping { keyboard = .field }
                        }
                        .environment(\.locale, Locale(identifier: lookup.spanish ? "en_US" : "es_US"))
                        .accessibilityIdentifier("help.language")
                    }
                }
            }
            .homerScreen()
            .navigationTitle(w(.launch))
            .navigationBarTitleDisplayMode(.inline)
        }
        .environment(\.locale, Locale(identifier: lookup.spanish ? "es_US" : "en_US"))
        .accessibilityAction(.escape) { leave() }
        .accessibilityHidden(phase != .active)
        .overlay { if phase != .active { HomerTheme.canvas.ignoresSafeArea() } }
        .task(id: lookup.epoch) {
            guard lookup.mode != .browse else { return }
            let current = lookup.epoch
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            guard !Task.isCancelled, current == lookup.epoch, !lookup.finished,
                phase == .active, keyboard == .field
            else { return }
            AccessibilityNotification.Announcement(lookup.message).post()
        }
    }

    private func input(_ scroller: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(verbatim: w(.field)).font(.headline)
            let layout =
                size.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                TextField(w(.field), text: Binding(get: { lookup.query }, set: { lookup.type($0) }))
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled().writingToolsBehavior(.disabled)
                    .submitLabel(.search)
                    .focused($keyboard, equals: .field)
                    .accessibilityLabel(w(.field))
                    .accessibilityHint(w(.hint))
                    .accessibilityIdentifier("help.field")
                    .accessibilityFocused($spoken, equals: .field)
                    .onSubmit {
                        travel(lookup.first.map { .tool($0.id) } ?? .all, proxy: scroller)
                    }
                if !lookup.query.isEmpty || lookup.mode == .limit {
                    Button(w(.clear)) { reset(scroller) }
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("help.clear")
                }
            }
            Text(verbatim: w(.hint) + " " + w(.privacy))
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }.id(Target.field)
    }

    @ViewBuilder private func results(_ proxy: ScrollViewProxy) -> some View {
        Text(verbatim: lookup.message).font(HomerTheme.heading).monospacedDigit()
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("help.count")
        if lookup.mode == .empty || lookup.mode == .limit {
            Text(verbatim: w(.shorter)).fixedSize(horizontal: false, vertical: true)
        }
        ForEach(lookup.groups) { section in
            VStack(alignment: .leading, spacing: 0) {
                if lookup.mode == .browse {
                    Text(verbatim: w(section.name)).font(.headline)
                        .foregroundStyle(HomerTheme.secondaryInk)
                        .accessibilityAddTraits(.isHeader).padding(.bottom, 10)
                }
                ForEach(section.choices) { row in
                    Divider()
                    choice(row)
                }
            }
        }
        if lookup.mode != .browse {
            Button(w(.browse)) { reset(proxy) }
                .frame(minHeight: 44)
                .accessibilityIdentifier("help.browse")
                .accessibilityFocused($spoken, equals: .all)
                .focused($keyboard, equals: .all)
                .id(Target.all)
        }
        if let row = lookup.directHelp {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: w(.now)).font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 10)
                Divider()
                choice(row)
            }
        }
    }

    private func choice(_ row: HelpChoice) -> some View {
        let target = Target.tool(row.id)
        return Button {
            guard phase == .active, chosen == nil else { return }
            keyboard = nil
            if let request = lookup.choose(row, in: context) {
                chosen = request
            } else if lookup.finished {
                dismiss()
            }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: row.title).font(.headline)
                        .foregroundStyle(row.tool == .urgent ? HomerTheme.warning : HomerTheme.accent)
                    Text(verbatim: row.hint).font(.body)
                    if let language = row.language {
                        Text(verbatim: language).font(.subheadline.weight(.semibold))
                    }
                    if let scope = row.scope {
                        Text(verbatim: scope).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if !size.isAccessibilitySize {
                    Image(systemName: "chevron.right").font(.subheadline.weight(.medium))
                        .foregroundStyle(HomerTheme.secondaryInk).accessibilityHidden(true)
                }
            }.padding(.vertical, 14).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("help.tool." + row.tool.rawValue)
        .accessibilityFocused($spoken, equals: target)
        .focused($keyboard, equals: target)
        .id(target)
    }

    private func travel(_ target: Target, proxy: ScrollViewProxy) {
        let expected = lookup.epoch
        keyboard = nil
        spoken = nil
        Task { @MainActor in
            await Task.yield()
            guard phase == .active, lookup.epoch == expected, !lookup.finished else { return }
            proxy.scrollTo(target, anchor: .top)
            keyboard = target
            spoken = target
        }
    }
    private func reset(_ proxy: ScrollViewProxy) {
        lookup.type("")
        travel(.field, proxy: proxy)
    }
    private func leave() {
        keyboard = nil
        lookup.close()
        dismiss()
    }

    @ViewBuilder private func page(_ selection: HelpDestination) -> some View {
        let es = selection.spanish
        switch selection.tool {
        case .urgent:
            PublicHelpSheet(spanish: es, work: work, first: selection.concern)
        case .company: MoverCheckDoor(spanish: es)
        case .mail: MailSheet(work: work, initial: MailReview(work?.board, spanish: es))
        case .utility: UtilityGuide(work: work, home: .old, spanish: es)
        case .claims: LossWorkspace(work: work, spanish: es, report: nil)
        case .weight:
            WeightWorkspace(work: work, spanish: es, request: nil) { id, words in receipt?(id, words) }
        case .math: ChargeCheckSheet(spanish: es)
        case .parking: StreetReviewView(work: work, stop: nil, spanish: es)
        case .housing: HousingHelp(spanish: es, topic: selection.housing)
        case .inspect: RentalWalkView(work: work, spanish: es)
        case .refund: RentalDepositSheet(spanish: es)
        case .coverage: LossExampleView(spanish: es)
        case .overnight: OvernightSheet(work: work, initial: OvernightReview(in: work?.board, spanish: es))
        case .packing: PackingReview(attention: nil, reasons: [], spanish: es)
        case .cleanout: CleanoutView(spanish: es)
        case .trips: TripWorksheetView(work: work, spanish: es)
        case .rate: RateCalculator(route: work?.board.route ?? .unknown, spanish: es)
        }
    }
}
