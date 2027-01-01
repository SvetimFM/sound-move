import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

/// This sheet has no write path. A finished comparison goes back into the
/// still-cancellable scope form. Pasted text and documents stay out of it.
struct OfferListView: View {
    let work: MoveWorkspace
    @Binding var draft: OfferScopeDraft
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var replace = false
    @State private var choosing = false
    @State private var replaceFromPhoto = false
    @State private var printed: PrintedListSession?
    @State private var earlier: String?
    @State private var returnedText: String?
    @AccessibilityFocusState private var photoFocus: Bool
    @State private var operation: Input?
    @State private var review: OfferListReview?
    @State private var issue: String?
    @FocusState private var typing: Bool
    @AccessibilityFocusState private var focusWarning: Bool

    private enum Input: Hashable {
        case readPDF, checked, paste
        case file(URL)

        var status: String {
            switch self {
            case .readPDF: "Reading pages on this device…"
            case .file: "Opening your file…"
            case .checked, .paste: "Comparing lines…"
            }
        }
    }

    var body: some View {
        NavigationStack {
            if let review {
                OfferLineChoices(
                    work: work, review: review, original: draft.originalList,
                    back: {
                        self.review = nil
                        issue = nil
                    }
                ) { checked in
                    try work.refresh()
                    draft = try checked.applying(to: draft, source: text, board: work.board)
                    dismiss()
                }
            } else {
                source
            }
        }
        .privacySensitive()
        .openCover(item: $printed, onDismiss: {
            earlier = nil
            if !draft.isCurrent(work.board) {
                issue = OfferRowProblem.stale.message
            } else if returnedText != nil {
                photoFocus = true
            }
        }) { page in
            PrintedListScreen(work: work, session: page, offerTarget: {
                accepts(page) ? draft : nil
            }) { result in
                guard accepts(page) else {
                    issue = OfferRowProblem.stale.message
                    return
                }
                // Text only. The comparison still requires Review lines,
                // application to the form and a separate save.
                returnedText = result
                text = result
            }
        }
    }

    private func accepts(_ page: PrintedListSession) -> Bool {
        printed?.id == page.id && !choosing && operation == nil && review == nil &&
        earlier?.utf8.elementsEqual(text.utf8) == true &&
        work.app.household?.id == work.board.move.householdId
    }

    private func startPhoto() {
        guard operation == nil, !choosing, review == nil, printed == nil else { return }
        do {
            try work.refresh()
            guard let page = PrintedListSession(work.board, owner: work.app.household?.id, offer: draft)
            else { throw OfferRowError(.stale) }
            typing = false
            issue = nil
            earlier = text
            returnedText = nil
            printed = page
        } catch { issue = OfferRowProblem.stale.message }
    }

    private var source: some View {
        ScrollViewReader { proxy in
            Form {
                if let original = draft.originalList {
                    Section {
                        Button("Read the saved PDF") { begin(.readPDF) }
                            .accessibilityIdentifier("scope.pdf")
                        if !original.verified.isEmpty {
                            Button("Use \(original.verified.count) lines with checked sources") { begin(.checked) }
                                .accessibilityIdentifier("scope.sources")
                        }
                        if let note = original.caution {
                            Text(note).font(.footnote).foregroundStyle(HomerTheme.warning)
                        }
                        OriginalAction(app: work.app, target: .pdf(original.id))
                    } header: {
                        Text("On this offer")
                    } footer: {
                        Text(
                            "Read on this device. Only lines with a clear count can appear. Check the original for missed columns, scanning errors, exclusions and repeated totals."
                        )
                    }
                    .disabled(operation != nil)
                }

                Section {
                    Text(
                        "Use one line per item, like “2 × Chair” or “18 boxes”. For a table, keep only Item, Quantity and optional Room. Spanish headings also work."
                    )
                    Button {
                        if text.isEmpty { startPhoto() } else { replaceFromPhoto = true }
                    } label: {
                        Label("Scan the mover’s list", systemImage: "text.viewfinder")
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("scope.paper")
                    .confirmationDialog(
                        "Replace these lines if you confirm the photo?", isPresented: $replaceFromPhoto, titleVisibility: .visible
                    ) {
                        Button("Open the photo tools") { startPhoto() }
                        Button("Keep typing", role: .cancel) {}
                    }
                    Button("Open a text file or spreadsheet export") {
                        if text.isEmpty { choosing = true } else { replace = true }
                    }
                    if returnedText != nil && printed == nil {
                        Text("Your checked lines are below. Choose Review lines to compare them. No counts have been applied.")
                            .foregroundStyle(HomerTheme.secondaryInk)
                            .accessibilityFocused($photoFocus)
                            .accessibilityIdentifier("scope.returned")
                            .id("offer-photo")
                    }
                    TextEditor(text: $text)
                        .focused($typing)
                        .writingToolsBehavior(.disabled)
                        .privacySensitive()
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .frame(minHeight: 132)
                        .accessibilityLabel("Counts from the offer")
                        .accessibilityIdentifier("scope.text")
                        .onChange(of: text) { _, value in
                            issue = nil
                            if value != returnedText { returnedText = nil }
                        }
                    Button("Review lines") { begin(.paste) }
                        .disabled(text.isEmpty)
                        .accessibilityIdentifier("scope.lines")
                } header: {
                    Text(draft.originalList == nil ? "Counts from this offer" : "Or use a photo, text or file")
                } footer: {
                    Text(
                        "TXT, CSV or TSV in UTF-8. Up to 100,000 bytes, 500 entries and 300 characters per line. Remove addresses, contact info and access codes. This text is discarded when you close this sheet."
                    )
                }
                .disabled(operation != nil)

                if let operation {
                    Section {
                        ProgressView(operation.status)
                        Button("Stop reading", role: .cancel) { self.operation = nil }
                    }.id("status")
                } else if let issue {
                    Section {
                        Label(issue, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(HomerTheme.warning)
                            .accessibilityFocused($focusWarning)
                            .onAppear { focusWarning = true }
                    }.id("status")
                }
            }
            .scrollContentBackground(.hidden).homerScreen().scrollDismissesKeyboard(.interactively)
            .onChange(of: printed?.id) { _, next in
                if next == nil && returnedText != nil { proxy.scrollTo("offer-photo", anchor: .center) }
            }
            .onChange(of: issue) { _, warning in
                if warning != nil { proxy.scrollTo("status", anchor: .center) }
            }
            .onChange(of: operation) { _, new in
                if new != nil { proxy.scrollTo("status", anchor: .center) }
            }
        }
        .navigationTitle("The mover’s list").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    operation = nil
                    dismiss()
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typing = false }
            }
        }
        .task(id: operation) {
            if let operation { await read(operation) }
        }
        .fileImporter(
            isPresented: $choosing, allowedContentTypes: [.plainText, .commaSeparatedText, .tabSeparatedText]
        ) { result in
            do { begin(.file(try result.get())) } catch {
                if (error as? CocoaError)?.code != .userCancelled { issue = OfferListView.fileMessage }
            }
        }
        .confirmationDialog("Replace these lines with a file?", isPresented: $replace, titleVisibility: .visible) {
            Button("Choose a file") { choosing = true }
            Button("Keep typing", role: .cancel) {}
        }
    }

    private static let fileMessage =
        "Choose a UTF-8 TXT, CSV or TSV file up to 100,000 bytes, or paste the inventory rows."

    private func begin(_ input: Input) {
        guard operation == nil, printed == nil else { return }
        typing = false
        issue = nil
        returnedText = nil
        operation = input
    }

    @concurrent private static func file(_ url: URL) async throws -> String {
        let text = try RoomListReader(url).text
        guard text.utf8.count <= 100_000 else { throw OfferRowError(.size) }
        return text
    }

    @concurrent private static func lines(_ text: String?, draft: OfferScopeDraft) async throws -> OfferListReview {
        try Task.checkCancellation()
        if let text { return try OfferListReview(text, draft: draft) }
        return try OfferListReview(printed: draft)
    }

    private func read(_ input: Input) async {
        defer { if !Task.isCancelled && operation == input { operation = nil } }
        do {
            if case .file(let url) = input {
                let raw = try await Self.file(url)
                guard !Task.isCancelled, operation == input else { return }
                text = raw
                return
            }
            try work.refresh()
            guard draft.isCurrent(work.board) else { throw OfferRowError(.stale) }
            let proposed: OfferListReview
            if input == .readPDF {
                guard let original = draft.originalList,
                    case .data(let data) = work.app.documentDisplayOutcome(documentId: original.id)
                else {
                    issue =
                        "Couldn’t open this copy. Check or restore the file, paste a few lines or enter counts by hand."
                    return
                }
                proposed = try await LocalAgreementReview.inventory(data, draft: draft)
            } else {
                proposed = try await Self.lines(input == .paste ? text : nil, draft: draft)
            }
            guard !Task.isCancelled, operation == input else { return }
            try work.refresh()
            guard draft.isCurrent(work.board) else { throw OfferRowError(.stale) }
            review = proposed
        } catch {
            guard !Task.isCancelled, operation == input else { return }
            if case .file = input {
                issue = Self.fileMessage
            } else if let rowError = error as? OfferRowError {
                if input == .readPDF && (rowError.problem == .empty || rowError.problem == .rows) {
                    issue =
                        "The PDF needs between 1 and 500 readable count lines. Paste a shorter section or enter counts by hand."
                } else {
                    issue = rowError.errorDescription
                }
            } else if input == .readPDF {
                issue =
                    "Check your original. Use a readable PDF up to 1,000 pages and 200,000 characters, or paste a few lines."
            } else {
                issue = OfferRowProblem.stale.message
            }
        }
    }
}
