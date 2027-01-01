import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct ReservationDraft: Identifiable {
    let id = UUID()
    var previous: Reservation?
    var document: UUID?
    var reading: ReservationReading?
    var triedOnline = false
    var message: MessageCommit?

    var terms: ReservationTerms? { reading?.terms ?? previous?.value.terms }
}

/// Every local document, including one received from Share, can open the reservation
/// reader. A scanned or unsupported file still allows entry with a link to the original.
struct ReservationReaderButton: View {
    let work: MoveWorkspace
    let document: DocumentProjection
    @State private var reading = false

    var body: some View {
        Button { reading = true } label: {
            Label("Review a rental or labor booking", systemImage: "truck.box").frame(minHeight: 44)
        }
        .openSheet(isPresented: $reading) { ReservationPDFReview(work: work, document: document) }
    }
}

private struct ReservationPDFReview: View {
    let work: MoveWorkspace
    let document: DocumentProjection
    @Environment(\.dismiss) private var dismiss
    @State private var ready: BookingReview?
    @State private var draft: ReservationDraft?
    @State private var selected: Set<ReservationDocument.Line.ID> = []
    @State private var problem: String?
    @State private var loading = true
    @State private var sending = false
    @State private var expanded = false

    var body: some View {
        if !work.board.documents.contains(where: { $0.id == document.id && $0.sha256 == document.sha256 }) {
            NavigationStack {
                ContentUnavailableView("Document removed", systemImage: "doc")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            }
        } else if let draft {
            ReservationEditor(work: work, draft: draft)
        } else {
            NavigationStack {
                Form {
                    Section {
                        OriginalPDFButton(work: work, document: document)
                        if loading { ProgressView("Checking the booking and visible prices on this device…") }
                        if let problem { Text(problem).foregroundStyle(HomerTheme.warning) }
                        if let ready {
                            let count = ready.local.hints.filter(\.used).count
                            Text(count == 0 ? "No clear labels found. Check the PDF and fill in what you know." :
                                    "\(count) labeled fields found. You can change each one before saving.")
                            Button("Review on this device") { edit(ready.local) }
                                .buttonStyle(.borderedProminent).frame(minHeight: 44).disabled(sending)
                        } else if !loading {
                            Button("Enter terms and link the PDF") { edit(nil) }.frame(minHeight: 44)
                        }
                    } header: { Text("Booking details") } footer: {
                        Text("Check original service dates, equipment, fees and protection. Only the entries you save become a booking.")
                    }
                    if !work.app.onlineAvailable {
                        Section { OnlineToolsLink(manual: "Review the booking here or enter its terms by hand.") }
                    } else if let ready, let available = ready.available {
                        Section {
                            DisclosureGroup("Online suggestions (optional)", isExpanded: $expanded) {
                                Text(OnlineDisclosure.booking.message(practice: AppEnvironment.usesSampleGateway))
                                Text("Leave private details, codes and addresses unchecked. Filters can miss them.")
                                Text("This doesn’t turn on future analysis. Homer saves the usage record. Suggestions stay here until you decide what to keep.")
                                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                                Button(selected.count == available.lines.count ? "Clear selection" : "Select all listed lines") {
                                    selected = selected.count == available.lines.count ? [] : Set(available.lines.map(\.id))
                                }.frame(minHeight: 44)
                                ForEach(available.lines) { line in
                                    Toggle(isOn: isSelected(line.id)) {
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text("Page \(line.id.page) · line \(line.id.line)").font(.caption)
                                            Text(verbatim: line.text).fixedSize(horizontal: false, vertical: true)
                                        }
                                    }.frame(minHeight: 44)
                                }
                                Button("Send \(selected.count) selected lines") { problem = nil; sending = true }
                                    .frame(minHeight: 44).disabled(selected.isEmpty)
                            }.disabled(sending)
                            if sending {
                                ProgressView("Checking each suggestion against the PDF…")
                                Button("Stop waiting") {
                                    sending = false
                                    problem = "You can review on this device. A request that already left the device can’t be recalled."
                                }.frame(minHeight: 44)
                            }
                        }
                    } else if let reason = ready?.limitation {
                        Text(reason.localizedDescription).font(.footnote)
                    }
                }
                .scrollContentBackground(.hidden).homerScreen()
                .navigationTitle("Check a booking").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                .task {
                    do {
                        guard case .data(let bytes) = work.app.documentDisplayOutcome(documentId: document.id) else {
                            throw ReservationDocumentError.unreadable
                        }
                        let value = try await BookingReview.prepare(bytes, expectedSHA256: document.sha256)
                        try Task.checkCancellation()
                        ready = value
                    } catch {
                        if !Task.isCancelled { problem = "Couldn’t read the booking. Check the PDF download or enter it by hand." }
                    }
                    if !Task.isCancelled { loading = false }
                }
                .task(id: sending) {
                    guard sending, let ready else { return }
                    defer { if !Task.isCancelled { sending = false } }
                    do {
                        let result = try await work.app.reviewBooking(ready, document: document, selected: selected)
                        try Task.checkCancellation()
                        try work.refresh()
                        edit(result, requested: true)
                    } catch {
                        if !Task.isCancelled {
                            problem = "Online suggestions weren’t available. Review on this device or choose which lines to try again."
                        }
                    }
                }
            }
        }
    }

    private func isSelected(_ id: ReservationDocument.Line.ID) -> Binding<Bool> {
        Binding(get: { selected.contains(id) }, set: { enabled in
            if enabled { selected.insert(id) } else { selected.remove(id) }
        })
    }

    private func edit(_ reading: ReservationReading?, requested: Bool = false) {
        draft = .init(document: document.id, reading: reading, triedOnline: requested)
        selected.removeAll()
        ready = nil
    }
}

struct ReservationEditor: View {
    let work: MoveWorkspace
    let draft: ReservationDraft
    @State private var prior: UUID?
    @State private var vendor: String
    @State private var kind: ReservationTermsKind
    @State private var equipment: String
    @State private var fromCity: String
    @State private var toCity: String
    @State private var start: DateWindow?
    @State private var end: DateWindow?
    @State private var coverage: String
    @State private var hours: String
    @State private var workers: String
    @State private var total: String
    @State private var accepted: TermsReview?
    @State private var page: SourcePage?

    init(work: MoveWorkspace, draft: ReservationDraft) {
        self.work = work
        self.draft = draft
        let source = draft.terms
        _prior = State(initialValue: draft.previous?.id)
        _vendor = State(initialValue: source?.vendor ?? "")
        _kind = State(initialValue: source?.kind ?? .other)
        _equipment = State(initialValue: source?.equipment ?? "")
        _fromCity = State(initialValue: source?.fromCity ?? "")
        _toCity = State(initialValue: source?.toCity ?? "")
        _start = State(initialValue: source?.startWindow)
        _end = State(initialValue: source?.endWindow)
        _coverage = State(initialValue: source?.coverage ?? "")
        _hours = State(initialValue: source?.hours.map(ShipmentReading.number) ?? "")
        _workers = State(initialValue: source?.workers.map(String.init) ?? "")
        _total = State(initialValue: MoveMoney.input(source?.total))
    }

    private func terms() throws -> ReservationTerms {
        try .init(vendor: vendor.trimmedValue ?? "", kind: kind, equipment: equipment.trimmedValue,
                  fromCity: ReservationInput.city(fromCity), toCity: ReservationInput.city(toCity),
                  startWindow: start, endWindow: end, coverage: coverage.trimmedValue,
                  hours: ReservationInput.hours(hours), workers: ReservationInput.workers(workers),
                  total: MoveMoney.parse(total))
    }

    private func proposed() throws -> MoveAction {
        let reviewed = try terms()
        let anchors = draft.reading?.anchors(for: reviewed, message: draft.message?.source) ?? []
        return .reservation(reviewed, supersedes: prior, document: draft.document, anchors: anchors)
    }

    var body: some View {
        let board = work.board
        let updating = board.reservations.first(where: { $0.id == prior })
        let needsReview = draft.terms != nil || draft.document != nil || prior != nil
        let snapshot = Result { try TermsReview(proposed(), on: board) }
        let current = try? snapshot.get()
        let checked = current != nil && current == accepted
        MoveEditor(title: prior == nil ? "Reservation" : "Update booking",
                   enabled: vendor.trimmedValue != nil && (!needsReview || checked), save: {
            try draft.message?.verify(work)
            guard !needsReview || (accepted != nil && accepted == current) else { throw MoveInputError.reference }
            try work.save(proposed(), review: needsReview ? accepted : nil)
            draft.message?.saved()
        }) {
            if let reading = draft.reading {
                Section(draft.message == nil ? "Source lines" : "Filtered message lines") {
                    if draft.triedOnline {
                        Text(reading.hasOnlineFields
                             ? "Lines marked AI match the selected text. Check each suggestion against the original before saving."
                             : "No additional fields could be verified. Review the labeled lines from this device.")
                    }
                    Text("Check dates, service and protection in the full confirmation. Use US month/day/year or year-month-day.")
                    if reading.hints.isEmpty { Text("No supported labels found. Review the original and enter the booking below.") }
                    PriceIssueLinks(issues: reading.priceIssues, document: draft.document != nil, sourcePage: $page)
                    ScheduleConcernLinks(issues: reading.dateIssues, document: draft.document != nil, sourcePage: $page)
                    ForEach(reading.hints) { hint in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(hint.anchor.field.label + " · " + hint.anchor.location + (hint.anchor.model == nil ? "" : " · AI")).font(.caption)
                            Text(hint.excerpt).textSelection(.enabled)
                            if !hint.used {
                                Label("Check this line", systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                            }
                            if let number = hint.anchor.page, draft.document != nil {
                                Button("View page \(number)") { page = .init(id: number) }
                                    .buttonStyle(.borderless).frame(minHeight: 44)
                            }
                        }
                    }
                }
            }
            if let id = draft.document, let doc = board.documents.first(where: { $0.id == id }) {
                Section { OriginalPDFButton(work: work, document: doc) }
            }
            Section("Service") {
                if draft.previous == nil && !board.reservations.isEmpty {
                    Picker("Save as", selection: $prior) {
                        Text("New booking").tag(nil as UUID?)
                        ForEach(board.reservations) { record in
                            Text("Update " + record.value.terms.vendor + " · " + (record.value.terms.startWindow?.human ?? "Date open"))
                                .tag(Optional(record.id))
                        }
                    }
                }
                TextField("Company", text: $vendor)
                Picker("Booking", selection: $kind) {
                    ForEach(ReservationTermsKind.allKnown, id: \.self) { Text($0.label).tag($0) }
                }
                TextField("Equipment size or work booked", text: $equipment, axis: .vertical)
                TextField("From or service city", text: $fromCity)
                TextField("To or return city", text: $toCity)
            }
            Section {
                WindowFields(label: kind.startLabel, value: $start, initial: board.pickup?.earliestOn)
                WindowFields(label: kind.endLabel, value: $end, initial: start?.latestOn)
            } header: {
                Text("Dates in this booking")
            } footer: {
                Text("Use the confirmed days. Keep times in the original. Your move dates stay separate.")
            }
            Section {
                TextField("Hours booked", text: $hours).keyboard(.decimalPad)
                TextField("Number of helpers", text: $workers).keyboard(.numberPad)
                TextField("Protection as written", text: $coverage, axis: .vertical)
                TextField("Stated total in USD", text: $total).keyboard(.decimalPad)
            } header: {
                Text("Details (optional)")
            } footer: {
                Text("Leave unknown amounts blank. Check that the protection was selected, including what it covers and any deductible.")
            }
            if let proposed = try? terms() {
                if let updating {
                    Section("What changed?") {
                        let differences = proposed.changes(from: updating.value.terms)
                        if differences.isEmpty { Text("No change in the listed fields.") }
                        ForEach(differences) { field in
                            DetailPair(name: field.field, value: field.before + " → " + field.after)
                        }
                        Text("The latest version replaces the earlier reminders. Earlier terms and their sources remain available in the booking.")
                    }
                }
                ForEach(proposed.questions(pickup: board.pickup, delivery: board.delivery), id: \.self) { question in
                    Label(question, systemImage: "calendar.badge.exclamationmark").foregroundStyle(HomerTheme.warning)
                }
            }
            if needsReview {
                Section {
                    if case .failure(let error) = snapshot {
                        Text(MoveWorkspace.message(error)).foregroundStyle(HomerTheme.warning)
                    }
                    Toggle("I checked the details against my confirmation", isOn: Binding(
                        get: { checked }, set: { accepted = $0 ? current : nil }
                    )).disabled(current == nil).accessibilityIdentifier("reservation.reviewed")
                } footer: {
                    Text("Saving records this information for your household. It does not place or change an order with a provider.")
                }
            }
        }
        .onChange(of: current) { accepted = nil }
        .onChange(of: [vendor, equipment, fromCity, toCity, coverage, hours, workers, total]) { accepted = nil }
        .openSheet(item: $page) { selected in
            if let id = draft.document { OriginalPDFSheet(work: work, documentID: id, page: selected.id) }
        }
    }
}

struct ReservationView: View {
    let work: MoveWorkspace
    let id: UUID
    @State private var draft: ReservationDraft?
    @State private var page: SourcePage?
    @State private var sourceID: UUID?

    var body: some View {
        let board = work.board
        ScrollView {
            if let row = board.reservations.first(where: { $0.id == id }) {
                let t = row.value.terms
                let previous = board.earlierReservations(row)
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    details(row)
                    if let before = previous.first {
                        let differences = t.changes(from: before.value.terms)
                        if !differences.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HomerSectionHeading(title: "What changed?")
                                ForEach(differences) { difference in
                                    DetailPair(name: difference.field, value: difference.before + " → " + difference.after)
                                }
                            }.homerSurface()
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HomerSectionHeading(title: "Check before pickup")
                        ForEach(t.questions(pickup: board.pickup, delivery: board.delivery) + t.costQuestions, id: \.self) { note in
                            Label(note, systemImage: "questionmark.circle")
                        }
                        let product = CoverageProduct.identify(t)
                        let risk = CoverageReview(product, board: board)
                        if let question = risk.questions.first {
                            HomerSectionHeading(title: question.title, detail: question.reason)
                        }
                        NavigationLink("Review protection terms") { ProtectionView(work: work, product: product) }
                            .frame(minHeight: 44)
                        let key = "reservation-review-" + row.id.uuidString
                        Button(board.done.contains(key) ? "Reopen cost and coverage check" : "Mark costs and protection reviewed") {
                            work.perform(.task(key, done: !board.done.contains(key)))
                        }.frame(minHeight: 44)
                    }
                    Button("Record a change") { draft = .init(previous: row) }.buttonStyle(HomerPrimaryButtonStyle())
                    if !previous.isEmpty {
                        DisclosureGroup("Earlier bookings (\(previous.count))") {
                            ForEach(previous) { older in details(older) }
                        }
                    } else if row.value.supersedesId != nil { Text("Earlier booking no longer available.") }
                    DeleteEntryButton(work: work, id: row.id, title: "Remove this version")
                    Text("Removing a record does not cancel the booking with the provider.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }.homerContent()
            } else { ContentUnavailableView("Booking changed", systemImage: "calendar.badge.exclamationmark", description: Text("Return to your reservations for the latest version.")) }
        }
        .homerScreen().moveAlert(work).navigationTitle("Reservation")
        .openSheet(item: $draft) { ReservationEditor(work: work, draft: $0) }
        .openSheet(item: $page) { selection in
            if let id = sourceID { OriginalPDFSheet(work: work, documentID: id, page: selection.id) }
        }
    }

    private func details(_ row: Reservation) -> some View {
        let board = work.board
        let t = row.value.terms
        return VStack(alignment: .leading, spacing: 10) {
            HomerEyebrow(title: "Recorded " + row.occurredAt.formatted(date: .abbreviated, time: .shortened))
            Text(t.vendor).font(HomerTheme.heading)
            ForEach(t.details.dropFirst(), id: \.0) { pair in DetailPair(name: pair.0, value: pair.1) }
            if let id = row.value.documentId {
                if let pdf = board.documents.first(where: { $0.id == id }) {
                    OriginalPDFButton(work: work, document: pdf)
                    let pointers = board.entries.first { $0.streamId == row.id }?.provenance
                        .filter { $0.source.kind == .document && $0.source.id == id.uuidString }
                        .compactMap { $0.source.locator } ?? []
                    if !pointers.isEmpty {
                        DisclosureGroup("Field sources") {
                            ForEach(Array(pointers.enumerated()), id: \.offset) { _, pointer in
                                if let number = pointer.page {
                                    Button((pointer.section ?? "Original") + " · page \(number)") {
                                        sourceID = id
                                        page = .init(id: number)
                                    }.frame(minHeight: 44)
                                }
                            }
                        }
                    }
                } else { Label("Source PDF no longer available", systemImage: "doc.badge.ellipsis") }
            } else if board.reviewedLines(for: row.id).isEmpty {
                Text("From household entries").font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            } else { MessagePointers(board: board, entry: row.id) }
        }.homerSurface()
    }
}
