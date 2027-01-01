import HomerDomain
import SwiftUI
import VisionKit

/// Open a private, non-recording search from the manifest, the moving
/// list or a truck line. Recording handoffs remains a separate action.
struct BoxFinderLink: View {
    let move: UUID
    let home: UUID
    var box: UUID? = nil
    var label = "Find a box or piece"
    var query = ""
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Label(label, systemImage: box == nil ? "magnifyingglass" : "shippingbox")
                .multilineTextAlignment(.leading).frame(minHeight: 44)
        }
        .accessibilityIdentifier(box.map { "find.link." + $0.uuidString } ?? "find.open")
        .openSheet(isPresented: $showing) {
            BoxFinderView(move: move, home: home, initial: box, query: query)
        }
    }
}

@MainActor @Observable final class FindSession {
    var current: BoxFinder?
    var unavailable = false
    func update(from app: AppEnvironment, move: UUID, home: UUID) async {
        do {
            for try await value in app.store.observeMoveBoard(id: move) {
                guard !Task.isCancelled else { return }
                guard let board = value, board.move.id == move, board.move.originHomeId == home,
                    board.move.householdId == app.household?.id
                else { throw MoveInputError.reference }
                let next = await Task.detached(priority: .userInitiated) { BoxFinder(board) }.value
                guard !Task.isCancelled else { return }
                guard app.household?.id == next.household else { throw MoveInputError.reference }
                current = next
            }
        } catch {
            if !Task.isCancelled {
                current = nil
                unavailable = true
            }
        }
    }
}

private struct BoxFinderView: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    let move: UUID
    let home: UUID
    @State private var query: String
    @State private var filter: BoxFinder.Filter = .all
    @State private var session = FindSession()
    @State private var selected: UUID?
    @State private var scanning = false
    @State private var scanned: UUID?
    @FocusState private var typing: Bool

    init(move: UUID, home: UUID, initial: UUID?, query: String) {
        self.move = move
        self.home = home
        _query = State(initialValue: query)
        _selected = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let source = session.current, source.household == app.household?.id {
                    list(source)
                } else if session.unavailable || session.current != nil {
                    ContentUnavailableView(
                        "Reopen this move", systemImage: "arrow.clockwise",
                        description: Text("The current list is unavailable."))
                } else {
                    ProgressView("Checking your moving list…")
                }
            }
            .navigationTitle("Find belongings").navigationBarTitleDisplayMode(.inline)
            .homerScreen()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Hide keyboard") { typing = false }
                }
            }
            .navigationDestination(item: $selected) { id in
                FoundCarton(session: session, id: id, done: { dismiss() })
            }
            .openSheet(
                isPresented: $scanning,
                onDismiss: {
                    if let id = scanned { selected = id }
                    scanned = nil
                }
            ) {
                FindLabel(session: session) { id in
                    if scanned == nil {
                        scanned = id
                        scanning = false
                    }
                }
            }
        }
        .task { await session.update(from: app, move: move, home: home) }
    }

    private func list(_ data: BoxFinder) -> some View {
        let result = data.find(query, filter: filter)
        return List {
            Section {
                TextField("Box 07, kettle, room", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($typing).submitLabel(.search).onSubmit { typing = false }
                    .frame(minHeight: 44).accessibilityLabel("Find a box, item or room")
                    .accessibilityIdentifier("find.query")
                Picker("Show", selection: $filter) {
                    ForEach(BoxFinder.Filter.allCases, id: \.self) { choice in Text(choice.rawValue).tag(choice) }
                }.pickerStyle(.menu).frame(minHeight: 44).accessibilityIdentifier("find.filter")
                if !query.isEmpty || filter != .all {
                    Button("Clear filters") {
                        query = ""
                        filter = .all
                        typing = false
                    }
                    .frame(minHeight: 44).accessibilityIdentifier("find.clear")
                }
                if !data.boxes.isEmpty && DataScannerViewController.isSupported {
                    Button {
                        typing = false
                        scanning = true
                    } label: {
                        Label("Read a Homer label", systemImage: "qrcode.viewfinder").frame(minHeight: 44)
                    }.accessibilityIdentifier("find.qr")
                }
            } footer: {
                Text(
                    "Use a box number or words from a name and room. This lookup won’t record packing, pickup or delivery. Carrier stickers have their own lookup at the truck."
                )
            }
            if filter == .all && PieceSearch(query).isEmpty && data.toReview > 0 {
                Section {
                    Button {
                        filter = .review
                    } label: {
                        Label("Check box numbers and links (\(data.toReview))", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(HomerTheme.warning).frame(minHeight: 44)
                    }.accessibilityIdentifier("find.review")
                }
            }
            Section {
                Text(result.summary).font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("find.result").accessibilityAddTraits(.updatesFrequently)
            }
            if !result.items.isEmpty {
                Section("Inventory lines") {
                    ForEach(result.items) { item in
                        LocatedPiece(piece: item, current: nil) { id in
                            typing = false
                            selected = id
                        }
                    }
                }
            }
            if !result.boxes.isEmpty {
                Section {
                    ForEach(result.boxes) { box in
                        Button {
                            typing = false
                            selected = box.id
                        } label: {
                            LocatedCarton(box: box, compact: true)
                        }.buttonStyle(.plain)
                            .accessibilityHint("Show linked pieces and their own checks")
                            .accessibilityIdentifier("find.box.\(box.id.uuidString)")
                    }
                } header: {
                    Text("Boxes")
                } footer: {
                    Text("Descriptions are clues. A name on a label does not establish what’s inside.")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollContentBackground(.hidden)
    }
}

private struct LocatedPiece: View {
    let piece: BoxFinder.Piece
    let current: UUID?
    let show: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(piece.room).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            Text(piece.title).font(.headline)
            if piece.approximate { Text("Estimated count").font(.footnote) }
            if piece.fragile { Label("Fragile", systemImage: "wineglass").font(.footnote) }
            if current == nil || piece.needsReview {
                Label(piece.explanation, systemImage: piece.needsReview ? "exclamationmark.triangle" : "list.bullet")
                    .font(.subheadline)
                    .foregroundStyle(piece.needsReview ? HomerTheme.warning : HomerTheme.secondaryInk)
            }
            if let pickup = piece.pickup, let delivery = piece.delivery {
                FindChecks(pickup: pickup, delivery: delivery)
            }
            ForEach(piece.links.filter { $0.id != current }) { record in
                Button {
                    show(record.id)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(record.title, systemImage: "shippingbox")
                        Text(record.explanation).font(.footnote)
                        if record.ambiguous {
                            Text("Several boxes have this number. Check the QR label.").font(.footnote)
                                .foregroundStyle(HomerTheme.warning)
                        }
                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.borderless)
                .accessibilityHint("Inspect this box’s record")
                .accessibilityIdentifier("find.location.\(record.id.uuidString)")
            }
        }
        .padding(.vertical, 6)
    }
}

private struct LocatedCarton: View {
    let box: BoxFinder.Carton
    let compact: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(box.location.title).font(.headline)
                if compact {
                    Spacer()
                    Image(systemName: "chevron.right").imageScale(.small).accessibilityHidden(true)
                }
            }
            Text(box.location.explanation).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if box.location.ambiguous {
                Label(
                    "This number is on more than one box. Compare the QR labels.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            if let description = box.note {
                Text("Description · " + description).font(.subheadline)
            }
            if box.fragile { Label("Fragile", systemImage: "wineglass").font(.footnote) }
            if compact {
                Text("Linked lines · \(box.pieces.count)").font(.subheadline)
                if box.unavailable > 0 || box.pieces.contains(where: \.needsReview) {
                    Label("Check the item links", systemImage: "exclamationmark.circle")
                        .font(.subheadline).foregroundStyle(HomerTheme.warning)
                }
            }
            FindChecks(pickup: box.pickup, delivery: box.delivery)
        }
        .multilineTextAlignment(.leading).padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
    }
}

private struct FindChecks: View {
    let pickup: String
    let delivery: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Pickup · " + pickup)
            Text("Delivery · " + delivery)
        }.font(.footnote).accessibilityElement(children: .combine)
    }
}

private struct FoundCarton: View {
    @Environment(AppEnvironment.self) private var app
    let session: FindSession
    let id: UUID
    let done: () -> Void
    @State private var alternate: UUID?

    var body: some View {
        let chosen = alternate ?? id
        Group {
            if let data = session.current, data.household == app.household?.id, let box = data.box(chosen) {
                List {
                    Section {
                        if alternate != nil {
                            Button("Back to first box") { alternate = nil }.frame(minHeight: 44)
                        }
                        LocatedCarton(box: box, compact: false)
                    } footer: {
                        Text("These checks cover the carton alone. Check each item separately.")
                    }
                    Section("Linked inventory") {
                        if box.pieces.isEmpty {
                            Text("No linked pieces. Check the description and the actual contents.")
                        }
                        if box.unavailable > 0 {
                            Label(
                                "Some links are unavailable. Check against the original list.",
                                systemImage: "exclamationmark.triangle"
                            )
                            .foregroundStyle(HomerTheme.warning)
                        }
                        ForEach(box.pieces) { piece in
                            LocatedPiece(piece: piece, current: chosen) { other in
                                alternate = other == id ? nil : other
                            }
                        }
                    }
                    Section {
                        NavigationLink {
                            BoxDetailView(boxId: box.id, homeId: data.home, moveID: data.move)
                        } label: {
                            Label("Open box record", systemImage: "shippingbox").frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("find.record")
                    } footer: {
                        Text("Open the record to compare photos, change a label or correct an item link.")
                    }
                }.id(chosen).scrollContentBackground(.hidden)
            } else if session.current == nil && !session.unavailable {
                ProgressView()
            } else {
                ContentUnavailableView("This box is unavailable", systemImage: "shippingbox")
            }
        }
        .homerScreen()
        .navigationTitle("Box contents").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) } }
    }
}

struct FindLabel: View {
    let session: FindSession
    let use: (UUID) -> Void
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var reader = LabelScanFlow()
    @State private var issue: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if session.unavailable || session.current?.household != app.household?.id {
                        Text("The box list is unavailable. Look up the printed number by hand.")
                    } else {
                        LabelReaderPanel(
                            flow: $reader, mode: .tapQR,
                            guide: "Tap a Homer QR label to open its record. This won’t record a handoff.",
                            accessibility: "Find a box by its QR label"
                        ) { raw in
                            guard let data = session.current, data.household == app.household?.id else { return }
                            let result = data.scanned(raw)
                            switch result {
                            case .recognized(let id):
                                reader.pause()
                                use(id)
                            case .foreignCode, .unknownBox:
                                issue = result.rejectionMessage
                            }
                        }
                        if let issue {
                            Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                        }
                    }
                    Button("Return to search") { close() }.frame(minHeight: 44)
                }.frame(maxWidth: .infinity, alignment: .leading).padding()
            }
            .homerScreen()
            .navigationTitle("Read a Homer label").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { close() } } }
            .onAppear {
                if reader.phase == .ready, !session.unavailable, session.current?.household == app.household?.id {
                    reader.start()
                }
            }
        }
    }

    private func close() {
        reader.pause()
        dismiss()
    }
}
