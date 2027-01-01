import HomerContracts
import HomerData
import HomerDomain
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The one way into a mover check. With the app's records open it starts
/// Homer's check, which also offers the by-hand comparison. Without them (the
/// household can't open, or storage is full) the by-hand one still works.
struct MoverCheckDoor: View {
    @Environment(AppEnvironment.self) private var app: AppEnvironment?
    let spanish: Bool

    var body: some View {
        if app != nil { MoverCheckView(spanish: spanish) } else { QuickMoverView(spanish: spanish) }
    }
}

/// "Have Homer check this mover." Choose the paper, see what leaves the
/// phone, watch the real steps, read the receipt.
struct MoverCheckView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var session = MoverCheckSession()
    @State private var spanish: Bool
    @State private var text = ""
    @State private var number = ""
    @State private var gullible = false
    @State private var choosingPDF = false
    @State private var choosingPhoto = false
    @State private var picture: PhotosPickerItem?
    @State private var byHand = false
    @State private var opened = false
    private enum Field { case text, number }
    @FocusState private var typing: Field?
    @AccessibilityFocusState private var reading: Bool
    private let document: DocumentProjection?

    init(spanish: Bool, document: DocumentProjection? = nil) {
        _spanish = State(initialValue: spanish)
        self.document = document
    }

    private var words: MoverCheckWords { .init(spanish: spanish) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: HomerTheme.Space.section) { content }
                        .homerContent()
                }
                .id(session.stage.name)
                .scrollDismissesKeyboard(.interactively)
                .homerScreen()
                #if DEBUG
                .task(id: session.stage.name) { await MoverCheckDemo.scroll(scroll, stage: session.stage.name) }
                #endif
            }
            .safeAreaInset(edge: .top, spacing: 0) { practiceBanner }
            .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
            .navigationTitle(Text(verbatim: "Sound Move"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { bar }
        }
        .environment(\.locale, Locale(identifier: spanish ? "es_US" : "en_US"))
        .fileImporter(isPresented: $choosingPDF, allowedContentTypes: [.pdf]) { result in
            guard case .success(let url) = result else { return }
            session.read { try MoverCheckRequest(await MoverPaperReader.pdf(DocumentInbox.readSelection(url)), source: .pdf) }
        }
        .photosPicker(isPresented: $choosingPhoto, selection: $picture, matching: .images, preferredItemEncoding: .compatible)
        .onChange(of: picture) { _, item in
            guard let item else { return }
            picture = nil
            session.read {
                guard let bytes = try await item.loadTransferable(type: Data.self) else { throw MoverCheckProblem.unreadable }
                return try MoverCheckRequest(await MoverPaperReader.photo(bytes), source: .photo)
            }
        }
        .openSheet(isPresented: $byHand) { QuickMoverView(spanish: spanish) }
        .onChange(of: session.stage.name) { _, _ in reading = true }
        .task {
            guard !opened else { return }
            opened = true
            #if DEBUG
            if let demo = MoverCheckDemo.current, document == nil { return demo.open(session, app, spanish: spanish) }
            #endif
            if document != nil { openSaved() }
        }
        .onDisappear { if !byHand { session.show(.start) } }
    }

    private func openSaved() {
        guard let document else { return }
        do { session.read(try app.moverPaper(document)) } catch { session.show(.problem(MoverCheckProblem(error) ?? .unreadable, nil)) }
    }

    // MARK: - Frame

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button { dismiss() } label: { Image(systemName: "xmark") }
                .accessibilityLabel(Text(verbatim: words[.close])).accessibilityIdentifier("mover.close")
        }
        if canGoBack {
            ToolbarItem(placement: .topBarLeading) {
                Button { goBack() } label: { Image(systemName: "chevron.backward") }
                    .accessibilityLabel(Text(verbatim: words[.back])).accessibilityIdentifier("mover.back")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { spanish.toggle() } label: { Text(verbatim: spanish ? "English" : "Español") }
                .accessibilityIdentifier("mover.language")
        }
    }

    private var canGoBack: Bool {
        switch session.stage {
        case .paste, .number, .ready: true
        default: false
        }
    }

    private func goBack() {
        typing = nil
        session.show(.start)
    }

    private var practice: Bool {
        switch session.stage {
        case .running(let request, _), .receipt(let request, _): request.practice
        case .problem(_, let request): request?.practice == true
        default: false
        }
    }

    /// Stays on screen for as long as the mover is made up.
    @ViewBuilder private var practiceBanner: some View {
        if practice {
            Label { Text(verbatim: words[.practiceNotice]) } icon: { Image(systemName: "theatermasks") }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(HomerTheme.warning)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                // It stays on screen, so it can't grow until it covers the receipt.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .background(HomerTheme.canvas)
                .overlay(alignment: .bottom) { Rectangle().fill(HomerTheme.separator).frame(height: 0.5) }
                .accessibilityIdentifier("mover.practice-label")
        }
    }

    /// The way on stays above the keyboard while somebody types or pastes.
    @ViewBuilder private var actionBar: some View {
        switch session.stage {
        case .paste:
            pinned(spanish ? "Continuar" : "Continue", "mover.continue", empty: text.allSatisfy(\.isWhitespace)) { useText() }
        case .number(let base):
            pinned(words[.check], "mover.check", empty: number.allSatisfy(\.isWhitespace)) { checkNumber(base) }
        default: EmptyView()
        }
    }

    private func pinned(_ label: String, _ id: String, empty: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Button(action: action) { Text(verbatim: label) }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier(id).disabled(empty)
            if typing != nil {
                Button { typing = nil } label: {
                    Image(systemName: "keyboard.chevron.compact.down").font(.title3).frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(Text(verbatim: spanish ? "Ocultar teclado" : "Hide keyboard"))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: HomerTheme.contentWidth).padding(.horizontal, HomerTheme.Space.inset).padding(.vertical, 10)
            .frame(maxWidth: .infinity).background(HomerTheme.canvas)
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text).font(HomerTheme.display).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader).accessibilityFocused($reading)
    }

    @ViewBuilder private var content: some View {
        switch session.stage {
        case .start: start
        case .paste: paste
        case .number(let base): numberEntry(base)
        case .reading: readingPaper
        case .ready(let request): ready(request)
        case .running(let request, let since): running(request, since)
        case .receipt(let request, let reply):
            MoverReceiptView(
                receipt: MoverReceipt(reply, for: request, spanish: spanish), request: request, words: words,
                approve: { cents in if let next = request.approving(cents: cents) { session.check(next, with: app) } },
                addNumber: { number = ""; session.show(.number(adding: request)) },
                another: { startOver() })
            .accessibilityFocused($reading)
        case .problem(let problem, let request): stuck(problem, request)
        }
    }

    // MARK: - Start

    @ViewBuilder private var start: some View {
        VStack(alignment: .leading, spacing: 10) {
            title(words[.title])
            Text(verbatim: words[.intro]).foregroundStyle(HomerTheme.secondaryInk)
        }
        if app.onlineSettings?.paused == true { pausedNote }
        VStack(alignment: .leading, spacing: 4) {
            HomerSectionHeading(title: words[.givePaper]).padding(.bottom, 6)
            row(.paste, .pasteDetail, "text.alignleft", "mover.paste") { session.show(.paste) }
            Divider()
            row(.pdf, .pdfDetail, "doc.text", "mover.pdf") { choosingPDF = true }
            Divider()
            row(.photo, .photoDetail, "photo.badge.magnifyingglass", "mover.photo") { choosingPhoto = true }
            Divider()
            row(.number, .numberDetail, "number", "mover.number") { number = ""; session.show(.number(adding: nil)) }
        }
        .homerSurface()
        practiceCard
        Button { byHand = true } label: { rowLabel(.byHand, .byHandDetail, "checklist") }
            .buttonStyle(.plain).accessibilityIdentifier("mover.by-hand")
    }

    private var practiceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label { Text(verbatim: words[.practiceNotice].uppercased()).tracking(1.2) } icon: { Image(systemName: "theatermasks") }
                .font(.caption.weight(.semibold)).foregroundStyle(HomerTheme.warning)
            HomerSectionHeading(title: words[.practiceTitle], detail: words[.practiceDetail])
            VStack(spacing: 0) {
                row(.hostile, .hostileDetail, "bolt.trianglebadge.exclamationmark", "mover.practice.hostile") { rehearse(.hostile) }
                Divider()
                row(.honest, .honestDetail, "doc.plaintext", "mover.practice.honest") { rehearse(.honest) }
            }
            Divider()
            Toggle(isOn: $gullible) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: words[.gullible]).font(.subheadline.weight(.semibold))
                    Text(verbatim: words[.gullibleDetail]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("mover.gullible")
        }
        .padding(HomerTheme.Space.inset)
        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: HomerTheme.cornerRadius))
    }

    private func rehearse(_ paper: PracticePaper) {
        let chosen: PracticePaper = paper == .hostile && spanish ? .hostileSpanish : paper
        guard let request = try? MoverCheckRequest(practice: chosen, gullible: gullible) else { return }
        session.check(request, with: app)
    }

    private func row(_ name: MoverCheckWords.Phrase, _ detail: MoverCheckWords.Phrase, _ icon: String, _ id: String,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) { rowLabel(name, detail, icon) }.buttonStyle(.plain).accessibilityIdentifier(id)
    }

    private func rowLabel(_ name: MoverCheckWords.Phrase, _ detail: MoverCheckWords.Phrase, _ icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(HomerTheme.accent).frame(minWidth: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: words[name]).font(.headline)
                Text(verbatim: words[detail]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                .foregroundStyle(HomerTheme.secondaryInk).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 10).frame(minHeight: 56).contentShape(Rectangle())
    }

    private var pausedNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label { Text(verbatim: words[.paused]) } icon: { Image(systemName: MoverCheckProblem.paused.symbol) }.font(.headline)
            Text(verbatim: words[.pausedDetail]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            OnlineToolsLink()
        }.homerSurface()
    }

    // MARK: - Giving Homer the paper

    @ViewBuilder private var paste: some View {
        VStack(alignment: .leading, spacing: 10) {
            title(words[.paste])
            Text(verbatim: words[.pasteHint]).foregroundStyle(HomerTheme.secondaryInk)
        }
        TextEditor(text: $text)
            .focused($typing, equals: .text)
            .frame(minHeight: 200)
            .padding(10)
            .scrollContentBackground(.hidden)
            .background(HomerTheme.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(HomerTheme.secondaryInk.opacity(0.5)) }
            .accessibilityLabel(Text(verbatim: words[.pasteField])).accessibilityIdentifier("mover.text")
            .onAppear { if text.isEmpty { typing = .text } }
        numberField(words[.optionalNumber])
    }

    private func useText() {
        typing = nil
        do { session.show(.ready(try MoverCheckRequest(pasted: text, usdot: number))) }
        catch { session.show(.problem(MoverCheckProblem(error) ?? .empty, nil)) }
    }

    private func numberField(_ label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: label).font(.headline)
            TextField(text: $number) { Text(verbatim: "USDOT") }
                .focused($typing, equals: .number).keyboard(.numbersAndPunctuation).autocorrectionDisabled()
                .padding(14).frame(minHeight: 52)
                .background(HomerTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(HomerTheme.secondaryInk.opacity(0.5)) }
                .accessibilityLabel(Text(verbatim: label)).accessibilityIdentifier("mover.usdot")
        }
    }

    @ViewBuilder private func numberEntry(_ base: MoverCheckRequest?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            title(words[.number])
            Text(verbatim: words[.numberHint]).foregroundStyle(HomerTheme.secondaryInk)
        }
        numberField(words[.numberField]).onAppear { typing = .number }
        Text(verbatim: words[.numberSent]).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }

    private func checkNumber(_ base: MoverCheckRequest?) {
        typing = nil
        do { session.check(try base?.adding(usdot: number) ?? MoverCheckRequest(number: number), with: app) }
        catch { session.show(.problem(MoverCheckProblem(error) ?? .badNumber, nil)) }
    }

    private var readingPaper: some View {
        VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
            title(words[.reading])
            ProgressView().controlSize(.large)
        }
    }

    // MARK: - What leaves the phone

    @ViewBuilder private func ready(_ request: MoverCheckRequest) -> some View {
        title(words[.readyTitle])
        VStack(alignment: .leading, spacing: 14) {
            done(words[.readHere], words.pages(request.paper.pageCount) + " · " + words.lines(request.lineCount))
            done(words[.tookOut], words.withheld(request.withheldLines))
        }
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: words[.whatIsSent])
            Text(verbatim: OnlineDisclosure.moverCheck.message(practice: false, spanish: spanish)).font(.subheadline)
            Divider()
            DisclosureGroup {
                PaperText(request: request, highlight: nil, words: words).padding(.top, 10)
            } label: {
                Text(verbatim: words[.showSent]).font(.headline).frame(minHeight: 44)
            }.accessibilityIdentifier("mover.sent")
        }.homerSurface()
        Button { session.check(request, with: app) } label: { Text(verbatim: words[.check]) }
            .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("mover.check")
    }

    private func done(_ name: String, _ detail: String) -> some View {
        stepRow(name, detail) { Image(systemName: "checkmark.circle.fill").foregroundStyle(HomerTheme.accent) }
    }

    private func stepRow(_ name: String, _ detail: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            mark().font(.title3).frame(minWidth: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: name).font(.headline)
                Text(verbatim: detail).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }.fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }

    // MARK: - Running

    /// Two things this phone has really finished and one it is waiting for.
    /// The service answers once, so there is no percentage to show.
    @ViewBuilder private func running(_ request: MoverCheckRequest, _ since: Date) -> some View {
        title(words[.working])
        VStack(alignment: .leading, spacing: HomerTheme.Space.inset) {
            if !request.numberOnly {
                done(words[.readHere], words.pages(request.paper.pageCount) + " · " + words.lines(request.lineCount))
                done(words[.tookOut], words.withheld(request.withheldLines))
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                ProgressView().frame(minWidth: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: words[request.numberOnly ? .lookingUp : .sending]).font(.headline)
                    Text(verbatim: words[.sendingDetail]).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    Text(since, style: .timer).font(.subheadline.monospacedDigit()).foregroundStyle(HomerTheme.secondaryInk)
                        .accessibilityHidden(true)
                }.fixedSize(horizontal: false, vertical: true)
            }.accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .homerSurface()
        Button { session.show(request.practice || request.numberOnly ? .start : .ready(request)) } label: {
            Text(verbatim: words[.stop]).frame(minWidth: 88, minHeight: 44)
        }
        .buttonStyle(.bordered).accessibilityIdentifier("mover.stop")
    }

    // MARK: - No dead ends

    @ViewBuilder private func stuck(_ problem: MoverCheckProblem, _ request: MoverCheckRequest?) -> some View {
        HomerEmptyState(icon: problem.symbol, title: words[problem.title], detail: words[problem.detail]) {
            VStack(alignment: .leading, spacing: 14) {
                if problem.canRetry, let request {
                    Button { session.check(request, with: app) } label: { Text(verbatim: words[.tryAgain]) }
                        .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("mover.retry")
                }
                if problem == .paused { OnlineToolsLink() }
                Button { byHand = true } label: { Text(verbatim: words[.byHand]).frame(minHeight: 44) }
                    .accessibilityIdentifier("mover.by-hand")
                Button { startOver() } label: { Text(verbatim: words[.startOver]).frame(minHeight: 44) }
                    .accessibilityIdentifier("mover.start-over")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityFocused($reading)
        .accessibilityIdentifier("mover.problem")
    }

    /// Keeps what somebody typed until they leave, so a mistake is quick to fix.
    private func startOver() { session.show(.start) }
}
