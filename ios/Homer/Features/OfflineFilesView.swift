import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

struct OfflineFilesLink: View {
    let work: MoveWorkspace

    var body: some View {
        NavigationLink {
            OfflineFilesView(work: work).id(work.board.move.id)
        } label: {
            Label("Check files for offline use", systemImage: "folder.badge.questionmark").frame(minHeight: 44)
        }
        .accessibilityHint("Checks saved PDFs, photos and scans on this device. No downloads.")
        .accessibilityIdentifier("offline.open")
    }
}

private struct OfflineFilesView: View {
    let work: MoveWorkspace
    @State private var state: OfflineSession
    @State private var selected: OfflineList.Row?
    @State private var refreshed: OriginalFile?
    @State private var started = false
    @Environment(\.scenePhase) private var phase

    init(work: MoveWorkspace) {
        self.work = work
        _state = State(initialValue: OfflineSession(OfflineList(work.board)))
    }

    private var service: FileRecovery? {
        guard work.app.household?.id == state.list.household else { return nil }
        return work.app.syncer?.recovery
    }

    var body: some View {
        @Bindable var state = state
        let list = OfflineList(work.board)
        List {
            if let service, list == state.list, phase == .active {
                Section {
                    if let notice = state.notice {
                        Label(notice, systemImage: "arrow.clockwise").foregroundStyle(HomerTheme.warning)
                    }
                    if list.rows.isEmpty {
                        Text("No saved files yet").font(HomerTheme.heading)
                        Text("Add an estimate in Movers or save a room photo to check it here.")
                    } else {
                        status(service)
                    }
                } footer: {
                    Text(
                        "This checks saved bytes on this device. It can’t confirm a backup or whether a page is legible. Open important files before leaving home. Keep your originals."
                    )
                }

                if !list.rows.isEmpty {
                    if let report = state.report, report.available < report.count {
                        Toggle("Only files needing attention", isOn: $state.onlyProblems)
                    }
                    let rows = state.rows
                    Section {
                        ForEach(rows) { row in
                            let result = state.report?.result(for: row.file)
                            Button {
                                selected = row
                            } label: {
                                HStack(alignment: .center, spacing: 14) {
                                    FileSummary(row: row, result: result)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.footnote)
                                }.frame(minHeight: 44)
                            }
                            .accessibilityIdentifier("offline.file")
                            .accessibilityHint("Inspect this copy or choose how to recover it.")
                        }
                    } header: {
                        Text(rows.count == 1 ? "1 file" : "\(rows.count) files")
                    }
                }
            } else if phase == .active {
                Text("This move is unavailable. Reopen it from your move list.")
            }
        }
        .homerScreen()
        .privacySensitive()
        .navigationTitle("Offline files")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if !started, let service, phase == .active {
                started = true
                state.receive(list)
                if !list.rows.isEmpty { state.check(using: service) }
            }
        }
        .onChange(of: list) { _, value in
            if selected.map({ !value.rows.contains($0) }) == true { selected = nil }
            state.receive(value)
        }
        .onChange(of: phase) {
            if phase == .background {
                state.cancel()
                selected = nil
            }
        }
        .task(id: work.app.syncPassCount) {
            if let service { await state.verify(using: service) }
        }
        .onChange(of: work.app.fileRevision) {
            if phase == .active, let service { state.check(using: service) }
        }
        .onDisappear { if selected == nil { state.cancel() } }
        .openSheet(
            item: $selected,
            onDismiss: {
                if let file = refreshed { work.app.recovered(file) }
                refreshed = nil
            }
        ) { row in
            OriginalSheet(app: work.app, target: .selected(row.file)) { file in
                if state.report?.result(for: file) != .matches { refreshed = file }
            }
        }
    }

    @ViewBuilder private func status(_ service: FileRecovery) -> some View {
        if let value = state.progress {
            ProgressView(value: Double(value), total: Double(max(state.list.rows.count, 1))) {
                Text("Checking \(value) of \(state.list.rows.count)")
            }
            Button("Stop checking") { state.cancel() }.frame(minHeight: 44)
        } else {
            if let report = state.report {
                VStack(alignment: .leading, spacing: 8) {
                    Text(report.summary).font(HomerTheme.heading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("offline.summary")
                    if report.available < report.count {
                        let issues = report.count - report.available
                        Label(
                            issues == 1 ? "1 file needs attention" : "\(issues) files need attention",
                            systemImage: "exclamationmark.triangle"
                        )
                        .foregroundStyle(HomerTheme.warning)
                    }
                    CheckedAt(date: report.checkedAt)
                }
            }
            Button {
                state.check(using: service)
            } label: {
                Label("Check this device again", systemImage: "arrow.clockwise").frame(minHeight: 44)
            }.accessibilityIdentifier("offline.check")
        }
    }
}

private struct FileSummary: View {
    let row: OfflineList.Row
    let result: CustodyFileStatus?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(row.label).font(.headline)
            Text("\(row.file.title) · \(row.file.date.formatted(date: .abbreviated, time: .shortened))")
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if let result {
                Label(result.title, systemImage: result == .matches ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(
                        result == .matches ? HomerTheme.secondaryInk : HomerTheme.warning)
            }
        }
        .foregroundStyle(.primary)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

private struct CheckedAt: View {
    let date: Date
    var body: some View {
        Text("Checked \(date.formatted(date: .abbreviated, time: .standard))")
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
    }
}

/// Scoped entry points from a failed document or image read. Presenting
/// this sheet only checks local state. It never starts a sync pass.
struct OriginalAction: View {
    let app: AppEnvironment
    let target: OriginalTarget
    var title = "Check or restore this file"
    @State private var showing = false
    @State private var refreshed: OriginalFile?
    var body: some View {
        Button {
            showing = true
        } label: {
            Label(title, systemImage: "doc.text.magnifyingglass")
                .multilineTextAlignment(.leading).frame(minHeight: 44)
        }
        .accessibilityIdentifier("offline.original")
        .openSheet(
            isPresented: $showing,
            onDismiss: {
                if let file = refreshed { app.recovered(file) }
                refreshed = nil
            }
        ) { OriginalSheet(app: app, target: target) { refreshed = $0 } }
    }
}

private struct OriginalSheet: View {
    let app: AppEnvironment
    let target: OriginalTarget
    // Refresh the presenting PDF/photo after dismissal. Changing its
    // unavailable state now would remove the button hosting this sheet.
    let found: (OriginalFile) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var session: OriginalSession?
    @State private var unavailable = false

    var body: some View {
        NavigationStack {
            Group {
                if unavailable || app.household == nil || app.syncer == nil {
                    ContentUnavailableView(
                        "File unavailable", systemImage: "doc.badge.ellipsis",
                        description: Text("Check the current household and reopen the move."))
                } else if let session, let recovery = app.syncer?.recovery,
                    app.household?.id == session.row.id.household
                {
                    OriginalControls(session: session, recovery: recovery)
                        .onChange(of: session.options?.status, initial: true) {
                            if session.options?.status == .matches { found(session.row.file) }
                        }
                } else {
                    ProgressView("Finding this file…")
                }
            }
            .navigationTitle("Saved file")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        session?.cancel()
                        dismiss()
                    }
                    .accessibilityIdentifier("offline.done")
                }
            }
        }
        .privacySensitive()
        .task(id: app.syncer.map(ObjectIdentifier.init)) {
            session?.cancel()
            session = nil
            guard let recovery = app.syncer?.recovery, let owner = app.household?.id else { return }
            do {
                unavailable = false
                let row = try await recovery.locate(target, household: owner)
                try Task.checkCancellation()
                let state = OriginalSession(row)
                session = state
                state.check(using: recovery)
                for try await board in app.store.observeMoveBoard(id: row.id.move) {
                    guard !Task.isCancelled else { return }
                    state.received(board.map(OfflineList.init))
                }
            } catch {
                guard !Task.isCancelled else { return }
                session?.cancel()
                unavailable = true
            }
        }
        .onDisappear { session?.cancel() }
    }
}

private struct OriginalControls: View {
    let session: OriginalSession
    let recovery: FileRecovery
    @Environment(\.scenePhase) private var phase
    @State private var choosing = false
    @State private var preview = false
    @State private var fileError: String?

    var body: some View {
        Form {
            if let problem = session.problem {
                Section { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning) }
            }
            if !session.unavailable, phase != .background {
                Section {
                    FileSummary(row: session.row, result: session.options?.status)
                    if let date = session.checkedAt { CheckedAt(date: date) }
                    if let activity = session.activity {
                        ProgressView(activity)
                        Button("Stop") { session.cancel() }.frame(minHeight: 44)
                    } else {
                        if session.options?.status == .matches {
                            if session.result == .restored {
                                Text("Restored on this device. The saved date and history are unchanged.")
                                    .accessibilityIdentifier("offline.restored")
                            }
                            Button {
                                preview = true
                            } label: {
                                Label("Open saved copy", systemImage: "eye").frame(minHeight: 44)
                            }.accessibilityIdentifier("offline.preview")
                        }
                        Button("Check this device again") {
                            fileError = nil
                            session.check(using: recovery)
                        }.frame(minHeight: 44)
                    }
                } footer: {
                    if let options = session.options {
                        if let guidance = options.guidance {
                            Text(guidance)
                        } else if options.status != .matches {
                            Text("Keep the original. Check the device that saved it if you can’t find another copy.")
                        }
                    }
                }
                if let options = session.options, options.status != .matches {
                    sources(options)
                }
            }
        }
        .homerScreen()
        .onChange(of: phase) {
            if phase == .background {
                session.cancel()
                choosing = false
                preview = false
            }
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.pdf]) { result in
            guard phase != .background else { return }
            do {
                let url = try result.get()
                session.restore(from: .pdf(url), using: recovery)
            } catch CocoaError.userCancelled {
                fileError = nil
            } catch { fileError = FileRecoveryError.pickFile.guidance }
        }
        .onChange(of: session.unavailable) {
            if session.unavailable {
                choosing = false
                preview = false
            }
        }
        .openSheet(isPresented: $preview) {
            OriginalPreviewView(recovery: recovery, file: session.row.file)
        }
    }

    @ViewBuilder private func sources(_ options: RecoveryChoices) -> some View {
        if options.preserved {
            Section {
                Button("Check preserved copies") {
                    session.restore(from: .preserved, using: recovery)
                }.frame(minHeight: 44)
            } footer: {
                Text(
                    "Homer kept an encrypted copy it couldn’t read earlier. This checks it again locally and restores it only if it matches."
                )
            }
        }
        if options.pdf {
            Section {
                if let fileError { Text(fileError).foregroundStyle(HomerTheme.warning) }
                Button {
                    fileError = nil
                    choosing = true
                } label: {
                    Label("Choose original PDF in Files", systemImage: "folder").frame(minHeight: 44)
                }.accessibilityIdentifier("offline.choose")
            } footer: {
                Text(
                    "Choose the exact file, without edits or a new scan. Your file provider may download it. Homer checks it here and keeps the existing sync and analysis permissions. This action doesn’t request online analysis."
                )
                if options.pending { Text("An existing upload may resume the next time this household syncs.") }
            }
        }
        if let service = options.service {
            Section {
                Button {
                    fileError = nil
                    session.restore(from: .cloud, using: recovery)
                } label: {
                    Label("Request one copy from \(service.name)", systemImage: "icloud.and.arrow.down")
                        .frame(minHeight: 44)
                }.accessibilityIdentifier("offline.cloud")
            } footer: {
                Text(
                    service == .iCloud
                        ? "Apple receives a request for this file in the linked household’s private iCloud account. Homer checks the encrypted copy before use. It won’t upload anything or start a full sync."
                        : "The practice account is a simulation on this device. There’s no request to Apple.")
            }
        }
    }
}

private struct OriginalPreviewView: View {
    let recovery: FileRecovery
    let file: OriginalFile
    @State private var content: OriginalPreview?
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            Group {
                if let problem {
                    ContentUnavailableView("Copy unavailable", systemImage: "doc", description: Text(problem))
                } else if phase == .active, let content {
                    switch content {
                    case .pdf(let data): InMemoryPDF(data: data, page: 1)
                    case .photo(let image):
                        Image(image.image, scale: 1, label: Text("Saved photo")).resizable().scaledToFit()
                    case .measurement(let scan):
                        List {
                            DetailPair(name: "Measured surfaces", value: String(scan.surfaces.count))
                            DetailPair(name: "Objects", value: String(scan.objects.count))
                        }.homerScreen()
                    }
                } else {
                    ProgressView("Opening the local file…")
                }
            }
            .navigationTitle(file.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
        .privacySensitive()
        .task(id: phase) {
            content = nil
            guard phase == .active else { return }
            do {
                let value = try await recovery.preview(file)
                try Task.checkCancellation()
                content = value
            } catch {
                if !Task.isCancelled {
                    problem = (error as? FileRecoveryError)?.guidance ?? FileRecoveryError.storage.guidance
                }
            }
        }
    }
}
