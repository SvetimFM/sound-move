import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

private struct BlankMailList: Transferable {
    let spanish: Bool
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { item in
            try await MailPDF.prepare(spanish: item.spanish)
        }.suggestedFileName("Sound Move.pdf")
    }
}

private struct MailStart: Identifiable {
    let id = UUID()
    let review: MailReview
}

struct MailButton: View {
    var work: MoveWorkspace?
    var spanish = false
    @State private var start: MailStart?

    var body: some View {
        Button {
            start = .init(review: .init(work?.board, spanish: spanish))
        } label: {
            Label(MailWords(spanish: spanish)(.title), systemImage: "envelope").frame(minHeight: 44)
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .accessibilityIdentifier(spanish ? "mail.es" : work == nil ? "mail.en" : "mail.open")
        .openSheet(item: $start) { item in
            MailSheet(work: work, initial: item.review)
        }
    }
}

/// Only a reviewed MailSave travels back to the workspace. Navigation,
/// help and an optional blank handout share the same temporary session.
struct MailSheet: View {
    private typealias Word = MailWords.Phrase
    let work: MoveWorkspace?
    @State private var review: MailReview
    @State private var discarding = false
    @State private var saving = false
    @State private var stale = false
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var keyboard: String?
    @AccessibilityFocusState private var spoken: String?
    private let top = "mail.top"
    private var words: MailWords { review.words }

    init(work: MoveWorkspace?, initial: MailReview) {
        self.work = work
        _review = .init(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                        tools.id(top)
                        if let section = review.help {
                            help(section, proxy)
                        } else {
                            steps(proxy)
                        }
                    }
                    .homerContent()
                    .multilineTextAlignment(.leading)
                }
                .navigationTitle(words(review.title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        if review.help != nil {
                            Button {
                                back(proxy)
                            } label: {
                                Image(systemName: "chevron.backward").frame(minWidth: 44, minHeight: 44)
                            }
                            .accessibilityLabel(words(.back))
                            .accessibilityIdentifier("mail.back")
                        } else {
                            Button(words(.close)) { close() }.accessibilityIdentifier("mail.close")
                        }
                    }
                    if review.help == nil {
                        ToolbarItem(placement: .topBarTrailing) { jumps(proxy) }
                    }
                }
                .homerScreen()
            }
        }
        .interactiveDismissDisabled(review.changed)
        .confirmationDialog(words(.confirmExit), isPresented: $discarding, titleVisibility: .visible) {
            Button(words(.discard), role: .destructive) { dismiss() }.accessibilityIdentifier("mail.discard")
            Button(words(.stayHere), role: .cancel) {}
        }
        .environment(\.locale, Locale(identifier: review.spanish ? "es_US" : "en_US"))
    }

    private func close() {
        if review.changed { discarding = true } else { dismiss() }
    }

    private var tools: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { toolsContent }.fixedSize()
            VStack(alignment: .leading, spacing: 4) { toolsContent }
        }
    }
    @ViewBuilder private var toolsContent: some View {
        Button(words(.switchLanguage)) { review.spanish.toggle() }
            .frame(minHeight: 44)
            .environment(\.locale, Locale(identifier: review.spanish ? "en_US" : "es_US"))
            .focused($keyboard, equals: top)
            .accessibilityFocused($spoken, equals: top)
            .accessibilityIdentifier("mail.language")
        if review.help == nil {
            ShareLink(item: BlankMailList(spanish: review.spanish), preview: SharePreview(words(.paperHeading))) {
                Label(words(.sharePaper), systemImage: "printer").frame(minHeight: 44)
            }.accessibilityIdentifier("mail.paper")
        }
    }

    // At large Dynamic Type sizes the postal choices can be several
    // screens apart. Jumping only moves focus. It never selects an answer.
    private let checkTarget = "mail.checkTarget"
    private func jumps(_ proxy: ScrollViewProxy) -> some View {
        Menu {
            Button(words(.beginning)) { moveFocus(proxy, to: top) }
                .accessibilityIdentifier("mail.to.top")
            ForEach(MailQuestion.allCases.filter { $0.section == review.section }) { question in
                Button(words(question.title)) { moveFocus(proxy, to: question.id) }
                    .accessibilityIdentifier("mail.to." + question.id)
            }
            if review.canMark {
                Button(words(.reviewMark)) { moveFocus(proxy, to: checkTarget) }
                    .accessibilityIdentifier("mail.to.mark")
            }
        } label: {
            Label(words(.jump), systemImage: "list.bullet")
        }
        .accessibilityLabel(words(.jump))
        .accessibilityIdentifier("mail.jump")
    }

    private func moveFocus(_ proxy: ScrollViewProxy, to id: String) {
        spoken = nil
        keyboard = nil
        Task { @MainActor in
            await Task.yield()
            proxy.scrollTo(id, anchor: .top)
            await Task.yield()
            if let question = MailQuestion(rawValue: id), let first = question.answers.first {
                keyboard = question.id + "." + first.rawValue
            } else {
                keyboard = id
            }
            spoken = id
        }
    }
    private func back(_ proxy: ScrollViewProxy) {
        let target = review.help?.id ?? top
        review.showHelp(nil)
        moveFocus(proxy, to: target)
    }
    @ViewBuilder private func steps(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(MailHelp.allCases) { help in
                Button {
                    review.showHelp(help)
                    moveFocus(proxy, to: top)
                } label: {
                    HStack {
                        Text(words(help.title)).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward").accessibilityHidden(true)
                    }.frame(minHeight: 44)
                }
                .focused($keyboard, equals: help.id)
                .accessibilityFocused($spoken, equals: help.id)
                .id(help.id)
                .accessibilityIdentifier("mail." + help.id)
            }
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { tabs(proxy, wide: false) }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 6) { tabs(proxy, wide: true) }
        }
        caption(.privacy)
        caption(review.mode)
        if review.resolving { versions }
        switch review.section {
        case .post: postal
        case .senders: senders
        case .records: records
        }
        if review.canMark { mark(review.section) }
        if review.editable { saveControl }
        if let next = review.section.next {
            Button {
                review.visit(next)
                moveFocus(proxy, to: next.id)
            } label: {
                Label(words(review.section.action), systemImage: "arrow.right").frame(minHeight: 44)
            }.accessibilityIdentifier("mail.next")
        }
        caption(.outside)
        caption(.leaving)
    }

    @ViewBuilder private func tabs(_ proxy: ScrollViewProxy, wide: Bool) -> some View {
        ForEach(MailSection.allCases) { step in
            let active = step == review.section
            let status = words(review.marked.contains(step) ? .reviewed : .openStep)
            Button {
                review.visit(step)
                moveFocus(proxy, to: step.id)
            } label: {
                let layout =
                    wide && !size.isAccessibilitySize
                    ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                    : AnyLayout(VStackLayout(spacing: 3))
                layout {
                    Text(words(step.label)).font(.subheadline.weight(.semibold))
                    if review.reminder?.manual != true { Text(status).font(.caption) }
                }
                .frame(maxWidth: wide ? .infinity : nil, minHeight: 44)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .foregroundStyle(active ? HomerTheme.surface : HomerTheme.ink)
                .background(active ? HomerTheme.ink : HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .focused($keyboard, equals: step.id)
            .accessibilityFocused($spoken, equals: step.id)
            .accessibilityLabel(words(step.label))
            .accessibilityValue(review.reminder?.manual == true ? "" : status)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier("mail.step." + step.id)
            .id(step.id)
        }
    }

    private func heading(_ key: Word) -> some View {
        Text(words(key)).font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
    }
    private func caption(_ key: Word) -> some View {
        Text(words(key)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
    }
    private func advice(_ key: Word) -> some View {
        Text(words(key)).frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(14)
            .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
    }

    private func links(_ keys: [Word]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(keys, id: \.self) { key in
                if let url = key.url {
                    Link(destination: url) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(words(key)).font(.body.weight(.medium))
                                Text(verbatim: url.host() ?? "").font(.subheadline).foregroundStyle(
                                    HomerTheme.secondaryInk)
                            }
                            Image(systemName: "arrow.up.right.square").accessibilityHidden(true)
                        }.frame(minHeight: 44)
                    }
                    .accessibilityHint(words(.openSite))
                    .accessibilityIdentifier("mail.link." + key.rawValue)
                }
            }
        }
    }

    @ViewBuilder private func choose(_ key: MailQuestion) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(words(key.title)).font(.headline).accessibilityAddTraits(.isHeader)
                .accessibilityFocused($spoken, equals: key.id)
                .id(key.id)
            ForEach(key.answers, id: \.self) { answer in
                let active = review.answers[key] == answer
                Divider()
                Button {
                    review.answer(key, active ? nil : answer)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: active ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(active ? HomerTheme.accent : HomerTheme.secondaryInk)
                            .accessibilityHidden(true)
                        Text(words(answer))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .contentShape(Rectangle())
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .focused($keyboard, equals: key.id + "." + answer.rawValue)
                .accessibilityIdentifier("mail." + key.id + "." + answer.rawValue)
                if active, let note = key.advice(answer) {
                    advice(note).accessibilityIdentifier("mail.answer." + key.id)
                }
            }
        }
    }

    @ViewBuilder private var postal: some View {
        heading(.postHeading)
        Text(words(.notice))
        advice(.cost)
        Text(words(.online))
        Text(words(.timing))
        links([.forwardSite])
        heading(.already)
        Text(words(.changed))
        links([.manageSite])
        heading(.choiceLead)
        choose(.household)
        choose(.duration)
        links([.guideRules])
    }
    @ViewBuilder private var senders: some View {
        heading(.direct)
        Text(words(.delivery))
        caption(.temporaryTicks)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(MailWords.senders, id: \.self) { item in
                Divider()
                Toggle(isOn: Binding(get: { review.checked.contains(item) }, set: { review.tick(item, $0) })) {
                    Text(words(item)).fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(ReviewCheckStyle())
                .frame(minHeight: 44)
                .accessibilityIdentifier("mail.sender." + item.rawValue)
            }
        }
        heading(.ask)
        advice(.script)
    }
    @ViewBuilder private var records: some View {
        heading(.localHeading)
        Text(words(.agencyHint))
        choose(.licensing)
        if !review.stateLinks.isEmpty {
            Text(words(.vehicles))
            links(review.stateLinks)
        }
        heading(.local)
        Text(words(.voteInfo))
        links([.countyVote])
        Text(words(.taxInfo))
        links([.countyTax])
    }

    @ViewBuilder private func help(_ kind: MailHelp, _ proxy: ScrollViewProxy) -> some View {
        caption(.leaving)
        caption(.outside)
        switch kind {
        case .concern:
            heading(.suspect)
            Text(words(.independent))
            advice(.dispute)
            links([.manageSite])
            Text(words(.uncertain))
            links([.postContact])
            heading(.suspectBill)
            Text(words(.issuer))
            links([.chargeHelp])
            Text(words(.report))
            links([.inspectors, .postalWarning])
        case .safety:
            heading(.safeHeading)
            Text(words(.safeIntro))
            advice(.safePhone)
            links([.acpSite])
            heading(.usingAcp)
            Text(words(.protect))
            Text(words(.safeForward))
            links([.acpMove, .acpGuide])
        }
        Button(words(.back)) { back(proxy) }
            .buttonStyle(HomerPrimaryButtonStyle())
            .accessibilityIdentifier("mail.backEnd")
    }

    @ViewBuilder private var versions: some View {
        if let reminder = review.reminder {
            Text(words(.competing)).foregroundStyle(HomerTheme.warning)
            ForEach(Array(reminder.versions.enumerated()), id: \.element.id) { index, version in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(words(.version)) \(index+1)").font(.headline)
                    Text(review.description(version))
                }.accessibilityElement(children: .combine)
            }
        }
    }

    private func mark(_ step: MailSection) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { review.marked.contains(step) }, set: { review.mark(step, $0) })) {
                Text(words(step.check)).font(.headline).fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(ReviewCheckStyle())
            .frame(minHeight: 44)
            .focused($keyboard, equals: checkTarget)
            .accessibilityFocused($spoken, equals: checkTarget)
            .id(checkTarget)
            .accessibilityIdentifier("mail.mark." + step.id)
            caption(.unsent)
            if review.resolving && review.marked.isEmpty {
                Toggle(
                    words(.acceptEmpty),
                    isOn: Binding(get: { review.keepEmpty }, set: { review.resolveWithNoSteps($0) })
                )
                .toggleStyle(ReviewCheckStyle())
                .accessibilityIdentifier("mail.clearAll")
            }
        }
        .padding(14)
        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
    }
    private var saveControl: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(review.progress).font(.subheadline.weight(.semibold).monospacedDigit())
            if let failure { Text(failure).foregroundStyle(HomerTheme.warning) }
            Button(words(review.saveLabel)) { save() }
                .buttonStyle(HomerPrimaryButtonStyle())
                .disabled(!review.canSave || saving || stale)
                .accessibilityHint(words(.savedOnly))
                .accessibilityIdentifier("mail.save")
        }
    }

    private func save() {
        guard let work, !saving, !stale, review.canSave else { return }
        saving = true
        do {
            guard work.app.household?.id == work.board.move.householdId else { throw MailError.stale }
            try work.save(.mailReview(review.request()))
            dismiss()
        } catch {
            let issue = error as? MailError
            failure = issue?.message(spanish: review.spanish) ?? words(.retry)
            stale = issue != nil
            saving = false
            try? work.refresh()
        }
    }
}
