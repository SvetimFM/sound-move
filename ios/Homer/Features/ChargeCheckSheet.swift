import HomerDomain
import SwiftUI

struct ChargeCheckButton: View {
    var spanish = false
    @State private var showing = false
    @AccessibilityFocusState private var restore: Bool

    var body: some View {
        Button {
            showing = true
        } label: {
            Label(ChargeWords(spanish: spanish)(.launch), systemImage: "plusminus")
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .accessibilityIdentifier(spanish ? "charges.es" : "charges.open")
        .accessibilityFocused($restore)
        .openCover(isPresented: $showing, onDismiss: { restore = true }) {
            ChargeCheckSheet(spanish: spanish)
        }
    }
}

/// A self-contained worksheet. It never receives a household, offer,
/// document ID or callback through which a price could be accepted.
struct ChargeCheckSheet: View {
    typealias Word = ChargeWords.Phrase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var size
    @State private var review: ChargeReview
    @FocusState private var typing: Word?
    @AccessibilityFocusState private var spoken: String?
    private var w: ChargeWords { review.words }
    private struct Location: Equatable {
        let screen: ChargeReview.Screen
        let revision: UUID
    }
    private let top = "charges.heading"
    private let note = "charges.problem"
    private let checks = "charges.checks"
    private let list = "charges.list"

    init(spanish: Bool) {
        _review = State(initialValue: ChargeReview(spanish: spanish))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        heading
                        if let issue = review.issue {
                            Label(w(issue), systemImage: "exclamationmark.triangle")
                                .foregroundStyle(HomerTheme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier(note)
                                .accessibilityFocused($spoken, equals: note)
                                .id(note)
                        }
                        switch review.screen {
                        case .start: start
                        case .lines: lines(proxy)
                        case .edit: if let draft = review.edit { editor(draft) }
                        case .result: if let answer = review.result { comparison(answer) }
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .homerContent()
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: Location(screen: review.screen, revision: review.sheet.revision)) { old, current in
                    if current.screen == .lines && !review.sheet.lines.isEmpty
                        && (old.screen == .edit || old.screen == .lines)
                    {
                        focus(proxy, review.selection?.uuidString ?? list)
                    } else {
                        focus(proxy, top)
                    }
                }
                .onChange(of: review.issue) { _, issue in
                    if issue != nil { focus(proxy, note) }
                }
            }
            .homerScreen()
            .navigationTitle(w(.launch))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(w(.closeSheet)) { close() }
                        .accessibilityHint(w(.close))
                        .accessibilityIdentifier("charges.close")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(w(.language)) {
                        typing = nil
                        review.spanish.toggle()
                    }
                    .environment(\.locale, Locale(identifier: review.spanish ? "en_US" : "es_US"))
                    .accessibilityIdentifier("charges.language")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(w(.done)) { typing = nil }.accessibilityIdentifier("charges.keyboard")
                }
            }
        }
        .privacySensitive()
        .interactiveDismissDisabled()
        .accessibilityAction(.escape, close)
        .environment(\.locale, Locale(identifier: review.spanish ? "es_US" : "en_US"))
        .accessibilityHidden(phase != .active)
        .overlay {
            if phase != .active {
                HomerTheme.canvas.ignoresSafeArea()
                    .overlay(Label(w(.privacyScreen), systemImage: "lock"))
            }
        }
        .onChange(of: phase) { _, new in if new != .active { typing = nil } }
        .onChange(of: review.finished) { _, end in if end { dismiss() } }
        .alert(
            review.decision.map { w($0.question) } ?? w(.discard),
            isPresented: Binding(
                get: { review.decision != nil }, set: { _ in }
            ), presenting: review.decision
        ) { action in
            Button(w(action.confirm), role: .destructive) { review.resolve(action, proceed: true) }
                .accessibilityIdentifier("charges.discard")
            Button(w(.cancel), role: .cancel) { review.resolve(action, proceed: false) }
        }
        .task(id: review.reading?.id) {
            guard let job = review.reading else { return }
            let response = await job.run()
            if !Task.isCancelled { review.finishReading(response) }
        }
    }

    private func close() {
        typing = nil
        review.ask(.close)
    }
    private func focus(_ proxy: ScrollViewProxy, _ id: String) {
        typing = nil
        spoken = nil
        Task { @MainActor in
            await Task.yield()
            proxy.scrollTo(id, anchor: .top)
            spoken = id
        }
    }
    private var heading: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: w(review.title)).font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                .accessibilityFocused($spoken, equals: top)
            if review.sheet.example {
                Text(verbatim: w(.practice)).font(.headline).foregroundStyle(HomerTheme.warning)
                Button(w(.exit)) { review.leavePractice() }.frame(minHeight: 44)
                    .accessibilityIdentifier("charges.exit")
            }
        }.id(top)
    }
    private func hint(_ value: String) -> some View {
        Text(verbatim: value).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }
    private func primary(_ title: Word, _ id: String, action: @escaping () -> Void) -> some View {
        Button(w(title), action: action)
            .buttonStyle(HomerPrimaryButtonStyle())
            .accessibilityIdentifier("charges." + id)
    }
    private func link(_ title: Word, _ id: String, action: @escaping () -> Void) -> some View {
        Button(w(title), action: action).frame(minHeight: 44)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("charges." + id)
    }

    private var start: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: w(.intro))
            hint(w(.privacy))
            VStack(alignment: .leading, spacing: 6) {
                link(.typed, "manual") {
                    typing = nil
                    review.ask(.manual)
                }
                link(.tryExample, "example") {
                    typing = nil
                    review.practice()
                }
            }
            Divider()
            Text(verbatim: w(.paste)).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
            Text(verbatim: w(.pasteOnly)).font(.callout)
            hint(w(.instructions))
            TextField(w(.paste), text: Binding(get: { review.paste }, set: { review.typePaste($0) }), axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(4...8)
                .font(.body.monospacedDigit()).autocorrectionDisabled()
                .textInputAutocapitalization(.never).writingToolsBehavior(.disabled)
                .focused($typing, equals: .paste)
                .accessibilityLabel(w(.paste)).accessibilityIdentifier("charges.paste")
            hint(w(.limits))
            if review.reading != nil {
                ProgressView(w(.reading))
            } else {
                primary(.read, "read") {
                    typing = nil
                    review.beginReading()
                }.disabled(!review.canRead)
            }
        }.disabled(review.reading != nil)
    }

    private func metric(_ label: String, value: String, emphasis: Bool = false) -> some View {
        let name = Text(verbatim: label)
        let number = Text(verbatim: value).font(.body.weight(.semibold).monospacedDigit())
        return ViewThatFits(in: .horizontal) {
            if !size.isAccessibilitySize {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    name.fixedSize()
                    Spacer(minLength: 0)
                    number.fixedSize()
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                name.fixedSize(horizontal: false, vertical: true)
                number.fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(emphasis ? .headline : .body)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func lines(_ proxy: ScrollViewProxy) -> some View {
        let page = review.page
        let audit = review.sheet.audit
        let revision = review.sheet.revision
        if review.sheet.lines.isEmpty {
            Text(verbatim: w(.noneYet))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(review.counts) { item in
                    metric(w(item.key), value: item.value)
                }
            }.homerSurface()
            hint(w(.proposal))
            if review.sheet.ignored > 0 { hint(w(.checkOther)) }
            if let issue = review.warning { notice(issue) }
            if !audit.flagged.isEmpty {
                link(page.focused ? .all : .only, "flagged") {
                    review.toggleFlagged()
                    focus(proxy, list)
                }
            }
        }
        link(.add, "add") { review.beginEdit(nil, revision: revision) }
        if !review.sheet.lines.isEmpty {
            if review.canConfirmLines {
                link(.showReview, "jump") { focus(proxy, checks) }
            }
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: review.pageLabel(page)).font(HomerTheme.heading).monospacedDigit()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($spoken, equals: list)
                    .accessibilityIdentifier(list)
                    .id(list)
                ForEach(page.rows) { row in
                    Divider()
                    priceLine(row, revision: revision)
                }
                if page.count > 1 {
                    Divider()
                    HStack {
                        if page.hasPrevious {
                            link(.previous, "previous") {
                                review.changePage(-1)
                                focus(proxy, list)
                            }
                        }
                        Spacer()
                        if page.hasNext {
                            link(.next, "next") {
                                review.changePage(1)
                                focus(proxy, list)
                            }
                        }
                    }
                }
            }
            confirm(revision, proxy)
        }
        if !review.sheet.example { link(.startOver, "reset") { review.ask(.startOver) } }
    }

    private func notice(_ key: Word) -> some View {
        Label(w(key), systemImage: "exclamationmark.triangle")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(HomerTheme.warning).fixedSize(horizontal: false, vertical: true)
    }
    private func priceLine(_ row: ChargePage.Row, revision: UUID) -> some View {
        let item = row.line
        let name = row.heading(w)
        let actionID = String(row.position)
        return VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: name).font(.subheadline.weight(.medium))
                .foregroundStyle(row.needsAttention ? HomerTheme.warning : HomerTheme.secondaryInk)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("charges.row." + actionID)
                .accessibilityFocused($spoken, equals: item.id.uuidString)
                .id(item.id.uuidString)
            if let number = row.price {
                metric(item.label.isEmpty ? w(item.role.title) : item.label, value: number, emphasis: true)
            }
            if row.showsSource, let excerpt = item.source?.excerpt {
                Text(verbatim: w(.from) + " · " + excerpt).fixedSize(horizontal: false, vertical: true)
            }
            if let feedback = row.feedback { notice(feedback) }
            let layout =
                size.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 24))
            layout {
                if row.showsEdit {
                    link(.change, "edit." + actionID) { review.beginEdit(item.id, revision: revision) }
                        .accessibilityLabel(w(.change) + " · " + name)
                }
                if item.canRestore {
                    link(.restore, "undo." + actionID) { review.restore(item.id, revision: revision) }
                        .accessibilityLabel(w(.restore) + " · " + name)
                } else if row.showsExclusion {
                    link(row.action, "skip." + actionID) { review.exclude(item.id, revision: revision) }
                        .accessibilityLabel(w(row.action) + " · " + name)
                }
            }
        }
    }

    private func confirm(_ revision: UUID, _ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: w(.details)).font(HomerTheme.heading)
                .accessibilityAddTraits(.isHeader).accessibilityFocused($spoken, equals: checks).id(checks)
            if review.canConfirmLines {
                if !review.sheet.audit.repeated.isEmpty {
                    Toggle(
                        w(.checkRepeats),
                        isOn: Binding(
                            get: { review.repeats }, set: { review.check($0, revision: revision, duplicate: true) })
                    )
                    .accessibilityIdentifier("charges.repeated")
                }
                Toggle(
                    w(.ready), isOn: Binding(get: { review.reviewed }, set: { review.check($0, revision: revision) })
                )
                .accessibilityIdentifier("charges.confirm")
                primary(.calculate, "compare") { review.compare(revision) }
                    .disabled(!review.canCompare)
            } else if !review.sheet.audit.unresolved.isEmpty {
                hint(w(.confirmFirst))
                link(.only, "showQuestions") {
                    if !review.page.focused { review.toggleFlagged() }
                    focus(proxy, list)
                }
            } else {
                hint(w(.noPrices))
                link(.add, "addHere") { review.beginEdit(nil, revision: revision) }
            }
        }
        .toggleStyle(ReviewCheckStyle())
        .padding(16).background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func binding(_ id: UUID, _ key: WritableKeyPath<ChargeEdit, String>) -> Binding<String> {
        Binding(
            get: { review.edit?.id == id ? review.edit?[keyPath: key] ?? "" : "" },
            set: { value in
                review.update(id) { $0[keyPath: key] = value }
            })
    }

    @ViewBuilder private func editor(_ draft: ChargeEdit) -> some View {
        if let source = draft.original?.source {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: w(.from) + " · " + w(.line) + " " + String(source.number))
                    .font(.headline).accessibilityAddTraits(.isHeader)
                if let excerpt = source.excerpt { Text(verbatim: excerpt).fixedSize(horizontal: false, vertical: true) }
                if source.note != .proposed { hint(w(source.note)) }
                hint(w(.sourceHint))
            }.homerSurface()
        }
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: w(.type)).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(ChargeRole.choices, id: \.self) { role in
                let selected = draft.role == role
                Button {
                    typing = nil
                    review.update(draft.id) { $0.role = role }
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: selected ? "circle.inset.filled" : "circle")
                            .font(.title3).accessibilityHidden(true)
                        Text(verbatim: w(role.title)).frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }.contentShape(Rectangle()).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("charges.role." + role.rawValue)
            }
        }
        if draft.role == .open {
            hint(w(.chooseRole))
        } else {
            if draft.role.service {
                VStack(alignment: .leading, spacing: 7) {
                    Text(verbatim: w(.description)).font(.headline)
                    TextField(w(.description), text: binding(draft.id, \.label), axis: .vertical)
                        .lineLimit(1...4).textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled().writingToolsBehavior(.disabled)
                        .focused($typing, equals: .description)
                        .accessibilityLabel(w(.description))
                        .accessibilityIdentifier("charges.description")
                    hint(w(.labelHint))
                }
            }
            VStack(alignment: .leading, spacing: 7) {
                Text(verbatim: w(.price)).font(.headline)
                TextField(w(.price), text: binding(draft.id, \.price))
                    .textFieldStyle(.roundedBorder)
                    .font(.title3.monospacedDigit())
                    .keyboard(.numbersAndPunctuation)
                    .autocorrectionDisabled().writingToolsBehavior(.disabled)
                    .focused($typing, equals: .price)
                    .accessibilityLabel(w(.price))
                    .accessibilityIdentifier("charges.price")
                hint(w(.priceHelp))
                hint(w(.knownZero))
                if case .success(let value) = draft.preview {
                    metric(w(draft.role.title), value: CommitPolicy.formatMoney(value), emphasis: true)
                        .padding(.top, 8)
                }
            }
            primary(.record, "keep") {
                typing = nil
                review.keepEdit(draft.id)
            }
        }
        link(.cancel, "cancelEdit") {
            typing = nil
            if review.edit?.id == draft.id { review.ask(.cancelEdit) }
        }
    }

    @ViewBuilder private func comparison(_ answer: ChargeComparison) -> some View {
        Text(verbatim: answer.summary(w)).font(.title3.weight(.semibold).monospacedDigit())
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("charges.summary")
        VStack(alignment: .leading, spacing: 12) {
            ForEach(answer.amounts(w)) { amount in
                if amount.key == .listed || amount.key == .deposit { Divider() }
                metric(w(amount.key), value: amount.value, emphasis: amount.key == .listed || amount.key == .total)
            }
        }.homerSurface()
        if answer.negative { notice(.negative) }
        if answer.depositAbove { notice(.highDeposit) }
        if answer.deposit != nil { hint(w(.separateNote)) }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(review.counts) { entry in metric(w(entry.key), value: entry.value) }
            hint(w(.scope))
        }
        Text(verbatim: w(.ask)).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
        Text(verbatim: w(answer.question))
            .padding(16).background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 16))
            .accessibilityIdentifier("charges.question")
        primary(.backToList, "back") { review.revisit() }
        if !review.sheet.example { link(.startOver, "again") { review.ask(.startOver) } }
    }
}
