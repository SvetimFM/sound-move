import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

struct AgreementButton: View {
    let work: MoveWorkspace
    var baseline: Offer?
    var saved: ((UUID) -> Void)? = nil
    @State private var justSaved: UUID?
    @State private var showing = false
    var body: some View {
        Button {
            showing = true
        } label: {
            Label(
                baseline == nil ? "Read an estimate or agreement" : "Check a new agreement",
                systemImage: "doc.text.magnifyingglass"
            ).frame(minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier(baseline == nil ? "agreement.open" : "agreement.compare")
        .openSheet(isPresented: $showing, onDismiss: {
            if let justSaved { saved?(justSaved) }
            justSaved = nil
        }) {
            AgreementIntake(work: work, baseline: baseline, saved: { justSaved = $0 })
        }
    }
}

private struct AgreementIntake: View {
    enum Input: Equatable {
        case selection(URL)
        case saved(UUID)
        case pasted
    }
    let work: MoveWorkspace
    let baseline: Offer?
    let saved: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Input?
    @State private var picking = false
    @State private var text = ""
    @State private var draft: OfferDraft?
    @State private var problem: String?
    @FocusState private var writing: Bool

    var body: some View {
        if let draft {
            OfferEditor(work: work, draft: draft, saved: saved)
        } else {
            NavigationStack {
                Form {
                    if let baseline {
                        Section("Compare with") {
                            Text(work.board.reference(baseline)).font(.headline)
                            Text("Only terms from the new copy will fill the form. Your plan stays as it is.")
                        }
                    }
                    if let problem {
                        Label(problem, systemImage: "doc.badge.ellipsis").foregroundStyle(HomerTheme.warning)
                    }
                    if selected != nil {
                        ProgressView("Reading on this device…")
                        Button("Stop reading") { selected = nil }
                    } else {
                        Section {
                            Button {
                                picking = true
                            } label: {
                                Label("Save a PDF and read it", systemImage: "doc.badge.plus").frame(minHeight: 44)
                            }
                            .accessibilityIdentifier("agreement.file")
                            if !work.board.documents.isEmpty {
                                DisclosureGroup("Choose a saved copy") {
                                    ForEach(Array(work.board.documents.enumerated()), id: \.element.id) { index, doc in
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text("PDF \(index + 1) · \(doc.pageCount) pages").font(.headline)
                                            Text(doc.receivedAt.formatted(date: .abbreviated, time: .shortened))
                                            OriginalPDFButton(work: work, document: doc).buttonStyle(.borderless)
                                            Button("Read PDF \(index + 1)") { selected = .saved(doc.id) }
                                                .buttonStyle(.bordered).frame(minHeight: 44)
                                        }
                                    }
                                }
                            }
                        } header: {
                            Text("From a document")
                        } footer: {
                            Text(
                                "A PDF you add stays in this move even if you cancel review. It can sync with iCloud. Leave out access codes and payment credentials. Reading here uses no online analysis."
                            )
                        }
                        Section("Or paste the relevant lines") {
                            Text(
                                "Use one label per line, like “Total: $1,250” or “Pickup: June 17, 2027”. Omit addresses and private details."
                            )
                            TextEditor(text: $text)
                                .frame(minHeight: 112).autocorrectionDisabled().writingToolsBehavior(.disabled)
                                .textInputAutocapitalization(.never).privacySensitive().focused($writing)
                                .accessibilityIdentifier("agreement.text").accessibilityLabel(
                                    "Estimate or agreement lines")
                            Button("Check pasted terms") {
                                writing = false
                                selected = .pasted
                            }
                            .disabled(text.isEmpty || text.utf8.count > 200_000)
                            .frame(minHeight: 44).accessibilityIdentifier("agreement.read")
                            if text.utf8.count > 200_000 {
                                Text("Choose a shorter selection under 200 KB.").foregroundStyle(HomerTheme.warning)
                            }
                            Text(
                                "Homer discards the full selection. A saved offer keeps the values you review and line numbers for unchanged suggestions."
                            )
                            .font(.footnote)
                        }
                        Section {
                            Button("Enter terms by hand") {
                                open(nil, document: nil)
                            }.frame(minHeight: 44)
                        }
                    }
                }
                .scrollDismissesKeyboard(.interactively).scrollContentBackground(.hidden).homerScreen()
                .navigationTitle("Check the fine print").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            selected = nil
                            dismiss()
                        }
                    }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Hide keyboard") { writing = false }
                    }
                }
                .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf]) { result in
                    switch result {
                    case .success(let url): selected = .selection(url)
                    case .failure: problem = "Couldn’t open that selection. Try a different PDF or paste the terms."
                    }
                }
                .task(id: selected) {
                    if let selected { await read(selected) }
                }
            }
        }
    }

    private func open(_ reading: OfferReading?, document: DocumentProjection?) {
        text = ""
        draft = OfferDraft(
            documentID: document?.id, baseline: baseline, terms: reading?.terms,
            kind: baseline == nil ? .estimate : .proposed, reading: reading,
            readingDigest: document?.sha256)
    }

    @concurrent private static func analyze(_ string: String) async throws -> OfferReading {
        try Task.checkCancellation()
        return try OfferReading(pasted: string)
    }

    private func read(_ input: Input) async {
        problem = nil
        defer { if !Task.isCancelled { selected = nil } }
        do {
            let id: UUID
            switch input {
            case .pasted:
                let result = try await Self.analyze(text)
                try Task.checkCancellation()
                try work.refresh()
                guard selected == input else { return }
                open(result, document: nil)
                return
            case .selection(let url):
                let bytes = try await DocumentInbox.readSelection(url)
                try Task.checkCancellation()
                guard selected == input else { return }
                id = try await work.app.importDocument(data: bytes, moveId: work.board.move.id, channel: .fileImport)
            case .saved(let documentID): id = documentID
            }
            try Task.checkCancellation()
            try work.refresh()
            guard let original = work.board.documents.first(where: { $0.id == id }),
                original.moveId == work.board.move.id, original.householdId == work.board.move.householdId
            else { throw MoveInputError.reference }
            switch work.app.documentDisplayOutcome(documentId: id) {
            case .data(let bytes):
                let result = try await LocalAgreementReview.read(bytes, expectedSHA256: original.sha256)
                try Task.checkCancellation()
                try work.refresh()
                guard selected == input else { return }
                guard work.board.documents.contains(where: { $0.id == id && $0.sha256 == original.sha256 }) else {
                    throw MoveInputError.reference
                }
                open(result, document: original)
            case .downloading: problem = "Open the saved PDF to check for a local copy, or enter terms by hand."
            case .couldNotOpen: problem = "Couldn’t open this PDF. Check the original and enter terms by hand."
            }
        } catch let issue as DocumentImportIssue {
            if !Task.isCancelled { problem = issue.errorDescription }
        } catch DocumentTextExtractor.ExtractionError.tooLong {
            if !Task.isCancelled {
                problem = "The PDF is too long to read. Paste a few lines or enter the terms by hand."
            }
        } catch {
            if !Task.isCancelled {
                problem = "Couldn’t read that copy. Check your move and try another copy or enter terms by hand."
            }
        }
    }
}

/// The same short questions on an unsaved review and a recorded comparison.
/// A draft is a separate, editable copy opened by the resident.
struct AgreementQuestions: View {
    let review: AgreementComparison
    var showsDraft = true
    @State private var showing = false
    var body: some View {
        ForEach(review.priorities) { question in
            VStack(alignment: .leading, spacing: 4) {
                Text(question.id.title).font(.headline)
                Text(question.reason)
                Text(question.ask).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            }.accessibilityElement(children: .combine)
        }
        if review.priorities.isEmpty {
            Text("Check the full wording, including fees, loss protection and who can change dates.")
        }
        if showsDraft {
            Button {
                showing = true
            } label: {
                Label("Draft a request for clarification", systemImage: "pencil.and.list.clipboard").frame(
                    minHeight: 44)
            }
            .buttonStyle(.bordered).accessibilityIdentifier("agreement.request")
            .openSheet(isPresented: $showing) { DraftSheet(title: "Clarify the terms", text: review.request) }
        }
    }
}

/// The reason lives with the reading. A rendered concern points to a
/// page only. Never pretend OCR line numbers index selectable PDF text.
struct PriceIssueLinks: View {
    let issues: [AgreementPriceIssue]
    let document: Bool
    @Binding var sourcePage: SourcePage?
    var body: some View {
        ForEach(issues) { issue in
            VStack(alignment: .leading, spacing: 6) {
                Label(issue.explanation, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("agreement.priceIssue.\(issue.field.rawValue)")
                if document, let page = issue.page {
                    Button("Check \(issue.field.rawValue.lowercased()) on page \(page)") {
                        sourcePage = SourcePage(id: page)
                    }.buttonStyle(.borderless).frame(minHeight: 44)
                }
            }
        }
    }
}

/// A correction may contain private text. Link to its page without
/// duplicating its words or treating a warning as a replacement date.
struct ScheduleConcernLinks: View {
    let issues: [ScheduleConcern]
    let document: Bool
    @Binding var sourcePage: SourcePage?

    var body: some View {
        ForEach(issues) { issue in
            VStack(alignment: .leading, spacing: 6) {
                Label(issue.explanation, systemImage: "calendar.badge.exclamationmark")
                    .foregroundStyle(HomerTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("agreement.dateIssue.\(issue.field.rawValue)")
                if document, let page = issue.pageToCheck {
                    Button("Review \(issue.field.label.lowercased()) on page \(page)") {
                        sourcePage = SourcePage(id: page)
                    }.buttonStyle(.borderless).frame(minHeight: 44)
                }
            }
        }
    }
}

struct AgreementHints: View {
    let reading: OfferReading
    let edited: MoveTerms?
    let message: Bool
    let document: Bool
    @Binding var sourcePage: SourcePage?

    var body: some View {
        Section(message ? "Filtered message lines" : "Read on this device") {
            if message { Text("Use the original to check each value. Record agreed terms separately once confirmed.") }
            Text(
                "Check the whole copy for omissions. Dates use US month/day/year, year-month-day or a month name with a year."
            )
            if reading.hints.isEmpty {
                Text("No supported labels found. Use the original to enter terms by hand.")
            } else {
                PriceIssueLinks(issues: reading.priceIssues, document: document, sourcePage: $sourcePage)
                ScheduleConcernLinks(issues: reading.dateIssues, document: document, sourcePage: $sourcePage)
                let unclear = reading.unresolved.filter { field in
                    !reading.priceIssues.contains { $0.field.rawValue == field.rawValue }
                        && !reading.dateIssues.contains { $0.field.label == field.rawValue }
                }
                if !unclear.isEmpty {
                    Label(
                        "Unclear in the original · " + unclear.map(\.rawValue).joined(separator: ", "),
                        systemImage: "exclamationmark.triangle"
                    ).foregroundStyle(HomerTheme.warning)
                }
                DisclosureGroup("Check labeled lines (\(reading.hints.count))") {
                    ForEach(reading.hints) { hint in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(hint.anchor.field.rawValue + " · " + hint.anchor.location).font(.headline)
                            Text(hint.excerpt).textSelection(.enabled)
                            if !hint.used {
                                Text("Left open for review").foregroundStyle(HomerTheme.warning)
                            } else if let edited, !hint.anchor.field.matches(edited, reading.terms) {
                                Text("Edited · this line won’t be cited").foregroundStyle(HomerTheme.secondaryInk)
                            }
                            if document, let page = hint.anchor.page {
                                Button("Open page \(page)") {
                                    sourcePage = SourcePage(id: page, excerpt: hint.excerpt)
                                }.buttonStyle(.borderless).frame(minHeight: 44)
                            }
                        }
                    }
                }
            }
            if !reading.passages.isEmpty {
                Text(
                    "Also check these passages in context. A mention alone doesn’t establish a fee or condition. Showing up to three examples per topic."
                ).font(.footnote)
                ForEach(reading.passages) { section in
                    DisclosureGroup("\(section.id.title) (\(section.count))") {
                        Text(section.id.ask).font(.headline)
                        ForEach(section.passages) { line in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(line.location).font(.caption)
                                Text(line.excerpt ?? "Check the full wording in the original.")
                                if document, let page = line.page {
                                    Button("Open page \(page)") {
                                        sourcePage = SourcePage(id: page, excerpt: line.excerpt)
                                    }.buttonStyle(.borderless).frame(minHeight: 44)
                                }
                            }
                        }
                    }
                }
            }
            if reading.skippedLongLines > 0 {
                Label("Some lines were too long. Review them in the original.", systemImage: "doc.text")
                    .foregroundStyle(HomerTheme.warning)
            }
        }.privacySensitive()
    }
}

struct RecordedTerms: View {
    let work: MoveWorkspace
    let offer: Offer

    var body: some View {
        let locations = work.board.agreementSources(for: offer.id)
        let values = offer.value.terms.fields(showYear: true)
        if offer.value.documentId != nil {
            Text(
                "Only unchanged suggestions from a saved copy can link to a specific line. Check other entries by hand."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
        ForEach(values, id: \.0) { field in
            VStack(alignment: .leading, spacing: 4) {
                DetailPair(name: field.0, value: field.1)
                if let key = OfferField(rawValue: field.0), let line = locations[key] {
                    AgreementCitation(work: work, line: line)
                }
            }
        }
    }
}

struct AgreementCitation: View {
    let work: MoveWorkspace
    let line: AgreementSource
    var label = "Check"
    @State private var showing: AgreementSource?
    var body: some View {
        Button {
            showing = line
        } label: {
            Label(label + " · " + line.location, systemImage: "doc.text.magnifyingglass")
                .font(.subheadline).frame(minHeight: 44)
        }
        .accessibilityLabel(label + " · " + line.field.rawValue + " · " + line.location)
        .openSheet(item: $showing) { frozen in
            OriginalPDFSheet(work: work, documentID: frozen.documentID, page: frozen.page, agreement: frozen)
        }
    }
}
