import HomerContracts
import HomerData
import HomerDomain
import PDFKit
import SwiftUI

struct DocumentReviewRow: View {
    let work: MoveWorkspace
    let document: DocumentProjection
    @State private var draft: OfferDraft?
    @State private var reading = false
    @State private var confirmingDelete = false
    @State private var confirmingNetwork = false
    @State private var proposedSettings: OnlineSettings?
    private var allowing: Bool { work.app.onlineSettings?.allows(document.id) == true }
    @State private var requesting = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text("\(document.pageCount) pages · \(document.receivedAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.headline)
            if document.channel == .paperCopy {
                Text("Photo copy · keep the original paperwork").font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            OriginalPDFButton(work: work, document: document)
            ReservationReaderButton(work: work, document: document)
            Button { reading = true } label: {
                Label("Read mover terms on this device", systemImage: "doc.text.viewfinder").frame(minHeight: 44)
            }.buttonStyle(.bordered).disabled(reading)
            if reading {
                ProgressView("Checking labeled lines and visible prices…")
                Button("Cancel reading") { reading = false }.frame(minHeight: 44)
            }
            if document.quoteExtraction != nil || document.kind != nil || allowing {
                QuoteCardView(document: document, board: work.board, app: work.app).id(allowing)
            }
            if requesting { ProgressView("Requesting online analysis…") }
            if allowing {
                Button("Turn off future online processing") { setNetwork(false) }.frame(minHeight: 44)
                if work.app.onlineTools.canRetry(document.id) && !requesting && document.quoteExtraction == nil && (document.kind == nil || document.kind == .quote) {
                    Button("Retry online review") { requesting = true }.frame(minHeight: 44)
                }
            } else if work.app.onlineAvailable && document.quoteExtraction == nil && (document.kind == nil || document.kind == .quote) {
                if work.app.onlineSettings?.needsReview.contains(document.id) == true {
                    Text("Online review is off for this PDF. Check who receives the text before allowing another request.")
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
                Button("Optional online quote analysis") {
                    proposedSettings = work.app.onlineSettings
                    confirmingNetwork = true
                }.frame(minHeight: 44)
            }
            if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
            Button("Delete PDF", role: .destructive) { confirmingDelete = true }.frame(minHeight: 44)
        }
        .openSheet(item: $draft) { OfferEditor(work: work, draft: $0) }
        .onChange(of: allowing) { _, allowed in
            if !allowed { requesting = false }
        }
        .task(id: requesting) {
            guard requesting else { return }
            await work.app.retryProcessing(documentId: document.id)
            guard !Task.isCancelled else { return }
            requesting = false
            try? work.refresh()
        }
        .task(id: reading) {
            guard reading else { return }
            defer { if !Task.isCancelled { reading = false } }
            problem = nil
            do {
                guard case .data(let data) = work.app.documentDisplayOutcome(documentId: document.id) else { throw MoveInputError.reference }
                let result = try await LocalAgreementReview.read(data, expectedSHA256: document.sha256)
                try Task.checkCancellation()
                try work.refresh()
                guard work.board.documents.contains(where: { $0.id == document.id && $0.sha256 == document.sha256 }) else { throw MoveInputError.reference }
                draft = OfferDraft(documentID: document.id, terms: result.terms, reading: result, readingDigest: document.sha256)
            } catch {
                if !Task.isCancelled { problem = "Couldn’t read the PDF on this device. Check the download or enter terms by hand." }
            }
        }
        // An alert, since iOS leaves the refusal out of a confirmation dialog.
        .alert("Allow online review for this document?", isPresented: $confirmingNetwork) {
            Button(AppEnvironment.usesSampleGateway ? "Allow practice review" : "Allow and analyze") { setNetwork(true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(OnlineDisclosure.document.message(practice: AppEnvironment.usesSampleGateway))
        }
        .confirmationDialog("Delete this PDF on synced devices?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete document", role: .destructive) {
                do {
                    try work.record(.removal, sync: false) { try work.app.removeDocument(document) }
                } catch { problem = "Couldn’t delete this document. Try again." }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This also removes its extracted fields. Offers and reservations you recorded separately remain in your move. Delete those separately if needed.")
        }
    }

    private func setNetwork(_ allowed: Bool) {
        do {
            if allowed && proposedSettings == nil { throw OnlineAccessError.unavailable }
            try work.app.allowDocumentNetwork(allowed, for: document.id, from: proposedSettings)
            proposedSettings = nil
            requesting = allowed
            problem = nil
        } catch { problem = "Couldn’t change the processing preference." }
    }
}

struct SourcePage: Identifiable {
    let id: Int
    var excerpt: String?
}

struct OriginalPDFButton: View {
    let work: MoveWorkspace
    let document: DocumentProjection
    @State private var showing = false
    var body: some View {
        Button { showing = true } label: {
            Label(document.channel == .paperCopy ? "View photo copy" : "View original PDF", systemImage: "doc.text").frame(minHeight: 44)
        }.openSheet(isPresented: $showing) {
            OriginalPDFSheet(work: work, documentID: document.id, page: 1)
        }
    }
}

struct OriginalPDFSheet: View {
    let work: MoveWorkspace
    let documentID: UUID
    let page: Int
    var excerpt: String?
    var digest: String?
    var agreement: AgreementSource?
    @Environment(\.dismiss) private var dismiss

    private var current: Bool {
        guard let document = work.board.documents.first(where: { $0.id == documentID }),
              document.householdId == work.board.move.householdId, document.moveId == work.board.move.id,
              digest == nil || document.sha256 == digest else { return false }
        if let agreement {
            return agreement.documentID == documentID && agreement.page == page && agreement.current(on: work.board)
        }
        return true
    }

    var body: some View {
        NavigationStack {
            SavedPDFContents(app: work.app, documentID: documentID, page: page,
                             available: current, excerpt: excerpt, agreement: agreement)
                .privacySensitive()
                .navigationTitle("Saved PDF")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct SavedPDFContents: View {
    let app: AppEnvironment
    let documentID: UUID
    let page: Int
    let available: Bool
    var excerpt: String?
    var agreement: AgreementSource?
    @State private var outcome: DocumentDisplayOutcome?

    var body: some View {
        Group {
            if !available {
                ContentUnavailableView("Document unavailable", systemImage: "doc")
            } else {
                switch outcome {
                case .data(let bytes):
                    if agreement != nil || excerpt != nil {
                        AgreementPageView(data: bytes, page: page, hint: excerpt, source: agreement)
                    } else {
                        InMemoryPDF(data: bytes, page: page)
                    }
                case .downloading, .couldNotOpen:
                    ContentUnavailableView {
                        Label("Can’t open this copy here", systemImage: "lock.doc")
                    } description: {
                        Text("Check for a local copy, request a replacement or choose the original PDF in Files.")
                    } actions: {
                        OriginalAction(app: app, target: .pdf(documentID))
                        Button("Check again") { outcome = app.documentDisplayOutcome(documentId: documentID) }
                            .frame(minHeight: 44)
                    }
                case nil: ProgressView("Opening PDF…")
                }
            }
        }
        .task(id: available) { outcome = available ? app.documentDisplayOutcome(documentId: documentID) : nil }
        .onChange(of: app.fileRevision) {
            if available { outcome = app.documentDisplayOutcome(documentId: documentID) }
        }
    }
}

/// Keep internal page navigation. Do not open a payment link, web browser
/// or another file when someone taps an untrusted PDF.
final class ReadingPDFView: PDFView, PDFViewDelegate {
    static func reader() -> ReadingPDFView {
        let view = ReadingPDFView()
        view.delegate = view
        view.autoScales = true
        return view
    }

    override func perform(_ action: PDFAction) {
        guard let target = DocumentNavigation.destination(for: action, in: document) else { return }
        go(to: target)
    }

    nonisolated func pdfViewWillClick(onLink sender: PDFView, with url: URL) {}
}

/// Read from the verified bytes without writing an unencrypted temporary copy.
struct InMemoryPDF: UIViewRepresentable {
    let data: Data
    let page: Int
    func makeUIView(context: Context) -> PDFView {
        let view = ReadingPDFView.reader()
        view.document = PDFDocument(data: data)
        if page > 1, let target = view.document?.page(at: page - 1) { view.go(to: target) }
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}

/// Only the original remains durable. When reopening an exact line after
/// saving, confirm the typed value again before offering a highlight.
private struct AgreementPageView: View {
    let data: Data
    let page: Int
    let hint: String?
    let source: AgreementSource?
    @State private var loaded: Reading?
    @State private var failed = false
    @State private var showingLine = false

    struct Reading {
        let document: PDFDocument
        let line: String?
        let selection: PDFSelection?
    }

    var body: some View {
        if failed {
            ContentUnavailableView("Couldn’t verify this page", systemImage: "doc.badge.ellipsis",
                                   description: Text("Check the original separately."))
        } else if let loaded {
            let location = source?.location ?? "Page \(page)"
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(location).font(.headline)
                    Spacer()
                    if loaded.line != nil {
                        Button("Read line") { showingLine = true }.frame(minHeight: 44)
                    }
                }.padding(.horizontal)
                if loaded.selection == nil {
                    Text(loaded.line == nil
                        ? "Couldn’t confirm the old line. Check the page by hand."
                        : "No unique, selectable match. Check the page by hand.")
                        .font(.footnote).foregroundStyle(HomerTheme.warning).padding(.horizontal)
                }
                AgreementPDF(document: loaded.document, page: page, selection: loaded.selection)
            }
            .openSheet(isPresented: $showingLine) {
                NavigationStack {
                    ScrollView {
                        Text(loaded.line ?? "").textSelection(.enabled).homerContent()
                    }.navigationTitle(source?.field.rawValue ?? location)
                        .toolbar { ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showingLine = false }
                        }}
                }.privacySensitive()
            }
        } else {
            ProgressView("Checking the original…").task {
                var target = hint
                if let source {
                    do {
                        target = try await AgreementSourceReader.line(source, in: data)
                    } catch is MoveInputError {
                        if !Task.isCancelled { failed = true }
                        return
                    } catch {
                        // OCR or text extraction is unavailable. The verified
                        // original can still be inspected without a highlight.
                        target = nil
                    }
                }
                guard !Task.isCancelled else { return }
                guard let doc = PDFDocument(data: data), page > 0, page <= doc.pageCount else {
                    failed = true
                    return
                }
                let selection = target.flatMap { AgreementSourceReader.uniqueSelection($0, page: page, in: doc) }
                loaded = Reading(document: doc, line: target, selection: selection)
            }
        }
    }
}

private struct AgreementPDF: UIViewRepresentable {
    let document: PDFDocument
    let page: Int
    let selection: PDFSelection?

    func makeUIView(context: Context) -> PDFView { ReadingPDFView.reader() }

    func updateUIView(_ view: PDFView, context: Context) {
        // Set the initial position once. A resident can scroll and zoom to
        // see the surrounding text without a state refresh resetting it.
        guard view.document !== document, let target = document.page(at: page - 1) else { return }
        view.document = document
        view.go(to: target)
        if let selection {
            view.setCurrentSelection(selection, animate: false)
            view.highlightedSelections = [selection]
            view.scrollSelectionToVisible(nil)
        }
    }
}
