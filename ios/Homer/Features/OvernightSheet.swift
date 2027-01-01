import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

private struct BlankOvernightList: Transferable {
    let spanish: Bool
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { item in
            try await OvernightPDF.prepare(spanish: item.spanish)
        }.suggestedFileName("Sound Move.pdf")
    }
}

private struct OvernightStart: Identifiable {
    let id = UUID()
    let review: OvernightReview
}

struct OvernightButton: View {
    var work: MoveWorkspace?
    var step: OvernightStep?
    var spanish = false
    @State private var start: OvernightStart?

    var body: some View {
        let words = OvernightWords(spanish: spanish)
        Button {
            start = OvernightStart(review: .init(in: work?.board, step: step, spanish: spanish))
        } label: {
            Label(words(.entry), systemImage: "bag").frame(minHeight: 44)
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .accessibilityIdentifier("overnight." + (spanish ? "es" : step?.id ?? "open"))
        .openSheet(item: $start) { request in
            OvernightSheet(work: work, initial: request.review)
        }
    }
}

/// The sheet owns every temporary answer. Opening the urgent guide leaves
/// the session in place. Neither the paper renderer nor a save request
/// receives the switches or a list of checked rooms.
struct OvernightSheet: View {
    private typealias Word = OvernightWords.Phrase
    private typealias Field = OvernightReview.Focus
    let work: MoveWorkspace?
    @State private var review: OvernightReview
    @State private var trouble = false
    @State private var failure: OvernightError?
    @State private var saving = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var spoken: Field?
    @FocusState private var keyboard: Field?
    private var words: OvernightWords { review.words }
    private let top = "overnight.top"

    init(work: MoveWorkspace?, initial: OvernightReview) {
        self.work = work
        _review = .init(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.medium) {
                        tools.id(top)
                        navigation(proxy)
                        Text(words(review.privacy)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        if review.step != .leave { dates }
                        heading(proxy)
                        if review.step == .leave { transport }
                        questions(review.step.prompts)
                        if review.step == .leave && !review.rooms.isEmpty { rooms(proxy) }
                        if !review.counts.isEmpty { cargo }
                        if review.step == .bag && review.canSave { saveButton }
                        if review.step != .night { continueButton(proxy) }
                    }
                    .homerContent()
                    .multilineTextAlignment(.leading)
                }
            }
            .navigationTitle(words(.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(words(.close)) { dismiss() }.accessibilityIdentifier("overnight.close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        trouble = true
                    } label: {
                        Image(systemName: "lifepreserver").frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(words(.urgent))
                    .accessibilityIdentifier("overnight.help")
                }
            }
            .openCover(isPresented: $trouble) {
                PublicHelpSheet(spanish: review.spanish, editing: true)
            }
            .homerScreen()
        }
        .environment(\.locale, Locale(identifier: review.spanish ? "es_US" : "en_US"))
    }

    private var tools: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { actions }.fixedSize()
            VStack(alignment: .leading, spacing: 4) { actions }
        }
    }

    @ViewBuilder private var actions: some View {
        Button(words(.lang)) { review.spanish.toggle() }
            .frame(minHeight: 44)
            .environment(\.locale, Locale(identifier: review.spanish ? "en_US" : "es_US"))
            .accessibilityIdentifier("overnight.language")
        ShareLink(item: BlankOvernightList(spanish: review.spanish), preview: SharePreview(words(.blank))) {
            Label(words(.print), systemImage: "printer").frame(minHeight: 44)
        }.accessibilityIdentifier("overnight.paper")
    }

    private func navigation(_ proxy: ScrollViewProxy) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { tabs(proxy, wide: false) }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 6) { tabs(proxy, wide: true) }
        }
    }
    @ViewBuilder private func tabs(_ proxy: ScrollViewProxy, wide: Bool) -> some View {
        ForEach(OvernightStep.allCases) { group in
            let active = review.step == group
            Button {
                switchTo(group, proxy)
            } label: {
                let layout =
                    wide && !typeSize.isAccessibilitySize
                    ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
                    : AnyLayout(VStackLayout(spacing: 2))
                layout {
                    Text(words(group.title)).font(.subheadline.weight(.semibold))
                    Text(progress(group)).font(.caption.monospacedDigit())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: 50)
                .foregroundStyle(active ? HomerTheme.surface : HomerTheme.ink)
                .background(active ? HomerTheme.ink : HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(words(group.title))
            .accessibilityValue(progress(group))
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier("overnight.section." + group.id)
        }
    }

    private func progress(_ group: OvernightStep) -> String {
        let status = review.progress(group)
        return "\(status.done) \(words(.count)) \(status.total)"
    }
    private func switchTo(_ step: OvernightStep, _ proxy: ScrollViewProxy) {
        review.step = step
        keyboard = nil
        spoken = nil
        proxy.scrollTo(top, anchor: .top)
    }

    private var dates: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(review.gap.heading(words))
                .font(HomerTheme.heading)
                .foregroundStyle(review.gap.title == .checkDays ? HomerTheme.warning : HomerTheme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("overnight.wait")
            if let first = review.gap.first, let last = review.gap.last {
                Text(first == last ? first.description : "\(first.description) – \(last.description)")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            Text(words(review.gap.detail)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .homerSurface()
    }

    private func heading(_ proxy: ScrollViewProxy) -> some View {
        let status = review.progress(review.step)
        return VStack(alignment: .leading, spacing: 4) {
            HomerSectionHeading(title: words(review.step.title), detail: words(review.step.intro))
            if status.done < status.total {
                Button(words(.jump)) {
                    if let key = review.firstUnchecked() { focus(key, proxy) }
                }.frame(minHeight: 44).accessibilityIdentifier("overnight.first")
            } else {
                Label(words(.done), systemImage: "checkmark.circle").font(.subheadline).frame(minHeight: 44)
            }
        }
    }

    private func focus(_ key: Field, _ proxy: ScrollViewProxy) {
        Task { @MainActor in
            await Task.yield()
            proxy.scrollTo(key, anchor: .center)
            await Task.yield()
            keyboard = key
            spoken = key
        }
    }

    @ViewBuilder private var transport: some View {
        if review.canChooseMethod {
            Picker(words(.methodLabel), selection: Binding(get: { review.method }, set: { review.choose($0) })) {
                ForEach(OvernightMethod.allCases) { option in Text(words(option.title)).tag(option) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("overnight.method")
        }
        questions(review.method.prompts)
        if let guide = review.guidance {
            Text(words(guide)).font(.subheadline)
            if !review.sources.isEmpty {
                Text(words(.route)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                DisclosureGroup(words(.about)) {
                    ForEach(review.sources, id: \.self) { key in
                        if let url = key.url {
                            Link(destination: url) {
                                Label(words(key), systemImage: "arrow.up.right.square")
                                    .frame(minHeight: 44)
                            }.accessibilityHint(words(.opens))
                        }
                    }
                }.frame(minHeight: 44)
            }
        }
    }

    private func questions(_ list: [Word]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(list, id: \.self) { key in
                Divider()
                row(.question(key), text: words(key), id: key.rawValue)
            }
        }
    }

    private func row(_ key: Field, text: String, id: String) -> some View {
        Toggle(isOn: Binding(get: { review.checked(key) }, set: { review.set(key, checked: $0) })) {
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(ReviewCheckStyle())
        .frame(minHeight: 44)
        .focused($keyboard, equals: key)
        .accessibilityFocused($spoken, equals: key)
        .accessibilityIdentifier("overnight.check." + id)
        .id(key)
    }

    private func rooms(_ proxy: ScrollViewProxy) -> some View {
        let rows = review.visibleRooms
        return VStack(alignment: .leading, spacing: 6) {
            HomerSectionHeading(title: words(.rooms), detail: words(.roomsHint))
            if review.pageCount > 1 {
                Text("\(words(.pages)) · \(rows.startIndex+1)–\(rows.endIndex) \(words(.count)) \(review.rooms.count)")
                    .font(.subheadline).monospacedDigit()
            }
            ForEach(rows.indices, id: \.self) { index in
                let room = rows[index]
                Divider()
                row(.room(room.id), text: "\(index+1). \(room.name)", id: "room.\(index)")
            }
            if review.page > 0 {
                Button(words(.previous)) { changePage(review.page - 1, proxy) }
                    .frame(minHeight: 44).accessibilityIdentifier("overnight.previous")
            }
            if review.page + 1 < review.pageCount {
                Button(words(.next)) { changePage(review.page + 1, proxy) }
                    .frame(minHeight: 44).accessibilityIdentifier("overnight.next")
            }
        }
    }
    private func changePage(_ page: Int, _ proxy: ScrollViewProxy) {
        review.turn(page)
        if let first = review.visibleRooms.first { focus(.room(first.id), proxy) }
    }

    private var cargo: some View {
        VStack(alignment: .leading, spacing: 8) {
            HomerSectionHeading(title: words(.truck))
            ForEach(review.counts, id: \.0) { key, count in
                HStack(alignment: .firstTextBaseline) {
                    Text(words(key))
                    Spacer(minLength: 8)
                    Text(String(count)).monospacedDigit().bold()
                }.accessibilityElement(children: .combine)
            }
            Text(words(.truckNote)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }.homerSurface()
    }

    private var saveButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(words(.separate)).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if let failure {
                Text(failure.message(spanish: review.spanish))
                    .foregroundStyle(HomerTheme.danger)
                    .accessibilityIdentifier("overnight.failure")
            }
            Button(words(.save)) { save() }
                .buttonStyle(HomerPrimaryButtonStyle())
                .disabled(!review.ready || saving || failure == .stale)
                .accessibilityHint(words(review.ready ? .separate : .needs))
                .accessibilityIdentifier("overnight.save")
        }
    }
    private func save() {
        guard let work, !saving, review.ready else { return }
        do {
            saving = true
            let request = try review.request()
            guard request.household == work.app.household?.id && request.move == work.board.move.id else {
                throw OvernightError.stale
            }
            try work.save(.bagReady(request))
            dismiss()
        } catch {
            saving = false
            failure = (error as? OvernightError) ?? .stale
            try? work.refresh()
        }
    }

    private func continueButton(_ proxy: ScrollViewProxy) -> some View {
        let next: OvernightStep = review.step == .bag ? .leave : .night
        return Button {
            switchTo(next, proxy)
        } label: {
            Label(words(next.title), systemImage: "arrow.right").frame(minHeight: 44)
        }.accessibilityIdentifier("overnight.continue")
    }
}

struct ReviewCheckStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(configuration.isOn ? HomerTheme.accent : HomerTheme.secondaryInk)
                    .accessibilityHidden(true)
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}
