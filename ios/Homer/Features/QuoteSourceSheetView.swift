import HomerContracts
import HomerData
import HomerDomain
import PDFKit
import SwiftUI

/// "Every fact is tappable, opening a source sheet with a PDFView at the right page and the span
/// highlighted (PDFKit `findString` with the raw quote; fall back to showing the quoted text)"
/// (docs/briefs/phase-1b-ios-quote-flow.md). Also where an unverified fact ("Check this") is
/// confirmed or corrected.
struct QuoteSourceSheetView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.dismiss) private var dismiss

    let documentId: UUID
    let factPath: String
    let displayTitle: String
    var expectedCount: InventorySourceRow? = nil
    var expectedFigure: QuoteFigure? = nil
    var expectedReview: QuoteReview? = nil
    @State private var figure: QuoteFigure?
    @State private var review: QuoteReview?
    @State private var changed = false
    private var candidate: Proposal.Candidate? {
        expectedCount == nil ? review?.proposal?.candidates.first { $0.factPath == factPath } : nil
    }
    private var appointment: QuoteSchedule.Row? {
        guard let stop = QuoteStop(rawValue: factPath) else { return nil }
        return review?.schedule[stop]
    }
    private var span: HomerContracts.Span? {
        if let appointment { return appointment.source }
        if let figure {
            guard let quote = figure.quote, !quote.isEmpty, let page = figure.page,
                  page > 0, page <= (review?.document.pageCount ?? 0) else { return nil }
            return .init(page:page,quote:quote)
        }
        return expectedCount?.span ?? QuoteCardView.span(for: factPath, in: review?.document.quoteExtraction)
            ?? QuoteCardView.syntheticSpan(from: candidate)
    }

    @State private var pdfDocument: PDFDocument?
    @State private var foundSelection: PDFSelection?
    @State private var couldNotOpenDocument = false
    @State private var dateForm = QuoteScheduleForm()
    @State private var visiblePage: Int?
    @State private var discardDates = false
    @State private var isEditing = false
    @State private var editedValue: String = ""
    @State private var correctionErrorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    if changed {
                        Label("This reading is unavailable or has changed. Close and reopen the document.",
                              systemImage: "arrow.clockwise").padding()
                    } else if let review {
                        if let pdfDocument {
                            QuotePageReader(document: pdfDocument, citation: span?.page,
                                            selection: foundSelection, height: figure == nil && appointment == nil ? 470 : 310,
                                            viewedPage: appointment == nil ? nil : $visiblePage,
                                            householdPages: appointment?.markedPages ?? [])
                                .id(ObjectIdentifier(pdfDocument))
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                Label(couldNotOpenDocument ? "Couldn’t open this PDF" : "PDF unavailable on this device",
                                      systemImage: "doc.badge.ellipsis")
                                    .foregroundStyle(HomerTheme.warning)
                                Text("Compare any saved text with your original before recording a value.")
                                OriginalAction(app: environment, target: .pdf(documentId))
                            }
                            .font(.subheadline).padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if factPath != "lineItems" && (foundSelection == nil || expectedCount != nil || figure != nil || appointment != nil) {
                            fallbackQuoteText
                        }
                        if expectedCount != nil {
                            Text("Check the surrounding list, item description and exclusions. This line is separate from any comparison you save.")
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk).padding(.horizontal)
                        }
                        if factPath == "lineItems" {
                            QuotePriceListCheck(entries: review.figures, save: save)
                        } else if let figure {
                            QuoteFigureEditor(row: figure, save: save)
                        } else if let appointment {
                            QuoteScheduleEditor(review: review, stop: appointment.stop, form: $dateForm,
                                                shownPage: pdfDocument == nil ? nil : visiblePage, save: save)
                        } else if factPath == "valuation" {
                            ValuationEditor(review: review)
                        } else if let candidate, !candidate.verified {
                            reviewControls(for: candidate)
                        }
                    } else {
                        ProgressView("Checking this reading…").padding()
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .homerScreen()
            .navigationTitle(displayTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(dateForm.hasChanges ? "Cancel" : "Done") {
                        if dateForm.hasChanges && !changed { discardDates = true }
                        else { dismiss() }
                    }
                    .confirmationDialog("Discard the date edits?", isPresented: $discardDates, titleVisibility: .visible) {
                        Button("Discard edits", role: .destructive) { dismiss() }
                        Button("Keep editing", role: .cancel) {}
                    }
                }
            }
        }
        .interactiveDismissDisabled(dateForm.hasChanges && !changed)
        .task(id: environment.syncPassCount) { await loadAndLocateSpan() }
        .onChange(of: environment.fileRevision) {
            if pdfDocument == nil { Task { await loadAndLocateSpan() } }
        }
    }

    private var fallbackQuoteText: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let span {
                Label(appointment == nil ? "Cited on page \(span.page)" : "Earlier reading · page \(span.page)", systemImage: "doc.text")
                    .font(.caption)
                    .foregroundStyle(HomerTheme.secondaryInk)
                Text("\u{201C}\(span.quote)\u{201D}")
                    .font(.body)
                    .italic()
            } else {
                Text("No passage is available for this field. Check the original wording.")
                    .foregroundStyle(HomerTheme.secondaryInk)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func reviewControls(for candidate: Proposal.Candidate) -> some View {
        Divider()
        VStack(alignment: .leading, spacing: 12) {
            Label("Check this", systemImage: "exclamationmark.circle.fill")
                .font(.headline)
                .foregroundStyle(HomerTheme.warning)
            Text(ReviewReasonCopy.plainWords(candidate.reason))
                .font(.footnote)
                .foregroundStyle(HomerTheme.secondaryInk)

            if isEditing {
                if let options = Self.pickerOptions(for: factPath) {
                    Picker("Corrected value", selection: $editedValue) {
                        ForEach(options, id: \.value) { option in
                            Text(option.label).tag(option.value)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } else {
                    TextField("Corrected value", text: $editedValue)
                        .textFieldStyle(.roundedBorder)
                }
                if let correctionErrorMessage {
                    Label(correctionErrorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(HomerTheme.danger)
                }
                Button("Save correction") { saveCorrection(candidate: candidate) }
                    .buttonStyle(HomerPrimaryButtonStyle())
                Button("Cancel") {
                    isEditing = false
                    correctionErrorMessage = nil
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            } else {
                if let correctionErrorMessage {
                    Label(correctionErrorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(HomerTheme.danger)
                }
                Button("Confirm \u{201C}\(candidate.displayValue)\u{201D}") {
                    do {
                        try save(.confirm(candidate))
                        dismiss()
                    } catch {
                        correctionErrorMessage = Self.saveFailedMessage
                    }
                }
                .buttonStyle(HomerPrimaryButtonStyle())
                Button("Edit") {
                    editedValue = candidate.displayValue
                    correctionErrorMessage = nil
                    isEditing = true
                }
                .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding()
    }

    private func save(_ edit: QuoteEdit) throws {
        guard let review else { throw MoveInputError.reference }
        do { try environment.recordQuoteEdit(edit, for: review) }
        catch MoveInputError.reference {
            changed = true
            throw MoveInputError.reference
        }
    }

    private func saveCorrection(candidate: Proposal.Candidate) {
        let correctedValue = editedValue
        do {
            try save(.correct(candidate, correctedValue))
            dismiss()
        } catch {
            correctionErrorMessage = "Check the value and try saving again."
        }
    }

    private static let saveFailedMessage = "Couldn't save that. Try again."

    private static func pickerOptions(for factPath: String) -> [(value: String, label: String)]? {
        switch factPath {
        case "vendor.role":
            return [("carrier", "Carrier"), ("broker", "Broker")]
        case "quoteType":
            return [
                ("binding", "Binding estimate"), ("nonbinding", "Non-binding estimate"),
                ("binding_not_to_exceed", "Binding not-to-exceed"), ("hourly", "Hourly rate"),
            ]
        default:
            return nil
        }
    }

    @MainActor
    private func loadAndLocateSpan() async {
        guard !changed, let checked = try? environment.store.quoteReview(documentId),
              expectedCount?.current(checked.document) != false,
              expectedReview == nil || expectedReview == checked,
              review == nil || review == checked else {
            review = nil
            figure = nil
            pdfDocument = nil
            foundSelection = nil
            changed = true
            return
        }
        if expectedCount == nil, CommitPolicy.isFigure(factPath) {
            guard let current = checked.figures.figure(factPath),
                  expectedFigure == nil || current == expectedFigure else {
                review = nil
                figure = nil
                pdfDocument = nil
                foundSelection = nil
                changed = true
                return
            }
            figure = current
        }
        review = checked
        if pdfDocument != nil { return }
        switch environment.documentDisplayOutcome(documentId: documentId) {
        case .downloading:
            couldNotOpenDocument = false
            return
        case .couldNotOpen:
            couldNotOpenDocument = true
            pdfDocument = nil
            foundSelection = nil
            return
        case .data(let data):
            couldNotOpenDocument = false
            guard let document = PDFDocument(data: data), !document.isLocked, document.pageCount > 0 else {
                couldNotOpenDocument = true
                return
            }
            pdfDocument = document

            guard let span, span.page >= 1, span.page <= document.pageCount,
                let page = document.page(at: span.page - 1)
            else {
                return
            }
            // Fix round 1 item 13: tries the raw quote, then its normalized form, then an
            // ASCII-punctuation-only variant, before giving up - a model's lightly-cleaned-up
            // transcription of a quote (straight quotes where the PDF has curly ones, or vice
            // versa) still finds its exact on-page selection rather than falling back to text-only.
            if expectedCount != nil || figure != nil || appointment != nil {
                foundSelection = AgreementSourceReader.uniqueSelection(span.quote, page: span.page, in: document)
            } else {
                foundSelection = SpanLocator.findSelection(for: span.quote, onPage: page, in: document)
            }
        }
    }
}

private struct ValuationEditor: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    let review: QuoteReview
    @State private var choice: ValuationType?
    @State private var checked = false
    @State private var problem: String?
    @State private var stale = false

    private let choices: [ValuationType] = [.releasedValue, .fullValue, .other, .unknown]

    private func label(_ value: ValuationType) -> String {
        switch value {
        case .releasedValue: "Released value · limit by weight"
        case .fullValue: "Full value protection"
        case .other: "Other written terms"
        default: "No clear choice · leave open"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Protection for loss or damage").font(.headline)
            if let suggestion = review.proposed {
                Text("Suggested reading · \(label(suggestion))")
                    .foregroundStyle(HomerTheme.secondaryInk)
            }
            if let current = review.recorded {
                Text("Your record · \(label(current))")
            }
            Text("Check for a marked or signed choice, including any later page. An option on a blank form or a rate for shipping by weight is not enough.")
            ProtectionButton()
            Text("What does this document show?").font(.subheadline.weight(.semibold))
            ForEach(choices, id: \.self) { value in
                Button {
                    choice = value
                    checked = false
                    problem = nil
                } label: {
                    HStack {
                        Image(systemName: choice == value ? "checkmark.circle.fill" : "circle")
                        Text(label(value)).multilineTextAlignment(.leading)
                    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityAddTraits(choice == value ? .isSelected : [])
                .accessibilityIdentifier("valuation.\(value.rawValue)")
            }
            Toggle("I checked this reading against the paperwork.", isOn: $checked)
                .disabled(choice == nil)
            Text("Saving records your reading in Sound Move. It does not sign a waiver, buy insurance or change an offer.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
            Button("Save my reading") {
                guard checked, let choice else { return }
                do {
                    try app.recordQuoteEdit(.valuation(choice), for: review)
                    dismiss()
                } catch MoveInputError.reference {
                    stale = true
                    problem = MoveInputError.reference.localizedDescription
                } catch {
                    problem = "Couldn’t save your reading. Reopen the document and check it again."
                }
            }
            .buttonStyle(HomerPrimaryButtonStyle())
            .disabled(stale || !checked || choice == nil || choice == review.recorded)
            .accessibilityIdentifier("valuation.save")
        }.padding()
    }
}
