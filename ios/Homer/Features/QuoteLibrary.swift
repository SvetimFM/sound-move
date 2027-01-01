import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

struct QuoteLibrary: View {
    @Environment(AppEnvironment.self) private var environment
    let work: MoveWorkspace
    private var move: MoveProjection { work.board.move }
    private var documents: [DocumentProjection] { work.board.documents }
    @State private var isImportingFile = false
    @State private var isShowingFileImporter = false
    @State private var importError: String?

    var body: some View {
        quotesSection
            .fileImporter(isPresented: $isShowingFileImporter, allowedContentTypes: [.pdf]) { handleFileImporterResult($0) }
            .alert("Couldn't read that document", isPresented: .constant(importError != nil), presenting: importError) { _ in
                Button("OK") { importError = nil }
            } message: { Text($0) }
    }

    private var quotesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Original documents", detail: "Keep a quote, reservation, agreement or bill of lading. Read labeled lines on this device. Online analysis is optional.")

            if !environment.onlineAvailable {
                OnlineToolsLink(manual: "Read a PDF here or enter the agreement by hand.")
            }
            SharedFileButton(work: work)

            if documents.isEmpty && !isImportingFile {
                Text("Add a PDF to check the price, dates and service against the original.")
                    .font(.subheadline)
                    .foregroundStyle(HomerTheme.secondaryInk)
            }

            // A VStack, not an HStack: at the largest accessibility text sizes either label can
            // grow wide enough that two side-by-side bordered buttons would overflow the screen.
            VStack(alignment: .leading, spacing: HomerTheme.Space.small) {
                Button {
                    isShowingFileImporter = true
                } label: {
                    Label("Add a PDF", systemImage: "doc.badge.plus")
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(isImportingFile)

                PaperScanButton(work: work)
                    .disabled(isImportingFile)

                // Phase 2a (docs/briefs/phase-2a-compare-quotes.md): "'Compare quotes' opens from
                // move home's quotes section when there are two or more quotes" - counted by
                // `kind == .quote` (a document still waiting on its classification answer, or
                // classified as something else, isn't one of "the move's quotes" yet), the same
                // filter `AppEnvironment.quoteComparisonInputs` applies.
                if quoteDocumentCount >= 2 {
                    NavigationLink(destination: QuoteComparisonView(moveId: move.id)) {
                        Label("Compare quotes", systemImage: "square.split.2x1")
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                }
            }

            ForEach(documents, id: \.id) { document in
                DocumentReviewRow(work: work, document: document)
            }

            if isImportingFile {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Saving your PDF\u{2026}")
                        .foregroundStyle(HomerTheme.secondaryInk)
                }
            }
        }
    }

    private var quoteDocumentCount: Int {
        documents.count { $0.kind == .quote }
    }

    private func handleFileImporterResult(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled {
                importError = DocumentImportIssue.source.errorDescription
            }
            return
        }
        let session = environment.importSession
        let target = SharedDestination(work.board)
        Task {
            isImportingFile = true
            defer { isImportingFile = false }
            do {
                let data = try await DocumentInbox.readSelection(url)
                guard session == environment.importSession, target.matches(work.board) else {
                    throw DocumentImportIssue.changed
                }
                try work.saveStatus.requireCurrent()
                _ = try await environment.importDocument(data: data, moveId: target.move.id, channel: .fileImport)
                work.documentSaved()
            } catch {
                importError = Self.friendlyImportErrorMessage(error)
            }
        }
    }

    private static func friendlyImportErrorMessage(_ error: Error) -> String {
        if let issue = error as? DocumentImportIssue, let detail = issue.errorDescription { return detail }
        if let read = error as? DocumentTextExtractor.ExtractionError { return read.importReason.explanation }
        return "Check access to the original PDF and reopen it in Files. You can also enter the terms by hand."
    }

}
