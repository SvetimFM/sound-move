import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

struct CustodyEvidenceLink: View {
    let work: MoveWorkspace
    var body: some View {
        NavigationLink {
            CustodyEvidenceView(work: work).id(work.board.move.id)
        } label: {
            Label("Check the handoff record", systemImage: "list.bullet.rectangle")
                .frame(minHeight: 44)
        }.accessibilityIdentifier("custody.open")
    }
}

private struct CustodyEvidenceView: View {
    let work: MoveWorkspace
    @State private var session: CustodySession
    @Environment(\.scenePhase) private var phase
    @State private var refresh = UUID()

    init(work: MoveWorkspace) {
        self.work = work
        _session = State(initialValue: CustodySession(move: work.board.move.id, household: work.board.move.householdId))
    }

    var body: some View {
        List {
            if let trail = session.current {
                summary(trail)
                if let reference = trail.reference {
                    referenceSection(reference)
                    if !trail.files.isEmpty { localFiles(trail) }
                    history
                }
            } else if session.unavailable {
                Section {
                    Label(
                        "Can’t check this record right now. Make sure this is still the current move.",
                        systemImage: "exclamationmark.triangle")
                    Button("Check again") { refresh = UUID() }
                }
            } else {
                ProgressView("Checking saved entries…")
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .homerScreen()
        .navigationTitle("Handoff record")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: phase == .active ? refresh : nil) {
            guard phase == .active else { return }
            await session.observe(work.app.store)
        }
        .task(id: session.request) { [request = session.request] in
            guard let request else { return }
            await session.check(
                request, store: work.app.store, captures: work.app.captureBlobStore,
                documents: work.app.documentBlobStore)
        }
        .onChange(of: phase) { if phase != .active { session.close() } }
        .onDisappear { session.close() }
    }

    private func summary(_ trail: CustodyTrail) -> some View {
        Section {
            Text(trail.title).font(HomerTheme.heading).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("custody.title")
            if !trail.entries.isEmpty {
                DetailPair(name: "Saved entries", value: String(trail.entries.count))
                DetailPair(name: "Matching checks", value: String(trail.matching))
                if !trail.concerns.isEmpty {
                    DetailPair(name: "Needs review", value: String(trail.concerns.count)).foregroundStyle(
                        HomerTheme.warning)
                }
                if trail.unlinked > 0 { DetailPair(name: "No original link", value: String(trail.unlinked)) }
                DetailPair(name: "Devices", value: String(trail.writerCount))
                DetailPair(name: "Without server time", value: String(trail.unconfirmed))
            }
            Text(trail.explanation).font(.subheadline)
            DisclosureGroup("What’s included?") {
                Text(CustodyTrail.coverage).font(.subheadline)
                if !trail.files.isEmpty {
                    Text("Use the file check below to compare your local copies with the saved records.").font(
                        .subheadline)
                }
                Text("Keep original paperwork, photos and independent receipts.").font(.subheadline)
            }
            if let change = session.change {
                Label(change, systemImage: "arrow.triangle.2.circlepath").foregroundStyle(HomerTheme.warning)
            }
        }
    }

    private func referenceSection(_ code: String) -> some View {
        @Bindable var session = session
        return Section {
            Text(
                "Keep this private reference somewhere separate. Compare it here later. Every new entry, correction or deletion can change it. A later server timestamp alone will leave it the same."
            )
            .font(.subheadline)
            DisclosureGroup("Show current reference") {
                Text(verbatim: code).font(.system(.subheadline, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
                    .speechSpellsOutCharacters()
                    .accessibilityIdentifier("custody.code")
            }
            Button {
                Task {
                    await session.copyReference(in: work.app.store) { text in
                        #if !HOMER_REHEARSAL
                        UIPasteboard.general.setItems(
                            [[UTType.utf8PlainText.identifier: text]],
                            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
                        #endif
                    }
                }
            } label: {
                Label("Copy only the reference", systemImage: "doc.on.doc")
            }
            .disabled(session.copying).accessibilityIdentifier("custody.copy")
            #if HOMER_REHEARSAL
            Text(session.copied ? "Simulated. Clipboard unchanged." : "Practice only. No clipboard access.").font(
                .footnote)
            #else
            if session.copied {
                Text("Copied for five minutes on this device. Paste it somewhere private.").font(.subheadline)
            }
            #endif
            TextField("Earlier H1 reference", text: $session.input, axis: .vertical)
                .textInputAutocapitalization(.never).autocorrectionDisabled().lineLimit(2...5)
                .accessibilityIdentifier("custody.previous")
            if !session.input.isEmpty {
                Text(session.comparison.message).font(.subheadline)
                Button("Clear earlier reference") { session.input = "" }
            }
        } header: {
            Text("Compare records")
        } footer: {
            Text(
                "Enter just the reference. It contains no readable household details. This comparison stays on this screen."
            )
        }
    }

    private func localFiles(_ trail: CustodyTrail) -> some View {
        let n = trail.files.count
        return Section {
            if session.request != nil {
                ProgressView(value: Double(session.progress), total: Double(n)) {
                    Text("Checked \(session.progress) of \(n)")
                }
                Button("Stop checking") { session.stopChecking() }
            } else {
                Button {
                    session.startChecking()
                } label: {
                    Label("Check files on this device", systemImage: "doc.text.magnifyingglass")
                }.accessibilityIdentifier("custody.files")
            }
            if let report = session.report {
                Text(report.summary).font(.headline)
                Text(report.checkedAt, format: .dateTime.month().day().year().hour().minute().second().timeZone())
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                ForEach(CustodyFileStatus.allCases, id: \.self) { status in
                    let count = report.count(status)
                    if count > 0 {
                        VStack(alignment: .leading, spacing: 6) {
                            DetailPair(name: status.title, value: String(count))
                            Text(status.guidance).font(.footnote)
                        }
                    }
                }
            }
            if session.request == nil { OfflineFilesLink(work: work) }
        } header: {
            Text("Saved files · \(n)")
        } footer: {
            Text(
                "Checks the copies on this device at that moment. No download, analysis or changes. Run again if files arrive or are removed."
            )
        }
    }

    private var history: some View {
        @Bindable var session = session
        let rows = session.entries
        return Section {
            Picker("Show", selection: $session.filter) {
                ForEach(CustodyFilter.allCases) { choice in Text(choice.label).tag(choice) }
            }
            if rows.isEmpty { Text("No entries for this filter.").font(.subheadline) }
            ForEach(rows) { entry in
                VStack(alignment: .leading, spacing: 6) {
                    Text(entry.title).font(.headline)
                    Text(entry.step).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    Label(
                        entry.status.title, systemImage: entry.status.concerns ? "exclamationmark.triangle" : "doc.text"
                    )
                    .font(.subheadline)
                    .foregroundStyle(entry.status.concerns ? HomerTheme.warning : HomerTheme.ink)
                    stamp("Device time", entry.occurredAt)
                    if let server = entry.recordedAt {
                        stamp("Server record created", server)
                    } else {
                        Text("No server time recorded").font(.footnote)
                    }
                    if let status = session.result(entry) { Text(status.title).font(.subheadline.bold()) }
                }.accessibilityElement(children: .combine)
            }
        } header: {
            Text("History · \(rows.count)")
        } footer: {
            Text(
                "Latest entries first. Device clocks can differ. Server time is when a cloud record was created. Neither time confirms the physical handoff."
            )
        }
    }

    private func stamp(_ name: String, _ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).foregroundStyle(HomerTheme.secondaryInk)
            Text(date, format: .dateTime.month().day().year().hour().minute().second().timeZone())
        }.font(.footnote)
    }
}
