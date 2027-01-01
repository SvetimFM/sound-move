import HomerDomain
import SwiftUI

/// The worksheet never receives a MoveWorkspace, a rental address or
/// a prior inspection. The presenting visit owns its own unsaved edits.
struct RentalDepositSheet: View {
    private typealias Word = DepositWords.Phrase
    private typealias Action = DepositSession.Action
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var height
    @State private var session: DepositSession
    @State private var help: TruckGuideStart?
    @AccessibilityFocusState private var spoken: String?
    @FocusState private var typing: String?

    init(spanish: Bool = false) {
        _session = State(initialValue: DepositSession(spanish: spanish))
    }

    private var w: DepositWords { session.words }
    private var a: DepositReview { session.answers }
    private var pinned: Bool {
        !typeSize.isAccessibilitySize && height != .compact && typing == nil && session.stage != .letter
    }
    private func text(_ key: Word) -> Text { Text(verbatim: w(key)) }
    private func note(_ key: Word) -> some View { text(key).font(.callout).foregroundStyle(HomerTheme.secondaryInk) }
    private func header(_ key: Word) -> some View {
        text(key).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
    }
    private func send(_ action: Action, from page: UUID) {
        guard phase == .active, help == nil, !session.finished, session.page == page else { return }
        switch action {
        case .money, .value: break
        default: typing = nil
        }
        session.apply(action, from: page)
    }

    var body: some View {
        let page = session.page
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        text(session.title).font(HomerTheme.display)
                            .accessibilityAddTraits(.isHeader).accessibilityFocused($spoken, equals: "title")
                            .accessibilityIdentifier("deposit.title").id("title")
                        if session.stage != .form { back(page) }
                        switch session.stage {
                        case .form: entry(page)
                        case .review: if let report = session.result.report { summary(report) }
                        case .letter: if let draft = session.draft { letter(draft, page) }
                        }
                        if !pinned { primary(page) }
                        if session.changed {
                            Button(w(.clearTool)) { send(.clear, from: page) }
                                .frame(minHeight: 44).accessibilityIdentifier("deposit.clear")
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading).homerContent()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: session.focus, initial: true) { _, target in
                    reader.scrollTo(target.field, anchor: target.field == "title" ? .top : .center)
                    spoken = target.field
                }
                .safeAreaInset(edge: .bottom) {
                    if pinned { primary(page).homerContent().background(HomerTheme.canvas) }
                }
            }
            .homerScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar(page) }
            .openCover(item: $help) { request in PublicHelpSheet(spanish: request.spanish, editing: true) }
        }
        .interactiveDismissDisabled()
        .accessibilityAction(.escape) { send(.close, from: page) }
        .environment(\.locale, Locale(identifier: session.spanish ? "es_US" : "en_US"))
        .privacySensitive()
        .accessibilityHidden(phase != .active)
        .overlay {
            if phase != .active {
                HomerTheme.canvas.ignoresSafeArea()
                    .overlay(Label(w(.title), systemImage: "lock"))
            }
        }
        .onChange(of: phase) { _, new in if new != .active { typing = nil } }
        .onChange(of: session.finished) { _, done in if done { dismiss() } }
        .alert(
            session.decision.map { w($0.prompt) } ?? w(.discard),
            isPresented: Binding(get: { session.decision != nil }, set: { _ in }), presenting: session.decision
        ) { question in
            Button(w(question.confirm), role: .destructive) { session.resolve(question, discarding: true) }
                .accessibilityIdentifier("deposit.discard")
            Button(w(.stay), role: .cancel) { session.resolve(question, discarding: false) }
                .accessibilityIdentifier("deposit.stay")
        }
    }

    @ToolbarContentBuilder private func toolbar(_ page: UUID) -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button {
                send(.close, from: page)
            } label: {
                Image(systemName: "xmark")
            }
            .accessibilityLabel(text(.closeTool))
            .accessibilityIdentifier("deposit.close")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                typing = nil
                help = TruckGuideStart(spanish: session.spanish)
            } label: {
                Image(systemName: "lifepreserver")
            }
            .accessibilityLabel(Text(verbatim: RentalWords(spanish: session.spanish)[.moreHelp]))
            .accessibilityIdentifier("deposit.help")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button(w(.language)) { send(.language, from: page) }
                .environment(\.locale, Locale(identifier: session.spanish ? "en_US" : "es_US"))
                .accessibilityIdentifier("deposit.language")
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button(w(.doneKey)) { typing = nil }.accessibilityIdentifier("deposit.keyboard")
        }
    }

    private func back(_ page: UUID) -> some View {
        Button {
            send(.back, from: page)
        } label: {
            Label(w(session.stage == .letter ? .backResult : .backForm), systemImage: "chevron.backward")
                .frame(minHeight: 44)
        }.accessibilityIdentifier("deposit.back")
    }
    private func primary(_ page: UUID) -> some View {
        let next: Word =
            switch session.stage {
            case .form: a.kind == .refundable ? .reviewNumbers : .reviewQuestions
            case .review: .preview
            case .letter: .doneKey
            }
        let action: Action =
            switch session.stage {
            case .form: .review
            case .review: .prepare
            case .letter: .close
            }
        return Button {
            send(action, from: page)
        } label: {
            text(next).fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("deposit.next")
    }

    @ViewBuilder private func entry(_ page: UUID) -> some View {
        text(.intro)
        note(.privacy)
        choice(.place, current: a.place, options: DepositWords.places, page: page)
        choice(.kind, current: a.kind, options: DepositWords.kinds, page: page)
        if a.kind == .refundable {
            text(.oneHome)
            note(.dollars)
            money(.paid, "paid", page: page)
            choice(.statement, current: a.statement, options: DepositWords.statements, page: page)
            if a.statement == .mixed { warning(w(.separate)) }
            if a.itemized { rows(page) }
            if a.paperKnown {
                money(.refundPrinted, "written", page: page)
                note(.refundHint)
            }
            choice(.returned, current: a.returned, options: DepositWords.returns, page: page)
            if a.returned == .received {
                money(.refundReceived, "amount", page: page)
                note(.returnedHint)
            }
            choice(.checklist, current: a.checklist, options: DepositWords.checks, page: page)
            if a.itemized { confirmRows(page) }
        }
    }

    private func choice(
        _ key: Word, current: Word, options: [Word], page: UUID, row: DepositReview.Line? = nil, index: Int = 0
    ) -> some View {
        let id = row == nil ? key.rawValue : "kind-\(index)"
        let label = row == nil ? w(key) : "\(w(.row)) \(index+1) · \(w(key))"
        return VStack(alignment: .leading, spacing: 4) {
            text(key).font(.headline)
            Menu {
                ForEach(options, id: \.self) { item in
                    Button {
                        if let row {
                            send(.reason(row.id, item), from: page)
                        } else {
                            send(.choose(key, item), from: page)
                        }
                    } label: {
                        if item == current { Label(w(item), systemImage: "checkmark") } else { text(item) }
                    }
                    .accessibilityIdentifier("deposit.option.\(item.rawValue)")
                }
            } label: {
                HStack {
                    text(current).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: label))
            .accessibilityValue(text(current))
            .accessibilityIdentifier("deposit.\(id)")
            .accessibilityHint(hint(id))
            .accessibilityFocused($spoken, equals: id)
            fieldError(id)
        }.id(id)
    }

    private func amount(_ key: Word, line: UUID?) -> String {
        if let line { return a.lines.first(where: { $0.id == line })?.value ?? "" }
        switch key {
        case .paid: return a.paid
        case .refundPrinted: return a.written
        case .refundReceived: return a.amount
        default: return ""
        }
    }

    private func money(_ key: Word, _ id: String, page: UUID, line: UUID? = nil, index: Int = 0) -> some View {
        let label = line == nil ? w(key) : "\(w(.row)) \(index+1) · \(w(key))"
        let binding = Binding(
            get: { amount(key, line: line) },
            set: { raw in
                if let line { send(.value(line, raw), from: page) } else { send(.money(key, raw), from: page) }
            })
        return VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            text(key).font(.headline)
            // Keep multiple pasted amounts separate until validation.
            TextField(label, text: binding, axis: .vertical)
                .lineLimit(1...3).keyboard(.decimalPad)
                .font(.title3.monospacedDigit()).textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($typing, equals: id)
                .accessibilityLabel(Text(verbatim: label)).accessibilityHint(hint(id))
                .accessibilityIdentifier("deposit.\(id)")
                .accessibilityFocused($spoken, equals: id)
            fieldError(id)
        }.id(id)
    }
    private func hint(_ key: String) -> Text {
        Text(verbatim: session.error(key).map { w($0) } ?? "")
    }
    @ViewBuilder private func fieldError(_ key: String) -> some View {
        if let message = session.error(key) {
            Label(w(message), systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.danger)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("deposit.error.\(key)")
        }
    }

    @ViewBuilder private func rows(_ page: UUID) -> some View {
        header(.rows)
        text(.rowsHint)
        ForEach(Array(a.lines.enumerated()), id: \.element.id) { i, row in
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                Text(verbatim: "\(w(.row)) \(i+1)").font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                choice(.rowType, current: row.kind, options: DepositWords.charges, page: page, row: row, index: i)
                money(.rowValue, "value-\(i)", page: page, line: row.id, index: i)
                Button(role: .destructive) {
                    send(.remove(row.id), from: page)
                } label: {
                    Label("\(w(.removeRow)) \(i+1)", systemImage: "trash").frame(minHeight: 44)
                }.accessibilityIdentifier("deposit.remove.\(i)")
            }.homerSurface()
        }
        if a.lines.count < DepositReview.maximum {
            Button {
                send(.add, from: page)
            } label: {
                Label(w(.addRow), systemImage: "plus").frame(minHeight: 44)
            }
            .accessibilityHint(hint("lines"))
            .accessibilityFocused($spoken, equals: "lines")
            .accessibilityIdentifier("deposit.add")
            .id("lines")
            fieldError("lines")
        } else {
            warning(w(.rowLimit))
        }
    }

    @ViewBuilder private func confirmRows(_ page: UUID) -> some View {
        repetitions
        Toggle(isOn: Binding(get: { a.complete }, set: { send(.complete($0), from: page) })) {
            text(.complete).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("deposit.complete")
        .accessibilityHint(hint("complete"))
        .accessibilityFocused($spoken, equals: "complete")
        .id("complete")
        fieldError("complete")
    }
    @ViewBuilder private var repetitions: some View {
        if !session.result.repeated.isEmpty {
            let rows = session.result.repeated.map(String.init).joined(separator: ", ")
            warning("\(w(.repeated)) · \(rows). \(w(.repeatedHint))")
        }
    }
    private func warning(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .foregroundStyle(HomerTheme.warning)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func summary(_ report: DepositReview.Report) -> some View {
        if !report.amounts.isEmpty {
            header(.numbers)
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                ForEach(report.amounts, id: \.key) { row in
                    figure(row)
                    Divider()
                }
            }.homerSurface()
        }
        ForEach(report.differences, id: \.key) { difference in
            VStack(alignment: .leading, spacing: 6) {
                text(difference.key).font(.headline)
                text(difference.detail)
                if difference.cents > 0 {
                    Text(verbatim: "\(w(.difference)) · \(MoveMoney.usd(difference.cents))")
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(HomerTheme.warning)
                }
            }.accessibilityElement(children: .combine)
                .accessibilityIdentifier("deposit.\(difference.key.rawValue)").homerSurface()
        }
        repetitions
        ForEach(report.notes, id: \.self) { key in
            if key == .over { warning(w(key)) } else { text(key) }
        }
        header(.evidence)
        ForEach(report.guidance, id: \.self) { text($0) }
        if !report.contacts.isEmpty {
            header(.helpTitle)
            note(.online)
            ForEach(report.contacts, id: \.self) { key in
                if let contact = key.contact {
                    VStack(alignment: .leading, spacing: 8) {
                        website(key)
                        if let url = URL(string: "tel:\(contact.phone)") {
                            Link(destination: url) {
                                Label {
                                    Text(verbatim: contact.phone).font(.title3.weight(.semibold)).monospacedDigit()
                                        .speechSpellsOutCharacters()
                                } icon: {
                                    Image(systemName: "phone")
                                }
                                .frame(minHeight: 44)
                            }.accessibilityIdentifier("deposit.call.\(key.rawValue)")
                        }
                        text(contact.hint)
                    }.homerSurface()
                }
            }
        }
        if !report.sources.isEmpty {
            header(.sources)
            ForEach(report.sources, id: \.self) { website($0) }
        }
    }
    private func figure(_ row: DepositReview.Figure) -> some View {
        let number = Text(verbatim: MoveMoney.usd(row.cents)).font(.body.weight(.semibold).monospacedDigit())
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                text(row.key).fixedSize()
                Spacer()
                number.fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                text(row.key)
                number
            }
        }.accessibilityElement(children: .combine)
            .accessibilityIdentifier("deposit.total.\(row.key.rawValue)")
    }
    @ViewBuilder private func website(_ key: Word) -> some View {
        if let url = key.url {
            Link(destination: url) {
                Label(w(key), systemImage: "arrow.up.right.square").frame(minHeight: 44)
            }.accessibilityIdentifier("deposit.source.\(key.rawValue)")
        }
    }
    @ViewBuilder private func letter(_ request: String, _ page: UUID) -> some View {
        text(.readFirst).font(.headline)
        text(.safe)
        if session.result.report?.amounts.isEmpty == false {
            Toggle(isOn: Binding(get: { session.include }, set: { send(.include($0), from: page) })) {
                text(.include).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("deposit.include")
            note(.amountWarning)
        }
        header(.letterLabel)
        Text(verbatim: request)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("deposit.letter").homerSurface()
            .id("letter-\(page)")
        // Recreate the system share control on any change to the exact
        // message, including a language change or a consent change.
        ShareLink(item: request) {
            Label(w(.shareLetter), systemImage: "square.and.arrow.up")
                .frame(minHeight: 44).fixedSize(horizontal: false, vertical: true)
        }.accessibilityIdentifier("deposit.share").id(page)
    }
}
