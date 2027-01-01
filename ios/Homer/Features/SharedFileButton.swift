import Foundation
import HomerData
import HomerDomain
import SwiftUI

struct SharedFileButton: View {
    @Environment(AppEnvironment.self) private var app
    var work: MoveWorkspace?
    @State private var reviewing = false

    var body: some View {
        // The sheet hangs from this button. It stays while the sheet is open, or saving or
        // discarding the last item would close the inbox before it says what happened.
        if reviewing || !app.sharedInbox.isEmpty {
            Button { reviewing = true } label: {
                Label("Review shared items (\(app.sharedInbox.count))", systemImage: "tray.and.arrow.down")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("inbox.open")
            .openSheet(isPresented: $reviewing) { SharedFileReview(work: work) }
        }
    }
}

private struct SharedFileReview: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironment.self) private var app
    let work: MoveWorkspace?
    @State private var path: [SharedQueue.Entry] = []
    @State private var receipt: String?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if let receipt {
                    Label(receipt, systemImage: "checkmark.circle").foregroundStyle(HomerTheme.accent)
                        .accessibilityIdentifier("inbox.receipt")
                }
                if app.sharedInbox.isEmpty {
                    ContentUnavailableView("Inbox is empty", systemImage: "tray")
                } else {
                    Section {
                        ForEach(Array(app.sharedInbox.enumerated()), id: \.element.id) { index, item in
                            NavigationLink(value: item) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Label(item.kind == .pdf ? "PDF" : "Message", systemImage: item.kind == .pdf ? "doc" : "text.bubble")
                                        .font(.headline)
                                    Text(item.received, format: .dateTime.month().day().year().hour().minute()).font(.subheadline)
                                    if let expires = item.expires {
                                        Text("Expires \(expires.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                                    } else {
                                        Text(ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file))
                                            .font(.footnote)
                                    }
                                }.frame(minHeight: 44)
                            }.accessibilityIdentifier("inbox.item.\(index)")
                        }
                    } header: { Text("On this device") } footer: {
                        Text("Each shared item waits here until you choose what to do. Temporary messages expire after seven days when Homer checks this inbox. Keep your originals separately.")
                    }
                }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("Shared items").navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SharedQueue.Entry.self) { entry in
                SharedDetail(entry: entry, work: work, session: app.importSession) { text in
                    receipt = text
                    path.removeAll()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            .onAppear { app.refreshInbox() }
        }
    }
}

private struct SharedDetail: View {
    @Environment(AppEnvironment.self) private var app
    let entry: SharedQueue.Entry
    let work: MoveWorkspace?
    let finished: (String) -> Void
    @State private var opened: SharedQueue.Preview?
    @State private var pdfIssue: DocumentTextExtractor.ExtractionError?
    @State private var confirmingDiscard = false
    @State private var busy = false
    @State private var problem: String?
    @State private var destination: SharedDestination?
    @State private var session: UUID
    @State private var stale = false
    @State private var operation: Task<Void, Never>?

    init(entry: SharedQueue.Entry, work: MoveWorkspace?, session: UUID, finished: @escaping (String) -> Void) {
        self.entry = entry
        self.work = work
        self.finished = finished
        _destination = State(initialValue: work.map { SharedDestination($0.board) })
        _session = State(initialValue: session)
    }

    private var current: Bool {
        guard app.sharedInbox.contains(entry), entry.expires.map({ Date() < $0 }) ?? true else { return false }
        guard let work else { return destination == nil }
        return session == app.importSession && app.householdLookupStatus == .idle
            && destination?.move.householdId == app.household?.id && destination?.matches(work.board) == true
    }

    private func invalidate() {
        opened = nil
        stale = true
        confirmingDiscard = false
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                if !busy && (stale || !current) {
                    ContentUnavailableView("Review this item again", systemImage: "tray",
                        description: Text("This copy, move or household changed. Go back to Shared items and check the destination."))
                        .accessibilityIdentifier("inbox.changed")
                } else if let opened, opened.entry == entry {
                    switch opened.content {
                    case .pdf(let bytes):
                        if let pdfIssue {
                            Label(pdfIssue.importReason.explanation, systemImage: "doc.questionmark")
                                .font(.headline).accessibilityIdentifier("inbox.unreadable-pdf")
                            Text("Nothing was added. Keep the original and discard just this pending copy when you’re ready.")
                                .font(.subheadline)
                        } else {
                            InMemoryPDF(data: bytes, page: 1)
                                .frame(minHeight: 400, idealHeight: 510, maxHeight: 640).id(opened.digest)
                            Text("Links in this preview are disabled. Check the company and contact details independently.")
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        }
                        MessageDestination(destination: destination)
                        if let destination, pdfIssue == nil {
                            Text("Adding this PDF saves an encrypted copy with this household. It can sync to your other devices. Online analysis stays off for new documents.")
                                .font(.subheadline)
                            Text("If it’s already saved here, Homer checks the local copy and can restore a missing one. A failed import leaves the pending copy for you to review or discard.")
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                            Button { save(opened, to: destination) } label: {
                                Label("Add PDF to this move", systemImage: "doc.badge.plus")
                            }.buttonStyle(HomerPrimaryButtonStyle()).disabled(busy || stale || !current)
                            .accessibilityIdentifier("inbox.add-pdf")
                        }
                    case .message(let message):
                        MessageReview(work: work, message: message, copy: opened)
                    case .unreadable:
                        Text("This message copy can’t be opened. Share a new selection from the original.")
                    }
                    Divider()
                    Button(role: .destructive) { confirmingDiscard = true } label: {
                        Label("Discard this copy", systemImage: "trash").frame(minHeight: 44)
                    }.disabled(busy || stale || !current).accessibilityIdentifier("inbox.discard")
                    .confirmationDialog("Discard this copy?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Discard from inbox", role: .destructive) { discard(opened) }
                    } message: {
                        Text("This leaves the original and any records you saved to a move in place.")
                    }
                } else if problem == nil { ProgressView("Opening a local copy…") }
                if busy { ProgressView("Updating inbox…") }
            }
            .homerContent()
        }
        .homerScreen()
        .moveSaveNotice(work)
        .navigationTitle(entry.kind == .message ? "Shared message" : "Shared PDF")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(busy)
        .interactiveDismissDisabled(busy)
        .onChange(of: current) { _, valid in
            if !valid && !busy { invalidate() }
        }
        .onDisappear { operation?.cancel() }
        .task(id: entry.expires) {
            guard let expiry = entry.expires else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, expiry.timeIntervalSinceNow)))
                if !Task.isCancelled && !busy { invalidate() }
            } catch {}
        }
        .task(id: app.inboxRevision) {
            guard current, !stale, !busy else { return }
            let original = opened
            let originalIssue = pdfIssue
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    if let original {
                        try original.recheck()
                        return (original, originalIssue)
                    }
                    let read = try entry.open()
                    if case .pdf(let bytes) = read.content { return (read, DocumentTextExtractor.previewIssue(bytes)) }
                    return (read, nil)
                }.value
                if !Task.isCancelled && !stale && !busy && current {
                    pdfIssue = result.1
                    opened = result.0
                }
            } catch {
                if !Task.isCancelled && !busy {
                    invalidate()
                    problem = "Can’t open this copy. Check whether it expired, or share it again."
                }
            }
        }
        .alert("Check the shared copy", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("OK") { problem = nil }
        } message: { Text($0) }
    }

    private func save(_ preview: SharedQueue.Preview, to target: SharedDestination) {
        guard !busy, current, !stale, pdfIssue == nil, target == destination else { return }
        let review = session
        busy = true
        operation = Task {
            defer { busy = false }
            do {
                let result = try await app.importSharedPDF(preview, destination: target, session: review)
                if !Task.isCancelled { finished(result.message) }
            } catch {
                guard !Task.isCancelled else { return }
                let issue = error as? DocumentImportIssue ?? .storage
                if !current || issue == .source || issue == .changed { invalidate() }
                problem = issue.errorDescription
            }
        }
    }

    private func discard(_ preview: SharedQueue.Preview) {
        guard !busy, current, !stale else { return }
        busy = true
        operation = Task {
            defer { busy = false }
            do {
                try await app.discardShared(preview)
                if !Task.isCancelled { finished("Copy discarded from this device.") }
            } catch { problem = "Couldn’t discard this copy. Reopen the inbox to check it." }
        }
    }
}
