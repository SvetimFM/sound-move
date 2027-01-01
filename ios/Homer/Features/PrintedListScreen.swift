import CoreTransferable
import HomerData
import HomerDomain
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

private struct PickedPaper: Transferable {
    let page: PrintedPage
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            Self(page: try await PrintedPage.fromPicker(received.file))
        }
    }
}

/// One temporary page attached to one editor. Only reviewed text returns
/// to that editor. The photo cannot become a document or verified quote.
struct PrintedListScreen: View {
    let work: MoveWorkspace
    let session: PrintedListSession
    let use: (String) -> Void
    let offerTarget: (() -> OfferScopeDraft?)?

    init(work: MoveWorkspace, session: PrintedListSession,
         offerTarget: (() -> OfferScopeDraft?)? = nil, use: @escaping (String) -> Void) {
        self.work = work
        self.session = session
        self.offerTarget = offerTarget
        self.use = use
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var picked: PhotosPickerItem?
    @State private var camera: Ticket?
    @State private var job: Task<Void, Never>?
    @State private var correction: Correction?
    @State private var writing: PrintedListSession.Draft?
    @State private var discard: Discard?
    @State private var check: PrintedListSession.OfferCheck?
    @State private var problem: String?
    @AccessibilityFocusState private var totals: Bool
    #if DEBUG && HOMER_REHEARSAL && targetEnvironment(simulator)
    @State private var practiceTurns = 0
    #endif

    private struct Ticket: Identifiable {
        let id: UUID
        let scanner: Bool
    }
    private enum Discard: String, Identifiable {
        case another, close
        var id: String { rawValue }
    }

    private var current: Bool {
        session.isOffer == (offerTarget != nil) && session.current(work.board, owner: work.app.household?.id)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                Form {
                    if current {
                        if let notice = session.notice {
                            Label(notice.localizedDescription, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(HomerTheme.danger)
                        }
                        switch session.phase {
                        case .empty: start
                        case .loading: waiting("Opening the page…")
                        case .preview: preview
                        case .reading: waiting("Reading on this device…")
                        case .turning: waiting("Turning the page…")
                        case .choosing:
                            if let list = session.review {
                                selection(list) {
                                    scroll.scrollTo("decision", anchor: .bottom)
                                    totals = true
                                }
                            }
                        case .closed: EmptyView()
                        }
                    } else if session.phase != .closed {
                        Text(PrintedListIssue.changed.localizedDescription)
                    }
                }
                .scrollContentBackground(.hidden).homerScreen()
                .opacity(phase == .active ? 1 : 0)
                .accessibilityHidden(phase != .active)
                .navigationTitle(session.isOffer ? "Counts on this offer" : "Paper inventory").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { request(.close) }.accessibilityIdentifier("paper.close")
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .openCover(item: $camera) { ticket in
            if ticket.scanner {
                DocumentCameraSheet { result in
                    guard camera?.id == ticket.id else { return }
                    camera = nil
                    guard current, phase != .background else { close(); return }
                    switch result {
                    case .cancelled: _ = session.cancelLoading(ticket.id)
                    case .failed(let issue): report(issue, token: ticket.id)
                    case .scanned(let batch): open(batch, for: ticket.id)
                    }
                }
            } else {
                CameraCaptureView { bytes in
                    guard camera?.id == ticket.id else { return }
                    camera = nil
                    guard current, phase != .background else { close(); return }
                    if let bytes { open(bytes, for: ticket.id) } else { _ = session.cancelLoading(ticket.id) }
                }.ignoresSafeArea()
            }
        }
        .openSheet(item: $writing) { ticket in
            if current, session.page?.id == ticket.source {
                ManualPaperLine(ticket: ticket, session: session)
            }
        }
        .onChange(of: writing?.id) { old, next in
            if let old, next == nil { session.cancelWriting(old) }
        }
        .onChange(of: current) { _, matches in
            if !matches, session.phase != .closed { close() }
        }
        .openSheet(item: $correction) { edit in
            if current, session.review?.page == edit.page {
                CorrectLine(edit: edit, session: session)
            }
        }
        .onChange(of: picked) { _, choice in
            guard let choice else { return }
            picked = nil
            guard current, phase != .background, let token = session.begin() else { return }
            job = Task {
                do {
                    guard let value = try await choice.loadTransferable(type: PickedPaper.self)
                    else { throw PrintedListIssue.image }
                    session.receive(.success(value.page), for: token)
                } catch {
                    session.receive(.failure((error as? PrintedListIssue) ?? .image), for: token)
                }
            }
        }
        .onChange(of: phase) { _, next in
            if next == .background { close() }
        }
        .onChange(of: session.phase) { _, step in
            if step == .closed { job?.cancel() }
        }
        .alert(item: $discard) { action in
            Alert(
                title: Text("Discard the checked lines?"),
                message: Text("Your earlier list will stay as it was."),
                primaryButton: .destructive(Text("Discard lines")) { perform(action) },
                secondaryButton: .cancel(Text("Keep checking")))
        }
        .alert(
            "Are these quantities included?",
            isPresented: Binding(get: { check != nil }, set: { if !$0 { check = nil } }), presenting: check
        ) { value in
            Button("Use in offer text") { transfer(check: value) }
            Button("Keep checking", role: .cancel) { session.cancelOfferCheck(value) }
        } message: { value in
            let counts = "\(value.lines) \(value.lines == 1 ? "line" : "lines") · \(value.pieces) \(value.pieces == 1 ? "piece" : "pieces")"
            Text("\(counts)\n\nCheck this offer for row numbers, prices, exclusions and optional items. Only carry over quantities included in this version.")
        }
        .alert("Couldn’t use this page", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("OK") {
                problem = nil
                if session.phase == .closed { dismiss() }
            }
        } message: { Text($0) }
    }

    @ViewBuilder private var start: some View {
        Section {
            HomerSectionHeading(
                title: session.isOffer ? "One offer at a time" : "One room at a time",
                detail: session.isOffer
                    ? "Frame the item names and quantities together, up to 48 lines. Keep names of people, addresses and codes out of the picture."
                    : "Photograph one printed column, up to 48 lines. Put the count first. Keep names, addresses and codes out of the picture.")
            if session.isOffer {
                Text("Use this version of the offer. For a table, choose Type from this page. You’ll enter the quantity for each item. A leading number could be a row number.")
            } else {
                Text("2 Chairs\n4 Platos\n3 Lamps")
                    .font(.body.monospacedDigit()).accessibilityLabel("Example. 2 Chairs, 4 Platos, 3 Lamps.")
            }
        }
        Section {
            #if HOMER_REHEARSAL
            #if DEBUG && targetEnvironment(simulator)
            if practice {
                Text("Practice page only. No camera, library or text recognition.")
                Button("Use practice page") { sample() }
                    .frame(minHeight: 44).accessibilityIdentifier("paper.sample")
            } else {
                Text("The camera and photo picker are off during rehearsal.")
            }
            #else
            Text("The camera and photo picker are off during rehearsal.")
            #endif
            #else
            if DocumentCameraSheet.supported {
                Button {
                    if let token = session.begin() { camera = Ticket(id: token, scanner: true) }
                } label: {
                    Label("Scan one page", systemImage: "doc.viewfinder").frame(minHeight: 44)
                }.accessibilityIdentifier("paper.scan")
            }
            Button {
                if let token = session.begin() { camera = Ticket(id: token, scanner: false) }
            } label: {
                Label("Photograph the list", systemImage: "camera").frame(minHeight: 44)
            }.accessibilityIdentifier("paper.camera")
            PhotosPicker(selection: $picked, matching: .images, preferredItemEncoding: .compatible) {
                Label("Choose a photo", systemImage: "photo").frame(minHeight: 44)
            }.accessibilityIdentifier("paper.photo")
            #endif
        } footer: {
            Text("Homer reads on this device and keeps no copy of the photo. Photos may need to download it from iCloud. Leaving the app clears this page.")
        }
        Section {
            if session.isOffer {
                Text("Leave out prices, exclusions, optional services and unclear counts. Check other pages for changes or repeated totals.")
                Button("Go back to the offer") { close() }.frame(minHeight: 44)
            } else {
                Text("Check each item and count before using it. You can enter boxes, other rooms and anything missed in the list editor.")
                Button("Go back to my list") { close() }.frame(minHeight: 44)
            }
        } footer: {
            if session.isOffer {
                Text("Checked lines return to the offer text. Only a comparison you later save can sync. Your inventory and the price stay the same.")
            } else {
                Text("Only the items you later save can sync with your household.")
            }
        }
    }

    private func waiting(_ message: String) -> some View {
        Section {
            ProgressView(message)
            Button("Stop") {
                if session.phase == .loading { reset() }
                else {
                    job?.cancel()
                    session.stopWorker()
                }
            }.frame(minHeight: 44).accessibilityIdentifier("paper.stop")
        }
    }

    @ViewBuilder private var photo: some View {
        if let page = session.page {
            Image(decorative: page.image, scale: 1).resizable().scaledToFit()
                .privacySensitive().accessibilityHidden(true)
        }
    }

    @ViewBuilder private var preview: some View {
        Section {
            HomerSectionHeading(title: "Can you read every count?",
                detail: "Check the edges and turn the page upright. Exclude personal details.")
            photo
            if let source = session.page?.id {
                Button {
                    guard current, phase == .active else { return }
                    job = Task {
                        await session.turn(source)
                        #if DEBUG && HOMER_REHEARSAL && targetEnvironment(simulator)
                        if practice, session.phase == .preview, session.page?.id != source {
                            practiceTurns = (practiceTurns + 1) % 4
                        }
                        #endif
                    }
                } label: {
                    Label("Rotate right", systemImage: "rotate.right").frame(minHeight: 44)
                }
                .accessibilityIdentifier("paper.rotate")
            }
        }
        Section {
            Button("Read on this device") { read() }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("paper.read")
            typeLine
            another
        } footer: {
            if session.isOffer {
                Text("Get item names on this device or type from the picture yourself. For this offer, always enter the quantity from the paper.")
            } else {
                Text("You can type directly from the picture without text recognition. Only lines you approve and save in the list editor enter your move.")
            }
        }
    }

    @ViewBuilder private var typeLine: some View {
        if let source = session.page?.id {
            let full = (session.review?.lineCount ?? 0) >= PrintedList.limit
            Button {
                begin(source: source)
            } label: {
                Label("Type from this page", systemImage: "text.cursor")
                    .frame(minHeight: 44)
            }
            .disabled(full)
            .accessibilityIdentifier("paper.type")
            if full { Text(PrintedListIssue.checkedLimit.localizedDescription).font(.subheadline) }
        }
    }

    private func begin(source: UUID, editing entry: PrintedList.Entry? = nil) {
        guard current, phase == .active, writing == nil else { return }
        writing = session.beginWriting(source, replacing: entry)
    }

    @ViewBuilder private func typedLines(_ list: PrintedList) -> some View {
        if !list.entries.isEmpty, let source = session.page?.id {
            Section {
                ForEach(Array(list.entries.enumerated()), id: \.element.id) { index, line in
                    let number = index + 1
                    VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                        Label(line.choice.text, systemImage: "checkmark.circle.fill")
                            .font(.headline).privacySensitive()
                            .accessibilityLabel("Typed line \(number), \(line.choice.text)")
                        Button("Edit typed line") { begin(source: source, editing: line) }
                            .frame(minHeight: 44)
                            .accessibilityLabel("Edit typed line \(number), \(line.choice.text)")
                            .accessibilityIdentifier("paper.typed.edit.\(number)")
                        Button("Remove typed line", role: .destructive) {
                            session.erase(line, on: list.page)
                        }
                        .frame(minHeight: 44)
                        .accessibilityLabel("Remove typed line \(number), \(line.choice.text)")
                        .accessibilityIdentifier("paper.typed.remove.\(number)")
                    }
                    .buttonStyle(.borderless)
                }
            } header: {
                Text("Typed by you")
            } footer: {
                Text(list.rows.isEmpty
                    ? "To try text recognition instead, remove the typed lines. The picture stays here."
                    : "Typed lines follow checked readings in your list. Watch for repeats.")
            }
        }
    }

    private var another: some View {
        Button("Choose another page") { request(.another) }
            .frame(minHeight: 44).accessibilityIdentifier("paper.another")
    }

    @ViewBuilder private func selection(_ list: PrintedList, go: @escaping () -> Void) -> some View {
        Section {
            HomerSectionHeading(title: "Check each line",
                detail: list.rows.isEmpty
                    ? "Check what you typed against the page. You can add another line or return to your list."
                    : "Compare names and counts with the paper. Type any missed items. Leave out private details.")
            if session.isOffer {
                Text("Look at the quantity column. Skip row numbers, prices, exclusions and anything unclear. A blank does not mean zero.")
                    .font(.subheadline)
            }
            if list.omitted > 0 {
                Label("\(list.omitted) \(list.omitted == 1 ? "reading left" : "readings left") out. Check the original for anything missing.",
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.warning)
            }
            DisclosureGroup("Compare the whole page") { photo }
            typeLine
            Text(list.status).font(.headline).accessibilityIdentifier("paper.status")
            Button("Go to checked totals", action: go).frame(minHeight: 44).accessibilityIdentifier("paper.totals")
        }
        typedLines(list)
        if !list.rows.isEmpty {
            Section("Read on this device") {
                ForEach(list.rows) { row in line(row, list: list) }
            }
        }
        Section {
            Text(list.status).font(.headline).accessibilityFocused($totals)
            Button(session.isOffer ? "Check offer quantities" : "Use checked lines") {
                if session.isOffer { confirmOffer() } else { transfer() }
            }
            .buttonStyle(HomerPrimaryButtonStyle())
            .disabled(list.lineCount == 0).accessibilityIdentifier("paper.use")
            another
        } footer: {
            if session.isOffer {
                Text("Review the text and choose Review lines. These are your entries. They do not verify the offer or change your home inventory.")
            } else {
                Text("You’ll return to the list editor. Confirm the room and check for repeated items before saving.")
            }
        }.id("decision")
    }

    private func line(_ row: PrintedList.Row, list: PrintedList) -> some View {
        let choice = list.checked[row.id]
        let number = row.id + 1
        let action = session.suggestedCount(row) == nil && choice == nil ? "Enter a count" : "Edit"
        return VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                Text("Reading \(number)").font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                if let strip = session.image(for: row.id) { PaperStrip(image: strip) }
                Text(session.isOffer ? row.label : row.readingLabel).font(.headline)
                if let choice {
                    Label("Checked · \(choice.text)", systemImage: "checkmark.circle.fill")
                } else if let concern = row.concern {
                    Label(concern.guidance, systemImage: "questionmark.circle")
                        .foregroundStyle(HomerTheme.warning)
                }
            }
            .privacySensitive().accessibilityElement(children: .combine)
            if let choice {
                Button("Remove from list") { session.remove(row, on: list.page) }
                    .frame(minHeight: 44)
                    .accessibilityLabel("Uncheck reading \(number), \(choice.text)")
                    .accessibilityIdentifier("paper.remove.\(row.id)")
            } else if let count = session.suggestedCount(row) {
                Button("Keep \(count) × \(row.label)") { session.keep(row, on: list.page) }
                    .frame(minHeight: 44)
                    .accessibilityLabel("Keep reading \(number), \(count) × \(row.label)")
                    .accessibilityIdentifier("paper.keep.\(row.id)")
            }
            Button(action) { correction = Correction(row: row, page: list.page, previous: choice) }
                .frame(minHeight: 44)
                .accessibilityLabel("\(action) for reading \(number), \(choice?.label ?? row.label)")
                .accessibilityIdentifier("paper.edit.\(row.id)")
        }.buttonStyle(.borderless)
    }

    private func request(_ action: Discard) {
        if (session.review?.lineCount ?? 0) > 0 { discard = action } else { perform(action) }
    }

    private func perform(_ action: Discard) {
        switch action {
        case .another: reset()
        case .close: close()
        }
    }

    private func reset() {
        job?.cancel()
        job = nil
        check = nil
        correction = nil
        writing = nil
        camera = nil
        picked = nil
        session.reset()
    }

    private func close() {
        reset()
        session.close()
        dismiss()
    }

    private func report(_ issue: DocumentCameraIssue, token: UUID) {
        guard session.cancelLoading(token), current, phase != .background else { return }
        problem = issue.localizedDescription
    }

    private func open(_ batch: DocumentCameraBatch, for token: UUID) {
        job = Task {
            do {
                let page = try await batch.inventory()
                try Task.checkCancellation()
                guard current, phase != .background else { close(); return }
                session.receive(.success(page), for: token)
            } catch is CancellationError { _ = session.cancelLoading(token) }
            catch { report((error as? DocumentCameraIssue) ?? .missing, token: token) }
        }
    }

    private func open(_ bytes: Data, for token: UUID) {
        job = Task {
            do {
                let page = try await PrintedPage.prepare(bytes)
                session.receive(.success(page), for: token)
            } catch {
                session.receive(.failure((error as? PrintedListIssue) ?? .image), for: token)
            }
        }
    }

    private func read() {
        guard current, phase == .active, session.phase == .preview else { return }
        job = Task {
            #if DEBUG && HOMER_REHEARSAL && targetEnvironment(simulator)
            if practice {
                await replay()
                return
            }
            #endif
            await session.read()
        }
    }

    private func confirmOffer() {
        guard current, phase == .active, check == nil else { return }
        do { check = try session.prepareOfferCheck() }
        catch { problem = MoveWorkspace.message(error) }
    }

    private func transfer(check: PrintedListSession.OfferCheck? = nil) {
        guard current, phase == .active else { return }
        do {
            try work.refresh()
            let text: String
            if let check {
                text = try session.finishOffer(
                    work.board, owner: work.app.household?.id, target: offerTarget?(), confirming: check)
            } else {
                text = try session.finish(work.board, owner: work.app.household?.id)
            }
            use(text)
            dismiss()
        } catch {
            problem = MoveWorkspace.message(error)
        }
    }

    #if DEBUG && HOMER_REHEARSAL && targetEnvironment(simulator)
    private var practice: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--homer-practice-paperlist") && args.contains("--homer-fake-gateway")
            && args.contains("--homer-fake-sync")
    }

    // In this isolated simulator only, put the synthetic observations
    // exactly over the text drawn below. Two independent detections in
    // the last line represent a row number and a separate quantity.
    private typealias PracticeFragment = (text: String, confidence: Float, x: Int, row: Int, width: Int)
    private var simulatedReadings: [PracticeFragment] {
        if session.isOffer {
            return [("77 Dining chairs", 1, 45, 1, 490), ("78 Boxes", 1, 45, 2, 350)]
        }
        return [
            ("2 × Platos", 0.98, 45, 0, 315), ("4 Lamps", 0.4, 45, 1, 230),
            ("Mirror", 0.91, 45, 2, 190), ("2 × Platos", 0.95, 45, 3, 315),
            ("Door code 0000", 0.99, 45, 4, 440), ("77 Chairs", 1, 45, 5, 315), ("4", 1, 702, 5, 42),
        ]
    }
    private static let practiceSize = CGSize(width: 820, height: 650)

    private func replay() async {
        guard practiceTurns == 0 else {
            problem = "Turn the practice page upright before trying the sample reading."
            return
        }
        let size = Self.practiceSize
        let rows = simulatedReadings.map { part -> (PrintedList.Reading, CGRect) in
            let band = CGRect(x: CGFloat(part.x) / size.width,
                              y: 1 - CGFloat(102 + part.row * 102) / size.height,
                              width: CGFloat(part.width) / size.width, height: 70 / size.height)
            return (.init(part.text, confidence: part.confidence), band)
        }
        await session.practice(rows)
    }

    private func sample() {
        guard practice, let ticket = session.begin() else { return }
        practiceTurns = 0
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let page = UIGraphicsImageRenderer(size: Self.practiceSize, format: format)
        let data = page.pngData { renderer in
            UIColor.white.setFill()
            renderer.fill(CGRect(origin: .zero, size: Self.practiceSize))
            let font = UIFont.monospacedSystemFont(ofSize: 48, weight: .medium)
            func draw(_ words: String, at x: Int, row: Int) {
                (words as NSString).draw(at: CGPoint(x: x, y: 32 + row * 102), withAttributes: [
                    .font: font, .foregroundColor: UIColor.black,
                ])
            }
            for part in simulatedReadings { draw(part.text, at: part.x, row: part.row) }
            if session.isOffer {
                draw("Row  Item", at: 45, row: 0)
                draw("Qty", at: 671, row: 0)
                draw("4", at: 702, row: 1)
                draw("18", at: 702, row: 2)
            }
        }
        open(data, for: ticket)
    }
    #endif
}

private struct PaperStrip: View {
    let image: CGImage
    var body: some View {
        Image(decorative: image, scale: 1).resizable().scaledToFit()
            .frame(maxHeight: 90, alignment: .leading)
            .privacySensitive().accessibilityHidden(true)
    }
}

private extension PrintedList.Row {
    var readingLabel: String {
        if concern != nil { return label }
        if let detectedCount { return "\(detectedCount) × \(label)" }
        return "\(label) · no count found"
    }
}

private struct Correction: Identifiable {
    let row: PrintedList.Row
    let page: UUID
    let previous: PrintedList.Choice?
    var id: Int { row.id }
}

private struct CorrectLine: View {
    let edit: Correction
    let session: PrintedListSession
    @Environment(\.scenePhase) private var phase
    @FocusState private var typing: Bool
    @State private var name: String
    @State private var count: String
    @State private var window: PrintedList.Window
    @State private var looking = false

    init(edit: Correction, session: PrintedListSession) {
        self.edit = edit
        self.session = session
        _name = State(initialValue: edit.previous?.label ?? edit.row.label)
        _window = State(initialValue: session.position(for: edit.row, on: edit.page) ?? .init())
        let initial = edit.previous?.count ?? session.suggestedCount(edit.row)
        _count = State(initialValue: initial.map { String($0) } ?? "")
    }

    private var open: Bool {
        phase == .active && session.phase == .choosing && session.review?.page == edit.page
    }

    var body: some View {
        MoveEditor(title: "Check reading \(edit.row.id + 1)", button: "Keep",
                   enabled: open && !name.isEmpty && !count.isEmpty) {
            guard open else { throw PrintedListIssue.changed }
            try session.edit(edit.row, label: name, count: count, on: edit.page)
        } content: {
            Section("On the page") {
                if let strip = session.image(for: edit.row.id) { PaperStrip(image: strip) }
                Text(session.isOffer ? edit.row.label : edit.row.readingLabel).privacySensitive()
                if session.isOffer {
                    Text("Enter the number of these pieces included in the offer. If the number labels a row or you can’t tell, go back and leave it unchecked.")
                } else if let concern = edit.row.concern {
                    Text(concern.guidance).foregroundStyle(HomerTheme.warning)
                }
            }
            if let page = session.page {
                Section {
                    Button {
                        typing = false
                        looking.toggle()
                    } label: {
                        Label(looking ? "Close the wide view" : "Read across the page",
                              systemImage: looking ? "chevron.up" : "arrow.left.and.right")
                            .frame(minHeight: 44)
                    }
                    .accessibilityHint("Shows more of the temporary page, including nearby text.")
                    .accessibilityIdentifier("paper.across")
                    if looking {
                        if session.position(for: edit.row, on: edit.page) == nil {
                            Text("Start at the top. Move down to find this item.")
                        } else {
                            Text("Check the row on your original. Slide the view if it’s off.")
                        }
                        PaperLineViewer(page: page, window: $window)
                    }
                }
            }
            Section {
                TextField("Item name", text: $name, axis: .vertical)
                    .autocorrectionDisabled().writingToolsBehavior(.disabled).privacySensitive()
                    .accessibilityIdentifier("paper.name")
                TextField("Count", text: $count).keyboard(.numberPad)
                    .writingToolsBehavior(.disabled).privacySensitive()
                    .focused($typing).accessibilityIdentifier("paper.count")
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            Button("Done") { typing = false }
                        }
                    }
            } footer: {
                Text("Check against the paper. Use 1 to 500 pieces. Leave names, access codes and instructions out.")
            }
        }
        .opacity(open ? 1 : 0)
        .accessibilityHidden(!open)
    }
}
