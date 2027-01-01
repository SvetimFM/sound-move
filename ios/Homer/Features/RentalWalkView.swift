import HomerContracts
import HomerDomain
import SwiftUI
import UIKit

struct RentalWalkButton: View {
    var work: MoveWorkspace?
    var spanish = false
    @State private var showing = false

    var body: some View {
        let words = RentalWords(spanish: spanish)
        let count = work?.board.rentalRecords.count ?? 0
        let title = words[work == nil ? .walkShort : .walkTitle]
        Button {
            showing = true
        } label: {
            Label {
                Text(verbatim: count == 0 ? title : "\(title) (\(count))")
            } icon: {
                Image(systemName: "house")
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
        }
        .accessibilityIdentifier(work == nil ? "rental.public" : "rental.open")
        .openCover(isPresented: $showing) {
            RentalWalkView(work: work, spanish: spanish)
        }
    }
}

struct RentalWalkView: View {
    private typealias Word = RentalWords.Phrase
    private enum Decision: Identifiable {
        case close, back, clear
        case replace(RentalAreaCondition)
        case remove(RentalRecord)
        var id: Word {
            switch self {
            case .close: .abandon
            case .back: .editHint
            case .clear: .clearHint
            case .replace: .changeHint
            case .remove: .removeTitle
            }
        }
        var accept: Word {
            switch self {
            case .close: .discard
            case .back: .abandonEdit
            case .clear: .areaUndo
            case .replace: .replaceChoice
            case .remove: .removeVisit
            }
        }
    }

    let work: MoveWorkspace?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var height
    @State private var session: RentalSession
    @State private var savedWithoutPreview = false
    @State private var spanish: Bool
    @State private var decision: Decision?
    @State private var help: TruckGuideStart?
    @State private var error: Word?
    @State private var notice: Word?
    @State private var checkingDeposit = false
    @AccessibilityFocusState private var depositFocus: Bool
    @State private var choosingDay = false
    @State private var dayChoice = Date()
    @AccessibilityFocusState private var currentPart: RentalAreaPart?
    @FocusState private var writing: Bool
    @AccessibilityFocusState private var heading: Bool
    @AccessibilityFocusState private var feedback: Bool

    init(work: MoveWorkspace?, spanish: Bool) {
        self.work = work
        _session = State(initialValue: RentalSession(board: work?.board))
        _spanish = State(initialValue: spanish)
    }

    private var words: RentalWords { RentalWords(spanish: spanish) }
    private func text(_ word: Word) -> Text { Text(verbatim: words[word]) }
    private func header(_ word: Word) -> some View {
        text(word).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
    }
    private func note(_ word: Word) -> some View {
        text(word).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }
    private var title: String {
        switch session.step {
        case .choose: words[.walkTitle]
        case .guide: words.label(session.draft.home)
        case .room: words[.roomScreen]
        case .area: words.label(session.finding.part)
        case .review: words[.reviewTitle]
        case .saved: words[.storedTitle]
        case .report: words[.reportTitle]
        }
    }
    private var current: Bool {
        if savedWithoutPreview || work?.saveStatus.pending != nil { return false }
        if let work, work.app.household?.id != work.board.move.householdId { return false }
        return session.current(on: work?.board)
    }
    private var pinned: Bool {
        height != .compact && !typeSize.isAccessibilitySize && !writing && session.step != .choose
    }
    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
                        Text(verbatim: title).font(HomerTheme.display)
                            .accessibilityAddTraits(.isHeader).accessibilityFocused($heading)
                        if let notice { text(notice).font(.headline).foregroundStyle(HomerTheme.accent) }
                        if current {
                            content
                            if let error { warning(error).accessibilityFocused($feedback).id("rental-message") }
                            if !pinned { primary }
                        } else if savedWithoutPreview {
                            Text(verbatim: RentalSession.savedVisitNotice(spanish: spanish))
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityFocused($feedback)
                                .accessibilityIdentifier("rental.saved.waiting")
                                .onAppear { feedback = true }
                            button(.closeButton, perform: close)
                        } else {
                            warning(.stale)
                            button(.closeButton, perform: close)
                        }
                    }
                    .multilineTextAlignment(.leading).homerContent()
                }
                .id(session.step)
                .scrollDismissesKeyboard(.interactively)
                .onAppear { if session.step == .choose { heading = true } }
                .onChange(of: session.step) { previous, next in
                    error = nil
                    if previous == .area && next == .room {
                        let part = session.finding.part
                        reader.scrollTo(part, anchor: .center)
                        currentPart = part
                    } else {
                        heading = true
                    }
                }
                .onChange(of: error) { _, message in
                    guard message != nil else { return }
                    reader.scrollTo("rental-message", anchor: .bottom)
                    feedback = true
                }
                .safeAreaInset(edge: .bottom) {
                    if current && pinned {
                        primary.homerContent().background(HomerTheme.canvas)
                    }
                }
            }
            .homerScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .alert(item: $decision) { request in
                Alert(
                    title: text(request.id), message: message(for: request),
                    primaryButton: .destructive(text(request.accept)) { confirm(request) },
                    secondaryButton: .cancel(text(.neverMind)))
            }
            .openCover(item: $help) { request in PublicHelpSheet(spanish: request.spanish, editing: true) }
            .openCover(isPresented: $checkingDeposit, onDismiss: { depositFocus = true }) {
                RentalDepositSheet(spanish: spanish)
            }
        }
        .interactiveDismissDisabled(session.pending)
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .onChange(of: current) { _, ok in
            if !ok {
                writing = false
                decision = nil
                choosingDay = false
                session.includeDescriptions = false
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button {
                if current && session.pending { decision = .close } else { close() }
            } label: {
                Image(systemName: "xmark")
            }
            .accessibilityLabel(text(.closeButton)).accessibilityIdentifier("rental.close")
        }
        if current && session.step != .choose {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    writing = false
                    if !session.back() { decision = .back }
                    notice = nil
                } label: {
                    Image(systemName: "chevron.backward")
                }
                .accessibilityLabel(text(session.step == .saved ? .returnToList : .backButton))
                .accessibilityIdentifier("rental.back")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                writing = false
                help = TruckGuideStart(spanish: spanish)
            } label: {
                Image(systemName: "lifepreserver")
            }
            .accessibilityLabel(text(.moreHelp)).accessibilityIdentifier("rental.help")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                writing = false
                spanish.toggle()
            } label: {
                text(.changeLanguage)
            }
            .accessibilityIdentifier("rental.language")
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button {
                writing = false
            } label: {
                text(.doneButton)
            }.accessibilityIdentifier("rental.hideKeyboard")
        }
    }

    private func close() {
        writing = false
        session = RentalSession(board: work?.board)
        dismiss()
    }

    private func message(for request: Decision) -> Text? {
        switch request {
        case .close: text(.discardHint)
        case .remove: text(.removeHint)
        default: nil
        }
    }

    private func confirm(_ request: Decision) {
        switch request {
        case .close: close()
        case .back: session.back(discard: true)
        case .clear: session.clearArea()
        case .replace(let value):
            session.finding.choose(value, discard: true)
            error = nil
        case .remove(let row):
            attempt {
                guard let work, current, session.step == .saved, session.selected?.id == row.id else {
                    throw RentalIssue.stale
                }
                try work.refresh()
                guard session.current(on: work.board) else { throw RentalIssue.stale }
                try work.save(.delete(row.id))
                guard work.saveStatus.pending == nil else { close(); return }
                session = RentalSession(board: work.board)
                announce(.cleared)
            }
        }
    }

    private func attempt(_ action: () throws -> Void) {
        writing = false
        error = nil
        notice = nil
        do { try action() } catch let reason as RentalIssue {
            self.error = Word(rawValue: reason.rawValue) ?? .badRecord
        } catch MoveInputError.reference { self.error = .stale } catch { self.error = .savingError }
    }

    private func announce(_ word: Word) {
        notice = word
        UIAccessibility.post(notification: .announcement, argument: words[word])
    }
    private func save() {
        guard let work, current, session.step == .review else { return }
        attempt {
            let review = try session.saveCandidate(on: work.board)
            let id = try work.saveRental(review)
            guard session.finishSaving(id, on: work.saveStatus.pending == nil ? work.board : nil) else {
                savedWithoutPreview = true
                return
            }
            announce(.saveSuccess)
        }
    }
    private func warning(_ key: Word) -> some View {
        Label {
            text(key)
        } icon: {
            Image(systemName: "exclamationmark.triangle")
        }
        .foregroundStyle(HomerTheme.warning)
        .fixedSize(horizontal: false, vertical: true)
    }
    private func button(_ key: Word, perform action: @escaping () -> Void) -> some View {
        Button(action: action) { text(key).fixedSize(horizontal: false, vertical: true) }
            .buttonStyle(HomerPrimaryButtonStyle())
            .accessibilityIdentifier("rental.\(key.rawValue)")
    }

    @ViewBuilder private var content: some View {
        switch session.step {
        case .choose: choose
        case .guide:
            guide
            if session.draft.home == .leaving { depositCheck }
        case .room: room
        case .area: area
        case .review, .saved:
            if let snapshot = session.snapshot {
                review(snapshot)
                if snapshot.home == .leaving { depositCheck }
            }
        case .report:
            if let snapshot = session.snapshot { copy(snapshot) }
        }
    }
    @ViewBuilder private var primary: some View {
        switch session.step {
        case .choose: EmptyView()
        case .guide: button(.begin) { session.room() }
        case .room: button(.previewRoom) { attempt { try session.prepare() } }
        case .area: button(.areaKeep) { attempt { try session.keep() } }
        case .review:
            if work != nil { button(.saveRoom, perform: save) } else { button(.viewReport) { session.preview() } }
        case .saved:
            button(.anotherRoom) {
                notice = nil
                session.another(sameRoom: false)
            }
        case .report:
            if let report = session.report(on: work?.board, words: words) {
                ShareLink(item: report) {
                    Label {
                        text(.shareRoom)
                    } icon: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("rental.share")
            }
        }
    }

    private var depositCheck: some View {
        let copy = DepositWords(spanish: spanish)
        return VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            Button {
                writing = false
                checkingDeposit = true
            } label: {
                Label(copy(.launch), systemImage: "dollarsign.circle")
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true).frame(minHeight: 44)
            }
            .accessibilityFocused($depositFocus)
            .accessibilityIdentifier("rental.depositReview")
            Text(verbatim: copy(.summary)).font(.callout).foregroundStyle(HomerTheme.secondaryInk)
        }.homerSurface()
    }

    private var choose: some View {
        Group {
            text(.lead)
            header(.chooseHome)
            ForEach(RentalWalkHome.allKnown, id: \.self) { home in
                Button {
                    notice = nil
                    session.start(home)
                } label: {
                    HStack {
                        Text(verbatim: words.label(home)).font(.headline)
                        Spacer()
                        Image(systemName: "arrow.forward").accessibilityHidden(true)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityIdentifier("rental.home.\(home.rawValue)")
            }
            depositCheck
            note(.limits)
            if work == nil { text(.oneTime) }
            if let rows = work?.board.rentalRecords, !rows.isEmpty {
                header(.past)
                ForEach(Array(rows.reversed())) { row in
                    visit(row)
                    Divider()
                }
            }
            note(.scope)
        }
    }
    private func visit(_ row: RentalRecord) -> some View {
        let w = row.value.walk
        return Button {
            guard let work else { return }
            attempt { try session.open(row.id, on: work.board) }
        } label: {
            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                Text(verbatim: words.title(w)).font(.headline)
                Text(verbatim: w.observedOn?.description ?? words[.noDay])
                Text(verbatim: words.overview(w)).font(.subheadline)
                stamp(row)
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .privacySensitive()
    }
    private func stamp(_ row: RentalRecord) -> some View {
        let value = row.occurredAt.formatted(
            Date.FormatStyle(date: .abbreviated, time: .standard)
                .locale(Locale(identifier: spanish ? "es_US" : "en_US")))
        return Text(verbatim: "\(words[row.fromGuide ? .whenCopied : .whenWritten]) · \(value)")
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }

    private func chooseOption<Value: Hashable>(
        _ key: Word, selection: Binding<Value>, values: [Value], label: @escaping (Value) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            text(key).font(.headline)
            Menu {
                ForEach(values, id: \.self) { option in
                    Button {
                        selection.wrappedValue = option
                    } label: {
                        if option == selection.wrappedValue {
                            Label {
                                Text(verbatim: label(option))
                            } icon: {
                                Image(systemName: "checkmark")
                            }
                        } else {
                            Text(verbatim: label(option))
                        }
                    }
                }
            } label: {
                HStack {
                    Text(verbatim: label(selection.wrappedValue)).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(text(key))
            .accessibilityValue(Text(verbatim: label(selection.wrappedValue)))
            .accessibilityIdentifier("rental.\(key.rawValue)")
        }
    }
    @ViewBuilder private var guide: some View {
        let advice = RentalAdvice(session.draft.walk)
        if session.reused { note(.checkEarlier) }
        chooseOption(
            .locationQuestion, selection: $session.draft.region, values: RentalWalkRegion.allKnown, label: words.label)
        note(.regionHint)
        chooseOption(
            .holding, selection: $session.draft.deposit, values: RentalWalkDeposit.allKnown, label: words.label)
        chooseOption(
            .sheetStatus, selection: $session.draft.checklist, values: RentalWalkChecklist.allKnown, label: words.label)
        chooseOption(.keyStatus, selection: $session.draft.keys, values: RentalWalkKeys.allKnown, label: words.label)
        header(.steps)
        ForEach(advice.steps.indices, id: \.self) { index in
            HStack(alignment: .firstTextBaseline) {
                Text("\(index+1).").font(.headline).accessibilityHidden(true)
                text(advice.steps[index]).font(index == 0 ? .headline : .body)
            }.accessibilityElement(children: .combine)
        }
        VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
            text(.say).font(.headline)
            text(advice.script).font(HomerTheme.heading).textSelection(.enabled)
            DisclosureGroup {
                Text(verbatim: RentalWords(spanish: !spanish)[advice.script])
                    .environment(\.locale, Locale(identifier: spanish ? "en_US" : "es_US"))
                    .textSelection(.enabled).padding(.top, 8)
            } label: {
                text(.sayOther).frame(minHeight: 44)
            }
        }.homerSurface()
        DisclosureGroup {
            VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                ForEach(advice.context, id: \.self) { k in
                    text(k).font(k == .helpCity ? .headline : .body).textSelection(.enabled)
                }
                if !advice.sources.isEmpty { note(.sourceHint) }
                ForEach(advice.sources, id: \.self) { k in
                    if let link = RentalWords.links[k], let url = URL(string: link) {
                        Link(destination: url) {
                            Label {
                                text(k)
                            } icon: {
                                Image(systemName: "arrow.up.right.square")
                            }.frame(minHeight: 44)
                        }
                    }
                }
            }.padding(.top, 8)
        } label: {
            text(.rules).font(.headline).frame(minHeight: 44)
        }.accessibilityElement(children: .contain).accessibilityIdentifier("rental.rules")
    }

    @ViewBuilder private var room: some View {
        Text(verbatim: words.label(session.draft.home)).font(.headline)
        chooseOption(.chooseSpace, selection: $session.draft.room, values: RentalWalkRoom.allKnown, label: words.label)
        chooseOption(.whichOne, selection: $session.draft.number, values: Array(1...40)) { String($0) }
        note(.roomHint)
        day
        header(.bodyParts)
        note(.partHint)
        VStack(spacing: 0) {
            ForEach(RentalAreaPart.allKnown, id: \.self) { part in
                Divider()
                partButton(part).id(part).accessibilityFocused($currentPart, equals: part)
            }
        }
    }
    @ViewBuilder private var day: some View {
        VStack(alignment: .leading, spacing: 4) {
            text(.dayLabel).font(.headline)
            if let selected = session.draft.day {
                Button {
                    chooseDay(starting: selected)
                } label: {
                    Label {
                        Text(verbatim: selected.description)
                    } icon: {
                        Image(systemName: "calendar")
                    }.frame(minHeight: 44)
                }.accessibilityIdentifier("rental.date")
                Button {
                    session.draft.day = nil
                } label: {
                    text(.noDayButton).frame(minHeight: 44)
                }.accessibilityIdentifier("rental.noDay")
            } else {
                note(.noDay)
                Button {
                    chooseDay(starting: CalendarDate.civil(Date()))
                } label: {
                    Label {
                        text(.pickDay)
                    } icon: {
                        Image(systemName: "calendar")
                    }.frame(minHeight: 44)
                }.accessibilityIdentifier("rental.pickDay")
                Button {
                    session.draft.day = CalendarDate.civil(Date())
                } label: {
                    text(.todayButton).frame(minHeight: 44)
                }.accessibilityIdentifier("rental.today")
            }
        }
        .openSheet(isPresented: $choosingDay) {
            dayPicker
        }
    }

    private func chooseDay(starting date: CalendarDate) {
        dayChoice = date.noon(zone: .gmt)
        choosingDay = true
    }

    private var dayPicker: some View {
        let first = CalendarDate(year: 1900, month: 1, day: 1).noon(zone: .gmt)
        let last = CalendarDate(year: 2199, month: 12, day: 31).noon(zone: .gmt)
        return NavigationStack {
            ScrollView {
                DatePicker(selection: $dayChoice, in: first...last, displayedComponents: .date) { text(.dayLabel) }
                    .datePickerStyle(.graphical)
                    .environment(\.timeZone, .gmt).environment(\.calendar, Calendar(identifier: .gregorian))
                    .accessibilityIdentifier("rental.picker")
                    .frame(maxWidth: 480).padding(.horizontal)
            }
            .navigationTitle(text(.dayLabel))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        choosingDay = false
                    } label: {
                        text(.neverMind)
                    }
                    .accessibilityIdentifier("rental.cancelDay")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if current && session.step == .room {
                            session.draft.day = CalendarDate.civil(dayChoice, zone: .gmt)
                        }
                        choosingDay = false
                    } label: {
                        text(.doneButton)
                    }
                    .accessibilityIdentifier("rental.confirmDay")
                }
            }
        }
    }

    private func partButton(_ part: RentalAreaPart) -> some View {
        let area = session.draft.areas.first { $0.part == part }
        let value = area.map { words.label($0.condition) } ?? words[.leftOpen]
        return Button {
            session.edit(part)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: words.label(part)).font(.headline)
                    Text(verbatim: value).font(.subheadline)
                        .foregroundStyle(area?.condition == .concern ? HomerTheme.warning : HomerTheme.secondaryInk)
                }
                Spacer()
                Image(systemName: "chevron.forward").accessibilityHidden(true)
            }.frame(minHeight: 44).padding(.vertical, 10).contentShape(Rectangle())
        }
        .accessibilityIdentifier("rental.part.\(part.rawValue)")
    }

    @ViewBuilder private var area: some View {
        Text(verbatim: words.title(session.draft.walk)).font(.headline)
        header(.bodyParts)
        VStack(spacing: 4) {
            ForEach(RentalAreaCondition.allKnown, id: \.self) { value in
                let selected = session.finding.condition == value
                Button {
                    writing = false
                    if !session.finding.choose(value) { decision = .replace(value) } else { error = nil }
                } label: {
                    HStack {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle").accessibilityHidden(true)
                        Text(verbatim: words.label(value))
                        Spacer()
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("rental.condition.\(value.rawValue)")
            }
        }
        if session.finding.condition == .concern {
            header(.concernTitle)
            note(.multiSelect)
            VStack(spacing: 8) {
                ForEach(RentalConcern.allKnown, id: \.self) { concern in
                    Toggle(isOn: choice(concern)) { Text(verbatim: words.label(concern)) }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("rental.concern.\(concern.rawValue)")
                }
            }
        }
        if let value = session.finding.condition, value != .absent {
            if value == .concern || value == .blocked {
                let caption: Word =
                    value == .blocked
                    ? .blockLabel : (session.finding.concerns.contains(.other) ? .otherLabel : .freeLabel)
                VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                    text(caption).font(.headline)
                    note(.privacy)
                    TextField("", text: $session.finding.detail, prompt: text(.sample), axis: .vertical)
                        .lineLimit(2...5).textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled().privacySensitive()
                        .focused($writing)
                        .accessibilityLabel(text(caption))
                        .accessibilityIdentifier("rental.detail")
                        .onChange(of: session.finding.detail) { _, _ in error = nil }
                }
            }
            Toggle(isOn: $session.finding.hasPhoto) { text(.photoAsk) }
                .frame(minHeight: 44).accessibilityIdentifier("rental.photo")
            note(.photoHint)
        }
        if session.draft.areas.contains(where: { $0.part == session.finding.part }) {
            Button(role: .destructive) {
                writing = false
                decision = .clear
            } label: {
                text(.areaUndo).frame(minHeight: 44)
            }
            .accessibilityIdentifier("rental.clearArea")
        }
    }
    private func choice(_ value: RentalConcern) -> Binding<Bool> {
        Binding(
            get: { session.finding.concerns.contains(value) },
            set: { on in
                var current = Set(session.finding.concerns)
                if on { current.insert(value) } else { current.remove(value) }
                session.finding.concerns = RentalConcern.allKnown.filter(current.contains)
                error = nil
            })
    }
    @ViewBuilder private func review(_ walk: RentalWalk) -> some View {
        if let selected = session.selected { stamp(selected) } else { note(.notSaved) }
        if let exact = words.report(walk, include: true) {
            Text(verbatim: exact).fixedSize(horizontal: false, vertical: true).privacySensitive().homerSurface()
        }
        header(.privateAnswers)
        note(.privateCaption)
        ForEach(Array(words.answers(walk).enumerated()), id: \.offset) { _, answer in
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: answer.0).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                Text(verbatim: answer.1).font(.headline)
            }.accessibilityElement(children: .combine).privacySensitive()
        }
        if work != nil {
            Button {
                notice = nil
                session.preview()
            } label: {
                Label {
                    text(.viewReport)
                } icon: {
                    Image(systemName: "doc.text")
                }.frame(minHeight: 44)
            }.accessibilityIdentifier("rental.viewReport")
        }
        if let row = session.selected {
            Button {
                notice = nil
                session.another(sameRoom: true)
            } label: {
                text(.repeatRoom).frame(minHeight: 44)
            }
            .accessibilityIdentifier("rental.repeatRoom")
            Button(role: .destructive) {
                decision = .remove(row)
            } label: {
                text(.removeVisit).frame(minHeight: 44)
            }
            .accessibilityIdentifier("rental.removeVisit")
        } else {
            text(work == nil ? .oneTime : .reviewStorage)
        }
    }

    @ViewBuilder private func copy(_ walk: RentalWalk) -> some View {
        text(.onlyThis)
        if walk.areas.contains(where: { $0.detail != nil }) {
            Toggle(isOn: $session.includeDescriptions) { text(.includeText) }
                .frame(minHeight: 44)
                .accessibilityIdentifier("rental.includeText")
        }
        if let exact = session.report(on: work?.board, words: words) {
            Text(verbatim: exact).fixedSize(horizontal: false, vertical: true)
                .privacySensitive().homerSurface().accessibilityIdentifier("rental.copy")
        }
    }
}
