import CoreTransferable
import HomerContracts
import HomerData
import HomerDomain
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

private struct PickedPaperPage: Transferable {
    let page: PaperScan.Page

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            Self(page: try await PaperScan.fromPicker(file.file))
        }
    }
}

struct PaperScanButton: View {
    let work: MoveWorkspace
    var initialKind: DocumentKind = .other
    @State private var session: PaperworkSession?
    @State private var changed = false
    @State private var saved: DocumentImportReceipt?
    @State private var showCopy = false

    var body: some View {
        Button {
            guard session == nil else { return }
            session = PaperworkSession(work.board, owner: work.app.household?.id, kind: initialKind)
            changed = session == nil
        } label: {
            Label("Photograph paperwork", systemImage: "doc.viewfinder").frame(minHeight: 44)
        }
        .accessibilityIdentifier("papers.open")
        .openSheet(item: $session) { session in
            PaperScanView(work: work, session: session) { saved = $0 }
        }
        .alert("Reopen this move to add paperwork", isPresented: $changed) {
            Button("OK", role: .cancel) {}
        }
        if let saved, work.board.documents.contains(where: { $0.id == saved.id }) {
            if saved.status != .kept {
                Text(saved.message).font(.subheadline)
            }
            Button { showCopy = true } label: {
                Label("View saved copy", systemImage: "checkmark.circle").frame(minHeight: 44)
            }
            .accessibilityIdentifier("papers.saved")
            .openSheet(isPresented: $showCopy) { OriginalPDFSheet(work: work, documentID: saved.id, page: 1) }
        }
    }
}

private struct PaperScanView: View {
    typealias Request = PaperworkSession.Request
    typealias Check = PaperworkSession.PageCheck
    let work: MoveWorkspace
    let session: PaperworkSession
    let onSaved: (DocumentImportReceipt) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var activity
    @State private var camera: Request?
    @State private var library = UUID()
    @State private var zoom: Check?
    @State private var job: Task<Void, Never>?
    @State private var discard = false
    @State private var failed = false
    @AccessibilityFocusState private var alertFocus: Bool
    @AccessibilityFocusState private var reading: UUID?

    private var current: Bool { session.current(work.board, owner: work.app.household?.id) }
    private var pages: [PaperScan.Page] { session.scan.pages }
    private var active: Bool { current && activity == .active }

    var body: some View {
        NavigationStack {
            Form {
                if current {
                    if let problem = session.notice {
                        Text(problem).foregroundStyle(HomerTheme.danger)
                            .accessibilityFocused($alertFocus)
                    }
                    stage
                } else if session.phase != .closed {
                    Text("This move has changed. Close this copy and reopen the move.")
                }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("Paperwork")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if pages.isEmpty { close() } else { discard = true }
                    }
                    .accessibilityIdentifier("papers.cancel")
                    .barButton(off: session.saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    switch session.phase {
                    case .checking, .ready:
                        Button("Edit pages") { edit() }.accessibilityIdentifier("papers.edit")
                    default: EmptyView()
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .opacity(activity == .active ? 1 : 0)
        .accessibilityHidden(activity != .active)
        .openCover(item: $camera) { request in cameraView(request) }
        .openSheet(item: $zoom) { page in magnified(page) }
        .alert("Discard unsaved pages?", isPresented: $discard) {
            Button("Keep editing", role: .cancel) {}
            Button("Discard pages", role: .destructive) { close() }
        }
        .alert("Couldn’t check this move", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: { Text("Check that this is the right move and try again.") }
        .onChange(of: activity) { _, next in
            if next == .background {
                cancelInput()
                discard = false
                failed = false
                session.pause()
            }
        }
        .onChange(of: current) { _, matches in
            if !matches, session.phase != .closed, !session.saving { close() }
        }
        .onChange(of: session.notice) { _, next in alertFocus = next != nil }
    }

    @ViewBuilder private var stage: some View {
        switch session.phase {
        case .pages: editor
        case .loading:
            ProgressView("Preparing pages…")
            Button("Stop") { edit() }.frame(minHeight: 44)
        case .preparing:
            ProgressView("Making your PDF…")
            Button("Stop") { edit() }.frame(minHeight: 44)
        case .checking(let page): review(page).id(page.id)
        case .ready(let choice): decision(choice)
        case .saving: ProgressView("Saving your copy…")
        case .paused:
            Section {
                Text("Your pages are still here. Check the copy again before saving.")
                Button("Return to unsaved pages") { session.resume() }
                    .buttonStyle(HomerPrimaryButtonStyle())
            }
        case .closed: EmptyView()
        }
    }

    private var editor: some View {
        Group {
            Section {
                Picker("Type", selection: Binding(get: { session.kind }, set: { session.select($0) })) {
                    ForEach([DocumentKind.other] + DocumentKind.allKnown.filter { $0 != .other }, id: \.self) {
                        Text(name($0)).tag($0)
                    }
                }
                if session.kind == .inventory {
                    Text("This saves a document. To add belongings, choose Scan a paper list in Rooms & inventory.")
                }
                if session.remaining > 0 {
                    Text("Cover private codes. Include all four corners of each page.")
                    sources
                } else {
                    Text("This copy has eight pages. Save it before starting another.")
                }
            } header: {
                Text("\(pages.count) of \(PaperScan.maximum) pages")
            } footer: {
                Text("Keep the original. Homer makes an image-only PDF. You choose whether to request online analysis separately.")
            }
            ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                pageTools(page, number: index + 1)
            }
            if !pages.isEmpty {
                Button("Review PDF") {
                    guard active, session.phase == .pages else { return }
                    job = Task {
                        guard !Task.isCancelled, activity != .background, current else { return }
                        await session.prepare()
                    }
                }
                .buttonStyle(HomerPrimaryButtonStyle())
                .accessibilityIdentifier("papers.review")
            }
        }
    }

    @ViewBuilder private var sources: some View {
        #if HOMER_REHEARSAL
        #if DEBUG && targetEnvironment(simulator)
        if practice {
            Button("Try two practice pages") {
                guard active, let request = session.start(.scanner) else { return }
                scan(ScannerExamples.practicePaperwork(), for: request)
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("papers.sample")
        } else {
            Text("Paperwork capture is off in rehearsal.")
        }
        #endif
        #else
        if DocumentCameraSheet.supported {
            Button { open(.scanner) } label: {
                Label("Scan document pages", systemImage: "doc.viewfinder").frame(minHeight: 44)
            }
            .accessibilityIdentifier("papers.scanner")
            Text("Scan up to \(session.remaining) more \(session.remaining == 1 ? "page" : "pages"). Review the edges before finishing in the camera.")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        }
        Button { open(.camera) } label: {
            Label("Photograph a page", systemImage: "camera").frame(minHeight: 44)
        }
        .accessibilityIdentifier("papers.camera")
        photoPicker(library)
        #endif
    }

private func pageTools(_ page: PaperScan.Page, number: Int) -> some View {
        Section("Page \(number)") {
            if let image = UIImage(data: page.image) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(width: 168, height: 168)
                    .rotationEffect(.degrees(90 * Double(page.quarterTurns)))
                    .frame(maxWidth: .infinity).frame(height: 172).clipped()
                    .accessibilityLabel("Page \(number), turned \(90 * page.quarterTurns) degrees clockwise")
            }
            Button("Rotate right") { session.edit(.rotate, page: page.id) }
                .frame(minHeight: 44)
                .accessibilityLabel("Rotate page \(number) right")
                .accessibilityIdentifier("papers.rotate.\(number)")
            if number > 1 {
                Button("Move page up") { session.edit(.earlier, page: page.id) }
                    .frame(minHeight: 44)
                    .accessibilityLabel("Move page \(number) to position \(number - 1)")
                    .accessibilityIdentifier("papers.up.\(number)")
            }
            Button("Remove page", role: .destructive) { session.edit(.remove, page: page.id) }
                .frame(minHeight: 44)
                .accessibilityLabel("Remove page \(number)")
                .accessibilityIdentifier("papers.remove.\(number)")
        }
    }

    private func review(_ page: Check) -> some View {
        Section {
            Text("Page \(page.number) of \(page.total)")
                .font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                .accessibilityFocused($reading, equals: page.id)
                .accessibilityIdentifier("papers.page.\(page.number)")
            if let image = session.picture {
                Image(image, scale: 1, label: Text("PDF preview of page \(page.number)"))
                    .resizable().scaledToFit()
                Button { zoom = page } label: {
                    Label("View full PDF", systemImage: "plus.magnifyingglass")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("papers.zoom")
                Text("Check the edges, small print and totals. Use Edit pages to replace a page or hide a private code.")
                Button("Page \(page.number) is readable and has no access codes") {
                    guard active, zoom == nil else { return }
                    session.confirm(page)
                }
                .buttonStyle(HomerPrimaryButtonStyle())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHint(page.number < page.total ? "Checks this page and opens the next one." : "Shows the save options.")
                .accessibilityIdentifier("papers.checked.\(page.number)")
            } else if session.notice == nil {
                ProgressView("Opening page \(page.number)…")
            } else {
                Button("Return to pages") { edit() }.frame(minHeight: 44)
            }
            if page.number > 1 {
                Button("Check page \(page.number - 1) again") { session.earlier(page) }.frame(minHeight: 44)
                    .accessibilityIdentifier("papers.previous")
            }
        }
        .task(id: page.id) {
            await session.display(page)
            if active && session.phase == .checking(page) && session.picture != nil { reading = page.id }
        }
    }

    private func magnified(_ page: Check) -> some View {
        NavigationStack {
            Group {
                if active, let bytes = session.preview(page) {
                    InMemoryPDF(data: bytes, page: page.number).id(page.id)
                }
            }
            .navigationTitle("PDF • \(page.total) \(page.total == 1 ? "page" : "pages")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { zoom = nil }.accessibilityIdentifier("papers.done")
                }
            }
        }
        .opacity(active ? 1 : 0).accessibilityHidden(!active)
    }

    private func decision(_ choice: UUID) -> some View {
        Section {
            Text("Keep this copy?").font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                .accessibilityFocused($reading, equals: choice)
                .onAppear { if session.notice == nil { reading = choice } }
            LabeledContent("Type", value: name(session.kind))
            LabeledContent("Pages checked", value: "\(pages.count)")
            LabeledContent("Move", value: route)
            if let days = OpeningDays.summary(pickup: work.board.pickup, delivery: work.board.delivery) {
                Label(days, systemImage: "calendar")
            }
            Text("Find the PDF in this move’s documents. Saving won’t add belongings or start online analysis. Keep your original.")
            Button("Save copy to this move") { save(choice) }
                .buttonStyle(HomerPrimaryButtonStyle())
                .accessibilityIdentifier("papers.save")
            Button("Check pages again") { session.recheck(choice) }
                .frame(minHeight: 44)
                .accessibilityIdentifier("papers.again")
        }
    }

    private var route: String {
        let from = work.board.origin?.address.city.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let to = work.board.destination?.address.city.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if from.isEmpty && to.isEmpty { return "Current move" }
        return "\(from.isEmpty ? "Origin" : from) → \(to.isEmpty ? "Destination" : to)"
    }

    private func name(_ kind: DocumentKind) -> String {
        switch kind {
        case .billOfLading: "Bill of lading"
        case .orderForService: "Order for service"
        case .rentalReservation: "Reservation"
        case .laborBooking: "Labor booking"
        case .other, .unrecognized: "Other paperwork"
        default: kind.rawValue.capitalized
        }
    }

    private func photoPicker(_ source: UUID) -> some View {
        PhotosPicker(selection: Binding<PhotosPickerItem?>(get: { nil }, set: { item in
            guard let item, library == source, activity != .background, current,
                  let request = session.start(.photos) else { return }
            library = UUID()
            load(request) {
                guard let result = try await item.loadTransferable(type: PickedPaperPage.self)
                else { throw PaperScan.Failure.unreadable }
                return [result.page]
            }
        }), matching: .images, preferredItemEncoding: .compatible) {
            Label("Add a photo", systemImage: "photo").frame(minHeight: 44)
        }
        .id(source)
        .accessibilityIdentifier("papers.photos")
    }

    private func open(_ source: PaperworkSession.Source) {
        guard active, camera == nil, let request = session.start(source) else { return }
        library = UUID()
        camera = request
    }

    @ViewBuilder private func cameraView(_ request: Request) -> some View {
        if request.source == .scanner {
            DocumentCameraSheet { result in
                guard accept(request) else { return }
                switch result {
                case .cancelled: session.fail(request)
                case .failed(let issue): session.fail(request, error: issue)
                case .scanned(let batch): scan(batch, for: request)
                }
            }
        } else {
            CameraCaptureView { data in
                guard accept(request) else { return }
                guard let data else { session.fail(request); return }
                load(request) { [try await PaperScan.prepare(data)] }
            }
            .ignoresSafeArea()
        }
    }

    private func accept(_ request: Request) -> Bool {
        guard camera == request, session.phase == .loading(request) else { return false }
        camera = nil
        guard activity != .background, current else { session.fail(request); return false }
        return true
    }

    private func scan(_ batch: DocumentCameraBatch, for request: Request) {
        load(request) { try await batch.paperwork(remaining: request.remaining) }
    }

    private func load(_ request: Request, pages: @escaping @MainActor () async throws -> [PaperScan.Page]) {
        job = Task {
            do {
                try Task.checkCancellation()
                let result = try await pages()
                try Task.checkCancellation()
                guard current, activity != .background else { session.fail(request); return }
                session.receive(result, for: request)
            } catch { session.fail(request, error: error) }
        }
    }

    private func cancelInput() {
        camera = nil
        library = UUID()
        zoom = nil
        job?.cancel()
        job = nil
    }

    private func edit() {
        guard active else { return }
        cancelInput()
        session.returnToPages(from: session.phase)
    }

    private func close() {
        guard !session.saving else { return }
        cancelInput()
        session.close()
        dismiss()
    }

    private func save(_ decision: UUID) {
        guard active, session.phase == .ready(decision) else { return }
        do {
            try work.saveStatus.requireCurrent()
            try work.refresh()
            let copy = try session.requestSave(decision, board: work.board, owner: work.app.household?.id)
            // A submitted write outlives interruption of the editor. The
            // receipt closes even if the workspace cannot refresh afterward.
            Task {
                do {
                    let receipt = try await work.app.keepPaperCopy(copy)
                    guard session.saved(copy.ticket) else { return }
                    work.documentSaved()
                    onSaved(receipt)
                    dismiss()
                } catch {
                    session.saveFailed(copy.ticket, error: error)
                    if !current { close() }
                }
            }
        } catch {
            if !current { close() } else { failed = true }
        }
    }

    #if DEBUG && HOMER_REHEARSAL && targetEnvironment(simulator)
    private var practice: Bool {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--homer-practice-paperwork") && args.contains("--homer-fake-gateway")
            && args.contains("--homer-fake-sync")
    }
    #endif
}
