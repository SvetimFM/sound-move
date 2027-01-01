import Foundation
import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

struct ReadMessageButton: View {
    var work: MoveWorkspace?
    var preferBooking = false
    @State private var reading = false

    var body: some View {
        Button { reading = true } label: {
            Label(preferBooking ? "Open or paste a confirmation" : "Open or paste a message", systemImage: "text.bubble")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("message.open")
        .openSheet(isPresented: $reading) { ReadMessage(work: work, preferBooking: preferBooking) }
    }
}

private struct ReadMessage: View {
    @Environment(\.dismiss) private var dismiss
    let work: MoveWorkspace?
    let preferBooking: Bool
    @State private var text = ""
    @State private var reviewing: IncomingMessage?
    @State private var picking = false
    @State private var busy = false
    @State private var problem: String?
    @FocusState private var writing: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    if let reviewing {
                        MessageReview(work: work, message: reviewing, preferBooking: preferBooking)
                        Button("Read a different message") { self.reviewing = nil }.frame(minHeight: 44)
                    } else {
                        HomerSectionHeading(title: "Check the current terms",
                                            detail: "Choose a plain text or .eml file, or paste the relevant lines. Leave out names of people, addresses, access codes, payment details and earlier replies.")
                        Button { picking = true } label: {
                            Label("Choose a message file", systemImage: "doc").frame(minHeight: 44)
                        }.buttonStyle(.bordered).disabled(busy)
                        VStack(alignment: .leading, spacing: 8) {
                            HomerEyebrow(title: "Or paste a selection")
                            Text(preferBooking ? "Try separate lines like “Service: truck” and “Return date: 2028-03-02”." :
                                    "Try separate lines like “Company: Example Van Lines”, “Total: $1,250” or “Pickup: 2028-02-29”.")
                                .font(.subheadline)
                            TextEditor(text: $text)
                                .frame(minHeight: 140).scrollContentBackground(.hidden).homerSurface()
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .writingToolsBehavior(.disabled).focused($writing).privacySensitive()
                                .accessibilityLabel("Message lines").accessibilityIdentifier("message.text")
                            Button("Read on this device") { read() }.buttonStyle(HomerPrimaryButtonStyle())
                                .disabled(busy || text.isEmpty).accessibilityIdentifier("message.read")
                        }
                        if busy { ProgressView() }
                        Text("The original stays out of Sound Move. We use the plain text body and skip email headers, HTML and attachments. Add an attached PDF separately. Keep your originals.")
                            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }
                }.homerContent()
            }
            .scrollDismissesKeyboard(.interactively)
            .homerScreen()
            .moveSaveNotice(work)
            .navigationTitle(reviewing == nil ? "Check a message" : "Review message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Hide keyboard") { writing = false }
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: ShareFormat.fileTypes) { result in
                switch result {
                case .success(let url): read(url)
                case .failure: problem = "Couldn’t open this selection. Paste the plain lines here."
                }
            }
            .alert("Check the message", isPresented: .constant(problem != nil), presenting: problem) { _ in
                Button("OK") { problem = nil }
            } message: { Text($0) }
        }
    }

    private func read(_ file: URL? = nil) {
        guard !busy else { return }
        busy = true
        writing = false
        let paste = file == nil ? text : ""
        text = ""
        Task {
            defer { busy = false }
            do {
                reviewing = try await Task.detached(priority: .userInitiated) {
                    guard let file else { return try IncomingMessage(pasted: paste) }
                    let scoped = file.startAccessingSecurityScopedResource()
                    defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                    return try ShareFormat.readSelectedFile(file)
                }.value
            } catch {
                problem = (error as? MessageInputError)?.errorDescription ??
                    (error as? ShareError)?.errorDescription ?? "Try sharing or pasting the plain text."
            }
        }
    }
}

struct MessageDestination: View {
    let destination: SharedDestination?
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let destination {
                HomerEyebrow(title: "Reviewing for this move")
                Text(destination.route).font(.headline)
                if let date = destination.pickup { Text(date.completeDates).font(.subheadline) }
                Text(destination.reference).font(.subheadline.monospacedDigit())
                    .accessibilityIdentifier("inbox.destination")
                if destination.isClosed {
                    Label("This move is closed. You can still keep records here.", systemImage: "archivebox")
                        .font(.subheadline).foregroundStyle(HomerTheme.warning)
                }
                Text("Open another move first if these details belong there.").font(.footnote)
            } else {
                Text("You can check this copy without starting a move. Open a move to record details.")
                    .font(.subheadline)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }
}

/// Pass the original file identity through the editing sheet. The saving
/// work is synchronous on the same actor as the inbox's discard gate.
@MainActor
struct MessageCommit {
    let destination: SharedDestination
    let session: UUID
    let source: MessageSource
    let copy: SharedQueue.Preview?
    let saved: () -> Void

    func verify(_ work: MoveWorkspace) throws {
        guard destination.matches(work.board)
        else { throw MessageInputError.stale }
        try work.app.verifyMessage(copy, destination: destination, session: session)
    }
}

struct MessageReview: View {
    typealias Action = MessageOverview.Action
    let work: MoveWorkspace?
    let message: IncomingMessage
    var copy: SharedQueue.Preview?
    var preferBooking = false
    @State private var recorded = Set<Action>()
    private struct Selection: Identifiable {
        let id = UUID()
        let action: Action
        let destination: SharedDestination
        let session: UUID
    }
    @State private var editing: Selection?

    var body: some View {
        let overview = MessageOverview(message, board: work?.board, preferBooking: preferBooking)
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: message.source.title,
                                detail: "These lines are unverified. Check the full original and contact the company independently.")
            if !message.topics.isEmpty {
                Label("Payment words to check", systemImage: "exclamationmark.triangle").font(.headline)
                    .foregroundStyle(HomerTheme.warning)
                Text(PaymentGuide.first).font(.subheadline)
                Text(PaymentGuide.limits).font(.footnote)
                ForEach(message.topics, id: \.self) { topic in
                    Text(topic.name).font(.subheadline)
                }
            } else { Text(PaymentGuide.none).font(.footnote).foregroundStyle(HomerTheme.secondaryInk) }
            PaymentHelpButton(work: work, incoming: message)
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
        VStack(alignment: .leading, spacing: 10) {
            HomerEyebrow(title: "From this message")
            if message.terms.isEmpty {
                Text("No recognized lines. Enter the terms by hand from the original.")
            }
            ForEach(message.terms) { term in
                VStack(alignment: .leading, spacing: 3) {
                    Text("Line \(term.line) · \(term.label.capitalized)").font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                    if let value = term.value { Text(verbatim: value).font(.headline) }
                    else { Text("Check the original").foregroundStyle(HomerTheme.warning) }
                }.accessibilityElement(children: .combine)
            }
            ForEach(overview.warnings, id: \.self) { warning in
                Label(warning, systemImage: "info.circle").font(.footnote).foregroundStyle(HomerTheme.warning)
            }
            Text("Only supported labels are shown. Gaps can include other terms, conflicts or private details. Keep the original separately.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.frame(maxWidth: .infinity, alignment: .leading)
        let target = work.map { SharedDestination($0.board) }
        MessageDestination(destination: target)
        if let work, let target, !overview.actions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HomerSectionHeading(title: "Choose what to review", detail: "Save only what applies. An offer is separate from a rental or labor booking. Nothing is accepted, sent or paid.")
                ForEach(overview.actions) { action in
                    if recorded.contains(action) {
                        Label(action.recorded, systemImage: "checkmark.circle")
                            .foregroundStyle(HomerTheme.accent).accessibilityIdentifier("message.saved.\(action.id)")
                    } else {
                        Button { editing = Selection(action: action, destination: target, session: work.app.importSession) } label: {
                            Text(action.title).frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.bordered).accessibilityIdentifier("message.action.\(action.id)")
                    }
                }
                if copy != nil {
                    Text("When you’re done, discard this inbox copy. Saved records stay in your move.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            .openSheet(item: $editing) { selection in
                let action = selection.action
                let commit = MessageCommit(destination: selection.destination, session: selection.session,
                                           source: message.source, copy: copy) {
                    recorded.insert(action)
                }
                switch action {
                case .extra:
                    if let extra = overview.extra { ExtraReview(work: work, hint: extra, commit: commit) }
                case .dates:
                    DateChangeView(work: work, offer: nil, proposed: overview.dates, commit: commit)
                case .offer:
                    OfferEditor(work: work, draft: OfferDraft(terms: overview.offer?.terms, reading: overview.offer, message: commit))
                case .rental:
                    ReservationEditor(work: work, draft: ReservationDraft(reading: overview.booking, message: commit))
                }
            }
        }
    }
}

struct MessagePointers: View {
    let board: MoveBoard
    let entry: UUID
    var body: some View {
        let rows = board.reviewedLines(for: entry)
        if !rows.isEmpty {
            DisclosureGroup("Reviewed lines") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(rows, id: \.self) { Text($0).font(.subheadline) }
                    Text("These line numbers refer to the text you chose. Homer kept your entries without the full text.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minHeight: 44)
        }
    }
}
