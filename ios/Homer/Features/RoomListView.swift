import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

/// Keep the sheet host in place when the saved list changes the first-step prompt.
struct RoomListButton: View {
    let work: MoveWorkspace
    var room: RoomProjection?
    @State private var open = false

    var body: some View {
        let first =
            room == nil && work.board.move.captureIntent == .haveInventory && work.board.items.isEmpty
            && work.board.boxes.isEmpty
        let label = room.map { "Type or paste for \($0.name)" } ?? "Bring in a list"
        Group {
            if first {
                Button {
                    open = true
                } label: {
                    Label(label, systemImage: "list.bullet.clipboard")
                }.buttonStyle(HomerPrimaryButtonStyle())
            } else {
                Button {
                    open = true
                } label: {
                    Label(label, systemImage: "list.bullet.clipboard").frame(minHeight: 44)
                }
            }
        }
        .accessibilityIdentifier(room == nil ? "rooms.list" : "rooms.list.here")
        .openSheet(isPresented: $open) { RoomListView(work: work, initialRoom: room?.name ?? "") }
    }
}

private struct ListSource: Equatable, Sendable {
    var text = ""
    var room = ""
    var format = RoomList.Format.auto
    var type = RoomListRow.Kind.item

    func review(_ board: MoveBoard) throws -> RoomListReview {
        let rows = try RoomList.parse(text, format: format, room: room, type: type)
        return try RoomListReview(rows, on: board)
    }

    func selection(at line: Int) -> TextSelection? {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard line > 0, line <= lines.count else { return nil }
        let part = lines[line - 1]
        return TextSelection(range: part.startIndex..<part.endIndex)
    }
}

private enum SourceAction: String, Identifiable {
    case file, sample, printed, discard
    var id: String { rawValue }
}

struct RoomListView: View {
    let work: MoveWorkspace
    let initialRoom: String
    @Environment(\.dismiss) private var dismiss
    @State private var source: ListSource
    @State private var phone = PhoneListImport()
    @State private var choosingPhone = false
    @State private var printed: PrintedListSession?
    @State private var earlier: ListSource?
    @Environment(\.scenePhase) private var phase
    @State private var selection: TextSelection?
    @State private var review: RoomListReview?
    @State private var choosing = false
    @State private var pending: SourceAction?
    @State private var working: UUID?
    @State private var problem: RoomListError?
    @State private var status: String?
    @State private var writing = false
    @FocusState private var typing: Focus?
    @AccessibilityFocusState private var issue: Bool
    private enum Focus: Hashable { case list, room }

    init(work: MoveWorkspace, initialRoom: String) {
        self.work = work
        self.initialRoom = initialRoom
        _source = State(initialValue: ListSource(room: initialRoom))
    }

    var body: some View {
        NavigationStack {
            if let review {
                CheckRoomList(
                    work: work, review: review, writing: $writing,
                    back: { self.review = nil }, finish: { dismiss() })
            } else if let received = phone.review {
                CheckRoomList(
                    work: work, review: received, writing: $writing, back: { phone.close() },
                    finish: finishPhone, fromPhone: true)
            } else if phone.asking, let ticket = phone.selection {
                PhoneListUnlock(work: work, phone: phone, ticket: ticket)
            } else {
                entry
            }
        }
        .interactiveDismissDisabled(writing || working != nil || hasInput || phone.selection != nil)
        .openCover(item: $printed, onDismiss: { earlier = nil }) { session in
            PrintedListScreen(work: work, session: session) { text in
                guard printed?.id == session.id, source == earlier,
                    work.app.household?.id == work.board.move.householdId
                else {
                    problem = RoomListError(.stale)
                    return
                }
                source.type = .item
                fill(text, .note)
            }
        }
        .fileImporter(isPresented: $choosingPhone, allowedContentTypes: [.json], allowsMultipleSelection: false) {
            [ticket = phone.selection] result in
            guard let ticket else { return }
            switch result {
            case .success(let urls) where urls.count == 1:
                phone.read(urls[0], from: ticket, in: work.app.store)
            default: phone.cancel(ticket, error: true)
            }
        } onCancellation: { [ticket = phone.selection] in
            if let ticket { phone.cancel(ticket) }
        }
        .onChange(of: work.app.household?.id) { _, owner in
            phone.changed(move: work.board.move.id, owner: owner)
            closePaper()
        }
        .onChange(of: phase) { _, value in
            if value == .background {
                if phone.busy { phone.pause() }
                closePaper()
            }
        }
        .onDisappear {
            working = nil
            if phone.busy { phone.pause() }
        }
    }

    private func closePaper() {
        printed?.close()
        printed = nil
        earlier = nil
    }

    private func finishPhone() {
        phone.close()
        writing = false
        if hasInput {
            status = "The reviewed lines were added. Your earlier entries are still here to check."
        } else {
            dismiss()
        }
    }

    private var hasInput: Bool {
        !source.text.isEmpty || source.room != initialRoom || review != nil
    }

    private var entry: some View {
        ScrollViewReader { proxy in
            Form {
                Section {
                    Button {
                        request(.printed)
                    } label: {
                        Label("Scan a paper list", systemImage: "text.viewfinder").frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("rooms.paper")
                    Button {
                        request(.file)
                    } label: {
                        Label("Choose a file", systemImage: "doc")
                    }.accessibilityIdentifier("rooms.file")
                    Button("Try sample rows") { request(.sample) }
                        .accessibilityIdentifier("rooms.sample")
                } header: {
                    Text("Already have an inventory?")
                } footer: {
                    Text(
                        "For a paper list, photograph one column at a time. For a file, use CSV, TSV or plain text · UTF-8 · up to 128 KB and 300 rows. Homer reads the file locally. Only the lines you approve are saved to your move."
                    )
                }
                Section {
                    if phone.busy {
                        ProgressView("Reading the protected list…")
                        Button("Stop reading") { phone.close() }
                    } else {
                        Button {
                            typing = nil
                            choosingPhone = phone.choose(on: work.board, owner: work.app.household?.id) != nil
                        } label: {
                            Label("Open a protected list", systemImage: "lock.doc")
                        }
                        .disabled(working != nil || choosing)
                        .accessibilityIdentifier("rooms.protected")
                    }
                    if let issue = phone.notice { Text(issue.localizedDescription).foregroundStyle(HomerTheme.danger) }
                } footer: {
                    Text("For a list saved on an iPhone. To open a whole move from the guide, use Your moves.")
                }
                Section {
                    TextEditor(text: $source.text, selection: $selection)
                        .frame(minHeight: 135, maxHeight: 265)
                        .accessibilityLabel("List or spreadsheet")
                        .accessibilityIdentifier("rooms.source")
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .writingToolsBehavior(.disabled).privacySensitive().focused($typing, equals: .list)
                        .id("list")
                    TextField("Room for lines without one", text: $source.room)
                        .autocorrectionDisabled().writingToolsBehavior(.disabled).privacySensitive()
                        .focused($typing, equals: .room).accessibilityIdentifier("rooms.default")
                    Picker("Type if omitted", selection: $source.type) { PieceKinds() }
                    Picker("Read as", selection: $source.format) {
                        Text("Detect from first line").tag(RoomList.Format.auto)
                        Text("Plain list").tag(RoomList.Format.note)
                        Text("CSV").tag(RoomList.Format.csv)
                        Text("Tab-separated cells").tag(RoomList.Format.tsv)
                    }
                } header: {
                    Text("Type or paste")
                } footer: {
                    Text(
                        "One item per line, or paste cells with headings. Keep addresses, contacts and access codes out. A blank count means one. Blank plans mean Move. Fragile stays off unless marked."
                    )
                }
                Section {
                    if let problem {
                        Text(problem.localizedDescription).foregroundStyle(HomerTheme.danger)
                            .accessibilityFocused($issue)
                        if problem.line > 0 {
                            Button("Go to line \(problem.line)") {
                                typing = .list
                                selection = source.selection(at: problem.line)
                                proxy.scrollTo("list", anchor: .center)
                            }.accessibilityIdentifier("rooms.correct")
                        }
                    }
                    if let status {
                        if working != nil { ProgressView(status) } else { Text(status).font(.subheadline) }
                    }
                    Button("Review list") { preview() }
                        .disabled(working != nil || source.text.isEmpty).accessibilityIdentifier("rooms.review")
                }.id("result")
                Section {
                    DisclosureGroup("Formats and examples") {
                        Text("Kitchen:\n6 x Chair\nTable\nHall:\nMirror").monospaced()
                        Text("Put a space after a typed x or use ×. For two Xbox controllers, enter 2 × Xbox controllers. If a name starts with a number, use the Item and Quantity columns.")
                        Text(
                            "Use room headings as above or in brackets. A checkbox in a note doesn’t mark anything packed. For a name with a comma, choose Plain list."
                        )
                        Text(
                            "Include Item in a table. You can add Room, Quantity, Fragile (Yes or No), Plan (Move, Donate, Sell, Storage or Discard) and Type (Item or Box). Use one row per carton."
                        )
                        Text(
                            "También se admiten Artículo, Habitación, Cantidad, Frágil (Sí o No), Destino (Llevar, Donar, Vender, Guardar o Desechar) y Tipo (Objeto o Caja)."
                        )
                        .environment(\.locale, Locale(identifier: "es"))
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden).homerScreen()
            .onChange(of: problem) { _, value in
                if value != nil {
                    proxy.scrollTo("result", anchor: .center)
                    issue = true
                }
            }
        }
        .navigationTitle("Bring in a list").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { request(.discard) }.accessibilityIdentifier("rooms.cancel")
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typing = nil }
            }
        }
        .onChange(of: source) { _, _ in
            phone.close()
            problem = nil
            if working != nil {
                working = nil
                status = "Using your edit. Choose the file again to replace it."
            }
        }
        .fileImporter(
            isPresented: $choosing, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText]
        ) { result in
            do { read(try result.get()) } catch {
                if (error as? CocoaError)?.code != .userCancelled { problem = RoomListError(.encoding) }
            }
        }
        .alert(item: $pending) { action in
            let discard = action == .discard
            return Alert(
                title: Text(discard ? "Discard these entries?" : "Replace the source text?"),
                message: Text("Your saved belongings will stay as they are."),
                primaryButton: .destructive(Text(discard ? "Discard" : "Replace")) { perform(action) },
                secondaryButton: .cancel())
        }
    }

    private func request(_ action: SourceAction) {
        phone.close()
        if action == .discard ? hasInput : !source.text.isEmpty {
            pending = action
        } else {
            perform(action)
        }
    }

    private func perform(_ action: SourceAction) {
        typing = nil
        working = nil
        status = nil
        problem = nil
        switch action {
        case .discard: dismiss()
        case .file: choosing = true
        case .sample: fill(RoomList.sample, .csv)
        case .printed:
            guard let session = PrintedListSession(work.board, owner: work.app.household?.id) else {
                problem = RoomListError(.stale)
                return
            }
            earlier = source
            printed = session
        }
    }

    private func fill(_ text: String, _ format: RoomList.Format) {
        selection = nil
        source.text = text
        source.format = format
        status = "Check the source, then choose Review list. Nothing has been added."
    }

    private func read(_ url: URL) {
        start("Opening the selected file…", operation: { try RoomListReader(url) }) {
            fill($0.text, $0.format)
        }
    }

    private func preview() {
        phone.close()
        guard working == nil else { return }
        typing = nil
        let source = source
        let board = work.board
        start("Checking the rows…", operation: { try source.review(board) }) { review = $0 }
    }

    private func start<Value: Sendable>(
        _ message: String,
        operation: @escaping @Sendable () throws -> Value, receive: @escaping (Value) -> Void
    ) {
        let token = UUID()
        working = token
        status = message
        problem = nil
        Task {
            do {
                let value = try await Task.detached(priority: .userInitiated, operation: operation).value
                guard working == token else { return }
                working = nil
                status = nil
                receive(value)
            } catch {
                guard working == token else { return }
                working = nil
                status = nil
                problem = error as? RoomListError ?? RoomListError(.encoding)
            }
        }
    }
}

private struct CheckRoomList: View {
    let work: MoveWorkspace
    @State var review: RoomListReview
    @Binding var writing: Bool
    let back: () -> Void
    let finish: () -> Void
    var fromPhone = false
    @State private var editing: RoomListRow?
    @State private var onlyDuplicates = false
    @State private var touched = false
    @State private var askToGoBack = false
    @State private var problem: String?
    @AccessibilityFocusState private var checks: Bool

    private var summary: RoomListReview.Summary { review.summary }

    var body: some View {
        let current = review.isCurrent(on: work.board)
        ScrollViewReader { proxy in
            Form {
                Section {
                    Text(summary.title).font(HomerTheme.heading)
                        .accessibilityIdentifier("rooms.counts")
                    Text(
                        "\(summary.newRooms) new rooms · \(summary.excluded) staying behind · \(review.skipped.count) skipped"
                    )
                    if fromPhone {
                        Text(
                            "The phone carton number is an old reference. Check generic names and new labels. Adding a line won’t record a pickup or delivery."
                        )
                    }
                    if work.board.stage != .planning {
                        Label(
                            "Adding pieces changes the count at the truck. It won’t record any pickups or deliveries.",
                            systemImage: "truck.box")
                    }
                    if !current {
                        Label("Your inventory changed.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(HomerTheme.warning)
                        Button("Refresh with my edits") { refresh() }.accessibilityIdentifier("rooms.refresh")
                    }
                    if !summary.duplicates.isEmpty {
                        Toggle("Only similar names (\(summary.duplicates.count))", isOn: $onlyDuplicates)
                            .accessibilityIdentifier("rooms.similar")
                    }
                    Button("Check totals") {
                        proxy.scrollTo("checks", anchor: .bottom)
                        checks = true
                    }.accessibilityIdentifier("rooms.totals")
                } footer: {
                    Text(
                        "Each size is a rough estimate for that whole group, based on the name and count. Confidence is low (30%). Check actual sizes in \(MoveDestination.rooms.label). A carton’s contents stay together as one description."
                    )
                }
                let rows = onlyDuplicates ? review.rows.filter { summary.duplicates.contains($0.line) } : review.rows
                Section(onlyDuplicates ? "Similar names" : "Source lines") {
                    ForEach(rows) { row in
                        ReviewedLine(
                            row: row, summary: summary, skipped: review.skipped.contains(row.line),
                            edit: { editing = row }, toggle: { toggle(row) })
                    }
                }
                Section {
                    if !summary.needsSizing.isEmpty {
                        Label(
                            "\(summary.needsSizing.count) groups need size measurements after saving.",
                            systemImage: "ruler"
                        ).foregroundStyle(HomerTheme.warning)
                    }
                    Text(
                        "\(summary.pieces) loose · \(summary.boxes) \(summary.boxes == 1 ? "box" : "boxes") going · \(summary.excluded) staying behind"
                    )
                    .font(.headline).accessibilityFocused($checks)
                    if !summary.duplicates.isEmpty {
                        Toggle(
                            "Keep lines with similar names as separate entries.",
                            isOn: Binding(
                                get: { review.keepDuplicates }, set: { review.confirmDuplicates($0) })
                        )
                        .accessibilityIdentifier("rooms.duplicates")
                    }
                    Toggle(
                        "I checked the rooms, counts and what’s going.",
                        isOn: Binding(
                            get: { review.checked }, set: { review.confirmCounts($0) })
                    )
                    .accessibilityIdentifier("rooms.checked")
                    if !current {
                        Button("Review the latest inventory") { refresh() }
                    }
                    Button {
                        save()
                    } label: {
                        if writing { ProgressView("Adding…") } else { Text("Add to belongings") }
                    }
                    .buttonStyle(HomerPrimaryButtonStyle())
                    .disabled(!current || !review.ready || writing)
                    .accessibilityIdentifier("rooms.add")
                } header: {
                    Text("Before adding")
                } footer: {
                    Text(
                        "Only these \(summary.selected.count) lines will be added. The original text, file and skipped lines stay out of your move."
                    )
                }
                .id("checks")
            }
            .disabled(writing)
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("Review your list").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(fromPhone ? "Back" : "Edit source") {
                        if touched { askToGoBack = true } else { back() }
                    }.barButton(off: writing).accessibilityIdentifier("rooms.editSource")
                }
            }
        }
        .openSheet(item: $editing) { row in
            EditListLine(row: row) { edited in
                try review.replace(edited)
                revised()
            }
        }
        .alert(fromPhone ? "Close the protected list?" : "Return to the original text?", isPresented: $askToGoBack) {
            Button("Keep reviewing", role: .cancel) {}
            Button("Clear row edits", role: .destructive) { back() }
        } message: {
            Text("Edits and skips will be cleared. Your saved belongings will stay as they are.")
        }
        .alert("Couldn’t add these lines", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("OK") { problem = nil }
        } message: {
            Text($0)
        }
    }

    private func refresh() {
        do {
            try work.refresh()
            review = try review.refreshed(on: work.board)
            onlyDuplicates = false
        } catch { report(error) }
    }

    private func toggle(_ row: RoomListRow) {
        do {
            try review.include(row.line, review.skipped.contains(row.line))
            revised()
        } catch { report(error) }
    }

    private func revised() {
        touched = true
        if summary.duplicates.isEmpty { onlyDuplicates = false }
    }

    private func save() {
        guard !writing && review.ready && review.isCurrent(on: work.board) else { return }
        writing = true
        let reviewed = review
        Task {
            do {
                try await work.addRooms(reviewed)
                finish()
            } catch {
                writing = false
                report(error)
            }
        }
    }

    private func report(_ error: Error) {
        problem =
            (error as? RoomListError)?.errorDescription
            ?? "Your list wasn’t saved. Check available space and try again."
    }
}

private struct ReviewedLine: View {
    let row: RoomListRow
    let summary: RoomListReview.Summary
    let skipped: Bool
    let edit, toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Line \(row.line) · \(summary.roomNames[row.line] ?? row.room)")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                if row.type == .box {
                    let prefix = summary.boxNumbers[row.line].map { "Box \($0)" } ?? "Box"
                    Text("\(prefix) · \(row.label)").font(.headline)
                } else {
                    Text("\(row.quantity) × \(row.label)").font(.headline)
                }
                Text(skipped ? "Skipped" : row.disposition.label + (row.fragile ? " · Fragile" : ""))
                if !skipped, let hint = row.countHint {
                    Label(hint, systemImage: "number").font(.subheadline).foregroundStyle(HomerTheme.warning)
                }
                if !skipped, let range = row.sizeSummary {
                    Text(range).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                if summary.duplicates.contains(row.line) {
                    Label(
                        summary.alreadyListed.contains(row.line) ? "Already on your list" : "Similar name in this room",
                        systemImage: "square.on.square"
                    )
                    .foregroundStyle(HomerTheme.warning)
                }
            }.accessibilityElement(children: .combine).privacySensitive()
            HStack(spacing: 28) {
                if !skipped {
                    Button("Edit", action: edit).frame(minHeight: 44)
                        .accessibilityLabel("Edit line \(row.line)").accessibilityIdentifier("rooms.edit.\(row.line)")
                }
                Button(skipped ? "Restore" : "Skip", action: toggle).frame(minHeight: 44)
                    .accessibilityLabel("\(skipped ? "Restore" : "Skip") line \(row.line)")
                    .accessibilityIdentifier("rooms.toggle.\(row.line)")
            }.buttonStyle(.borderless)
        }
    }
}

private struct EditListLine: View {
    @State private var row: RoomListRow
    @State private var quantity: String
    let keep: (RoomListRow) throws -> Void
    @FocusState private var enteringCount: Bool

    init(row: RoomListRow, keep: @escaping (RoomListRow) throws -> Void) {
        _row = State(initialValue: row)
        _quantity = State(initialValue: String(row.quantity))
        self.keep = keep
    }

    var body: some View {
        MoveEditor(
            title: "Edit line \(row.line)", button: "Keep",
            save: {
                var updated = row
                try updated.setQuantity(quantity)
                try keep(updated)
            }
        ) {
            Section {
                TextField("Room", text: $row.room)
                    .writingToolsBehavior(.disabled).autocorrectionDisabled().privacySensitive()
                TextField("Piece or box contents", text: $row.label, axis: .vertical)
                    .writingToolsBehavior(.disabled).autocorrectionDisabled().privacySensitive()
                Picker("Type", selection: $row.type) { PieceKinds() }
                LabeledContent("Quantity") {
                    TextField("Quantity", text: $quantity).keyboard(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .focused($enteringCount).accessibilityIdentifier("rooms.qty")
                }
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { enteringCount = false }
                    }
                }
                Picker("Plan", selection: $row.disposition) {
                    ForEach(RoomListRow.Plan.allCases, id: \.self) { plan in Text(plan.label).tag(plan) }
                }
                Toggle("Mark fragile", isOn: $row.fragile).accessibilityIdentifier("rooms.fragile")
            } footer: {
                Text("One line per moving box. For identical loose pieces, enter the count only in Quantity.")
            }
        }
    }
}

private struct PieceKinds: View {
    var body: some View {
        Text("Loose piece").tag(RoomListRow.Kind.item)
        Text("One box").tag(RoomListRow.Kind.box)
    }
}

extension RoomListRow.Plan {
    fileprivate var label: String {
        switch self {
        case .move: "Taking it"
        case .donate: "Donate"
        case .storage: "Store separately"
        case .sell: "Sell"
        case .discard: "Discard before moving"
        }
    }
}

private struct PhoneListUnlock: View {
    let work: MoveWorkspace
    let phone: PhoneListImport
    let ticket: PhoneListImport.Selection
    @Environment(\.scenePhase) private var phase
    @State private var pass = ""
    @State private var help: TruckGuideStart?

    var body: some View {
        Form {
            Section {
                PublicHelpButton { request in
                    pass = ""
                    phone.pause()
                    help = request
                }
            }
            Section {
                Text("Review selected belongings for this move. You can skip lines or go back. Nothing has been added.")
                SecureField("List password", text: $pass)
                    .textContentType(.password).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .privacySensitive().submitLabel(.go).onSubmit(open)
                    .disabled(phone.busy).accessibilityIdentifier("rooms.listPassword")
                if let error = phone.notice { Text(error.localizedDescription).foregroundStyle(HomerTheme.danger) }
                if phone.busy {
                    ProgressView("Unlocking on this phone…")
                } else {
                    Button("Unlock and review", action: open)
                        .disabled(pass.isEmpty).accessibilityIdentifier("rooms.unlockList")
                }
            } header: {
                Text("Protected list")
            } footer: {
                Text(
                    "Use the password for this file. Check spaces and capitalization. Homer can’t reset it. Once added, these lines follow this household’s storage and sync settings."
                )
            }
            Section {
                Text(
                    "Usa la contraseña del archivo. Respeta espacios y mayúsculas. Revisa la lista antes de añadir las líneas a la mudanza. Se les aplicará la configuración de sincronización de este hogar."
                )
                .environment(\.locale, Locale(identifier: "es"))
            }
        }
        .navigationTitle("List from a phone").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    pass = ""
                    phone.close()
                }
            }
        }
        .onChange(of: phase) { _, value in
            if value == .background {
                pass = ""
                phone.pause()
            }
        }
        .onDisappear { pass = "" }
        .openCover(item: $help) { PublicHelpSheet(spanish: $0.spanish, editing: true) }
    }

    private func open() {
        guard !pass.isEmpty, !phone.busy, phase == .active, help == nil else { return }
        phone.unlock(pass, from: ticket, in: work.app.store)
        pass = ""
    }
}
