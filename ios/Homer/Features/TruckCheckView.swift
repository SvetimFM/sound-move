import HomerDomain
import SwiftUI
import UIKit

/// Only Truck supplies a workspace. The route through public help never
/// receives a board, storage, an editor's contents or a callback to save.
struct TruckCheckButton: View {
    var work: MoveWorkspace? = nil
    var spanish = false
    @State private var start: TruckGuideStart?
    @State private var receipt: Receipt?

    fileprivate struct Receipt {
        let id: UUID
        let words: TruckWords
    }

    var body: some View {
        Button {
            start = TruckGuideStart(spanish: spanish)
        } label: {
            Label {
                Text(verbatim: TruckWords(spanish: spanish)[.entry])
            } icon: {
                Image(systemName: "truck.box")
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier(work == nil ? "arrival.public" : "arrival.truck")
        .openCover(item: $start) { item in
            TruckCheckView(work: work, spanish: item.spanish, receipt: work == nil ? nil : $receipt)
        }
        if let work, let receipt, work.board.journal.contains(where: { $0.id == receipt.id }) {
            MoveRowLink(
                work: work, destination: .history, title: receipt.words[.saved], detail: receipt.words[.activity]
            )
            .accessibilityIdentifier("arrival.receipt")
        }
    }
}

private struct TruckCheckView: View {
    typealias Word = TruckCheck.Word
    private enum Step { case details, call, preview }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var height
    @State private var spanish: Bool
    @State private var check: TruckCheck
    @State private var input: TruckCheck.Input
    @State private var prepared: TruckNote?
    @State private var step = Step.details
    @State private var confirming = false
    @State private var help: TruckGuideStart?
    @State private var problem: Word?
    @State private var showUnits = false
    @State private var showingEnglish = false
    @State private var saved = false
    @FocusState private var writing: Word?
    @AccessibilityFocusState private var heading: Bool
    @AccessibilityFocusState private var feedback: Bool

    private let work: MoveWorkspace?

    private let receipt: Binding<TruckCheckButton.Receipt?>?

    init(work: MoveWorkspace?, spanish: Bool, receipt: Binding<TruckCheckButton.Receipt?>?) {
        self.receipt = receipt
        self.work = work
        let initial = TruckCheck(board: work?.board)
        _check = State(initialValue: initial)
        _input = State(initialValue: initial.input)
        _spanish = State(initialValue: spanish)
    }

    private var words: TruckWords { TruckWords(spanish: spanish) }
    private func text(_ key: Word) -> Text { Text(verbatim: words[key]) }
    private var title: Word {
        switch step {
        case .details: .entry
        case .call: .result
        case .preview: .noteTitle
        }
    }
    private var current: Bool {
        guard let work else { return true }
        return work.app.household?.id == work.board.move.householdId && check.isCurrent(work.board, now: Date())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                    text(title).font(HomerTheme.display)
                        .accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
                    Button {
                        showHelp()
                    } label: {
                        Label {
                            text(.help)
                        } icon: {
                            Image(systemName: "lifepreserver")
                        }
                        .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("arrival.help")
                    if !current {
                        warning(.stale)
                        primary(.close, action: close)
                    } else {
                        switch step {
                        case .details: details
                        case .call: review(check.result)
                        case .preview: preview
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                .homerContent()
            }
            .id(step)
            .onAppear { heading = true }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                if pinned && step == .details && writing == nil && current {
                    primary(.compare, action: compare).homerContent().background(HomerTheme.canvas)
                }
            }
            .homerScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .confirmationDialog(words[.resetTitle], isPresented: $confirming, titleVisibility: .visible) {
                Button(words[.resetAction], role: .destructive) {
                    check.reset()
                    input = check.input
                    showUnits = false
                    showingEnglish = false
                    go(.details)
                }
                Button(words[.cancel], role: .cancel) {}
            }
            .openCover(item: $help) { start in
                PublicHelpSheet(spanish: start.spanish, editing: true)
            }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
    }
    private var pinned: Bool { height != .compact && !typeSize.isAccessibilitySize }
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button {
                close()
            } label: {
                Image(systemName: "xmark")
            }
            .accessibilityLabel(text(.close)).accessibilityIdentifier("arrival.close")
        }
        if step != .details && current {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    go(step == .preview ? .call : .details)
                } label: {
                    Image(systemName: "chevron.backward")
                }
                .accessibilityLabel(text(.back)).accessibilityIdentifier("arrival.back")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                showHelp()
            } label: {
                Image(systemName: "lifepreserver")
            }
            .accessibilityLabel(text(.help)).accessibilityIdentifier("arrival.emergency")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                writing = nil
                spanish.toggle()
                if step == .preview { prepared = check.note(spanish: spanish) }
            } label: {
                text(.language)
            }
            .accessibilityIdentifier("arrival.language")
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button {
                writing = nil
            } label: {
                Image(systemName: "keyboard.chevron.compact.down")
            }
            .accessibilityLabel(Text(verbatim: spanish ? "Ocultar teclado" : "Hide keyboard"))
            .accessibilityIdentifier("arrival.hideKeyboard")
        }
    }

    private func showHelp() {
        writing = nil
        help = TruckGuideStart(spanish: spanish)
    }
    private func close() {
        writing = nil
        prepared = nil
        input = TruckCheck.Input()
        check = TruckCheck()
        dismiss()
    }
    private func go(_ destination: Step) {
        writing = nil
        problem = nil
        prepared = destination == .preview ? check.note(spanish: spanish) : nil
        step = destination
    }

    private func compare() {
        writing = nil
        guard check.update(input) else {
            problem = .tooLong
            feedback = true
            return
        }
        go(.call)
    }
    private func save() {
        guard !saved, current, let work, step == .preview, let prepared,
            let latest = check.note(spanish: spanish), latest.id == prepared.id, latest.detail == prepared.detail
        else {
            problem = .stale
            feedback = true
            return
        }
        do {
            let entry = try work.saveTruckNote(prepared)
            receipt?.wrappedValue = TruckCheckButton.Receipt(id: entry, words: words)
            saved = true
            UIAccessibility.post(notification: .announcement, argument: words[.saved])
            close()
        } catch MoveInputError.reference {
            problem = .stale
            feedback = true
        } catch {
            problem = .saveIssue
            feedback = true
        }
    }

    private func header(_ key: Word) -> some View {
        text(key).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
    }
    private func caption(_ key: Word) -> some View {
        text(key).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }
    private func warning(_ key: Word) -> some View {
        Label {
            text(key)
        } icon: {
            Image(systemName: "exclamationmark.triangle")
        }
        .foregroundStyle(HomerTheme.warning).fixedSize(horizontal: false, vertical: true)
    }
    private func primary(_ key: Word, action: @escaping () -> Void) -> some View {
        Button(action: action) { text(key).fixedSize(horizontal: false, vertical: true) }
            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier(
                key == .close ? "arrival.done" : "arrival.\(key.rawValue)")
    }
    private func editable(_ key: Word) -> Binding<Bool> {
        Binding(
            get: { input.changes.contains(key) },
            set: { on in
                if on { input.changes.insert(key) } else { input.changes.remove(key) }
            })
    }
    private func choices(_ key: Word, items: [Word], selection: Word, set: @escaping (Word) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header(key)
            ForEach(items, id: \.self) { item in
                let selected = selection == item
                let label: Word = item == .confirmed && check.input.vehicle == .ownRental ? .verifiedHelpers : item
                Button {
                    writing = nil
                    if !selected { set(item) }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
                            .foregroundStyle(selected ? HomerTheme.accent : HomerTheme.secondaryInk)
                        text(label).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("arrival.\(key.rawValue).\(item.rawValue)")
            }
        }
    }

    private var details: some View {
        Group {
            text(.intro)
            if check.result.concerns { warning(.older) }
            caption(.optional)
            choices(.vehicle, items: TruckWords.vehicle, selection: input.vehicle) { input.vehicle = $0 }
            if input.vehicle == .ownRental {
                text(.helpers)
            } else {
                choices(.route, items: TruckWords.route, selection: input.route) { input.route = $0 }
                caption(input.route == .washington ? .waAdvice : input.route == .interstate ? .usAdvice : .askRoute)
                if work != nil { caption(.routeNote) }
                if check.reference.role != nil { suggested(check.reference) }
                header(.compareTitle)
                caption(.privacy)
                field(.paperName)
                field(.truckName)
                caption(.howNumber)
                field(.paperRegistration)
                field(.truckRegistration)
                DisclosureGroup(isExpanded: $showUnits) {
                    VStack(alignment: .leading, spacing: 12) {
                        caption(.unitHint)
                        field(.paperUnit)
                        field(.truckUnit)
                    }
                } label: {
                    text(.units).font(.headline).frame(minHeight: 44)
                }
                .accessibilityIdentifier("arrival.units")
            }
            VStack(alignment: .leading, spacing: 10) {
                header(.changes)
                ForEach(TruckWords.changes, id: \.self) { key in
                    Toggle(isOn: editable(key)) { text(key).fixedSize(horizontal: false, vertical: true) }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("arrival.change.\(key.rawValue)")
                }
            }
            if let problem { warning(problem).accessibilityFocused($feedback) }
            if !pinned { primary(.compare, action: compare) }
        }
    }
    private func field(_ key: Word) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            text(key).font(.subheadline).accessibilityHidden(true)
            TextField(
                "",
                text: Binding(
                    get: { input[key] },
                    set: { v in
                        // Preserve an obvious invalid character for an excessive paste.
                        // Neither a cut-off name nor a shortened number is comparable.
                        input[key] = v.utf16.count > 256 ? "�" : v
                        problem = nil
                    }), axis: .vertical
            )
            .lineLimit(1...3)
            .textFieldStyle(.roundedBorder).textInputAutocapitalization(.never)
            .autocorrectionDisabled().writingToolsBehavior(.disabled)
            .focused($writing, equals: key).privacySensitive()
            .frame(minHeight: 44)
            .accessibilityLabel(text(key))
            .accessibilityIdentifier("arrival.\(key.rawValue)")
            if input[key].contains("�") { warning(.tooLong) }
        }
    }
    private func suggested(_ ref: TruckCheck.Reference) -> some View {
        let seller: Word =
            ref.role == .broker ? .arranging : ref.role == .carrier && ref.hint != .twoNames ? .carrierSeller : .seller
        return VStack(alignment: .leading, spacing: 12) {
            header(.selected)
            if !ref.sellerName.isEmpty { company(seller, ref.sellerName) }
            if !ref.carrierName.isEmpty && (ref.role != .carrier || ref.hint != nil) {
                company(.carrier, ref.carrierName)
            }
            if let hint = ref.hint { text(hint) }
            caption(ref.paperName.isEmpty && ref.paperRegistration.isEmpty ? .noSuggestion : .reviewPrefill)
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }
    private func company(_ key: Word, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            caption(key)
            Text(verbatim: value).font(.headline).privacySensitive()
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func review(_ result: TruckCheck.Result) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(result.actions.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline) {
                    Text("\(i+1).").font(.headline).accessibilityHidden(true)
                    text(result.actions[i]).font(i == 0 ? .headline : .body)
                }.accessibilityElement(children: .combine)
            }
        }
        comparison(result)
        if !result.remaining.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                header(.more)
                ForEach(result.remaining, id: \.self) { item in text(item) }
            }
        }
        script(result.script)
        Toggle(isOn: Binding(get: { check.independent }, set: { check.confirmSource($0) })) {
            text(.independent).fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 44).accessibilityIdentifier("arrival.independent")
        choices(.office, items: TruckWords.office, selection: check.office) { check.answer($0) }
        callFeedback(result)
        if work != nil {
            if result.canNote {
                primary(.review) { go(.preview) }
            } else {
                caption(.nothing)
            }
        } else {
            caption(.publicOnly)
            primary(.close, action: close)
        }
        Button {
            go(.details)
        } label: {
            text(.edit).frame(minHeight: 44)
        }
        .accessibilityIdentifier("arrival.edit")
        Button {
            confirming = true
        } label: {
            text(.reset).frame(minHeight: 44)
        }
        .accessibilityIdentifier("arrival.reset")
    }

    private func comparison(_ result: TruckCheck.Result) -> some View {
        let labels: [Word] = [.vehicleName, .registration, .unit]
        let context = [input.vehicle] + TruckWords.changes.filter { input.changes.contains($0) }
        return VStack(alignment: .leading, spacing: 12) {
            header(.noteAction)
            Text(verbatim: context.map { words[$0] }.joined(separator: " · "))
            ForEach(result.pairs.indices, id: \.self) { i in
                let key = result.pairs[i]
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    caption(labels[i])
                    text(key).font(.headline)
                        .foregroundStyle(key == .different || key == .mixed ? HomerTheme.warning : HomerTheme.ink)
                }.accessibilityElement(children: .combine)
            }
            ForEach(result.issues, id: \.self) { key in warning(key) }
            if result.gaps { text(.followUp) }
            caption(.notProof)
            if !result.previous.isEmpty {
                header(.earlierTitle)
                Text(verbatim: result.previous.map { words[$0] }.joined(separator: " "))
            }
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }
    private func script(_ key: Word) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header(.ask)
            text(.call)
            text(key).font(.system(.title3, design: .serif))
                .accessibilityIdentifier("arrival.script")
            if spanish {
                DisclosureGroup(isExpanded: $showingEnglish) {
                    Text(verbatim: TruckWords()[key])
                        .font(.system(.title3, design: .serif))
                        .environment(\.locale, Locale(identifier: "en_US"))
                } label: {
                    text(.englishScript).frame(minHeight: 44)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }
    @ViewBuilder private func callFeedback(_ result: TruckCheck.Result) -> some View {
        if result.denied {
            warning(.denial)
        } else {
            if result.earlierDenial { warning(.earlierDenial) }
            if let message = result.call { text(message) } else if result.answered { text(.trusted) }
        }
    }
    @ViewBuilder private var preview: some View {
        if let prepared {
            text(.noteDetail)
            caption(.syncing)
            VStack(alignment: .leading, spacing: 12) {
                header(.context)
                Text(verbatim: prepared.detail)
                    .accessibilityIdentifier("arrival.note")
            }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
            if let problem { warning(problem).accessibilityFocused($feedback) }
            primary(.save, action: save).disabled(saved)
            Button {
                go(.call)
            } label: {
                text(.back).frame(minHeight: 44)
            }
            .accessibilityIdentifier("arrival.return")
        } else {
            warning(.stale)
        }
    }
}
