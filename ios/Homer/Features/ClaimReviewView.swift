import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

private struct ClaimFile: Transferable {
    let bytes: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.bytes }.suggestedFileName("Move review.pdf")
    }
}

private struct PreparedClaim: Identifiable {
    let id = UUID()
    let file: ClaimFile
    let copy: ClaimCopy
}

/// The selected records, text, exact PDF and last confirmation all belong to
/// this presentation only. Reopening an issue starts with an empty selection.
struct PacketSheet: View {
    let work: MoveWorkspace
    let incidentID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var choice = ClaimSelection()
    @State private var requested: ClaimCopy?
    @State private var paper: ClaimPaper?
    @State private var preview: PreparedClaim?
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            if let review = try? ClaimReview(board: work.board, incidentID: incidentID) {
                Form {
                    Section {
                        if case .condition = work.board.incidents.first(where: { $0.id == incidentID }) {
                            Text("This asks about one report. To request a specific payment for lost or damaged property, go to Issues and prepare a written claim.")
                        }
                        Text("Choose only the details needed for this issue. The initial draft includes the request, report, linked offer and references to evidence.")
                        Text("A file fingerprint helps match the stored copy later. A cloud receipt records a sync time. Neither establishes what happened. Keep your originals.")
                            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    choices(review)
                    if let copy = try? review.selected(choice) {
                        Section("Text to share") {
                            Text(copy.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            ShareLink("Share text without files", item: copy.text).frame(minHeight: 44)
                        }
                        Section {
                            if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
                            if requested == nil {
                                Button("Preview PDF") { problem = nil; requested = copy }
                                    .buttonStyle(HomerPrimaryButtonStyle())
                            } else {
                                ProgressView("Checking files and preparing your copy…")
                                Button("Cancel preparation") { requested = nil }.frame(minHeight: 44)
                            }
                        } header: {
                            Text("\(copy.records.count) added records · \(copy.photos.count) photos · \(copy.pages.count) document pages")
                        } footer: {
                            Text("Check the finished copy before sharing. Add required forms separately. Homer does not submit or send anything on its own.")
                        }
                    } else {
                        Section {
                            Text("A record changed or was removed. Make a fresh selection. Each copy can include up to 50 supporting entries and 12 pages.")
                            Button("Reset selection") { choice = .init(); problem = nil }.frame(minHeight: 44)
                        }
                    }
                }
                .scrollContentBackground(.hidden).homerScreen()
                .navigationTitle("Review draft").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
                .onChange(of: choice) { requested = nil; preview = nil; problem = nil }
                .openSheet(item: $paper) { sheet in
                    ClaimPagePicker(work: work, paper: sheet, selected: $choice.pages)
                }
                .openSheet(item: $preview) { prepared in
                    ClaimPDFPreview(work: work, selection: choice, prepared: prepared)
                }
                .task(id: requested) {
                    guard let requested else { return }
                    await prepare(requested)
                }
            } else {
                ContentUnavailableView {
                    Label("This issue changed", systemImage: "doc.badge.ellipsis")
                } description: {
                    Text("Return to the delivery record or the latest issue.")
                } actions: { Button("Done") { dismiss() } }
            }
        }
    }

    @ViewBuilder private func choices(_ review: ClaimReview) -> some View {
        if let release = review.release {
            Section {
                if release.hasCorrection {
                    Text("A correction was recorded. Review earlier entries before including them. The original figures stay out of this request.")
                }
                if !review.releaseAmounts.isEmpty {
                    Toggle(isOn: $choice.includeReleaseAmounts) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Include amounts I offered or paid").font(.headline)
                            ForEach(review.releaseAmounts, id: \.self) { Text($0) }
                        }
                    }.accessibilityIdentifier("release.amounts")
                } else if choice.includeReleaseAmounts {
                    Button("Clear earlier payment selection") { choice.includeReleaseAmounts = false }
                }
            } header: {
                Text("Delivery status request")
            } footer: {
                Text("The request asks for a written response. Your reported figures may overlap with a receipt in Supporting records. Check each amount separately.")
            }
        }
        if let warning = review.receiptWarning {
            Section { ReceiptNotice(message: warning) } footer: {
                Text("Only payments on the terms for this issue can be included. This notice stays here.")
            }
        }
        if !review.records.isEmpty {
            Section {
                DisclosureGroup("Supporting records (\(choice.records.count))") {
                    ForEach(review.records) { row in
                        Toggle(isOn: contains(row.id, in: $choice.records)) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(row.title).font(.headline)
                                Text(row.detail).fixedSize(horizontal: false, vertical: true)
                                Text(row.date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                            }
                        }.frame(minHeight: 44)
                        .disabled(!choice.records.contains(row.id) && choice.records.count >= ClaimSelection.maxRecords)
                    }
                }
            } footer: { Text("Choose individual notes, amounts and payments. Check any private details in the text below.") }
        }
        if !review.draft.evidence.isEmpty {
            Section {
                ForEach(review.draft.evidence) { photo in
                    VStack(alignment: .leading, spacing: 8) {
                        ProofThumbnail(work: work, id: photo.id)
                        Toggle("Attach \(photo.caption.components(separatedBy: " · ").first ?? "evidence") photo",
                               isOn: contains(photo.id, in: $choice.photos))
                    }
                }
            } header: { Text("Condition photos") } footer: {
                Text("A photo shows the whole frame. Leave out anything showing access codes, contact information or unrelated belongings.")
            }
        }
        if !review.papers.isEmpty {
            Section {
                ForEach(review.papers) { record in
                    Button { paper = record } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(record.label, systemImage: record.linked ? "link" : "doc")
                            Text("\(record.receivedAt.formatted(date: .abbreviated, time: .shortened)) · \(record.pageCount) pages").font(.footnote)
                            let added = choice.pages.filter { $0.paper == record }.map(\.number).sorted()
                            Text(added.isEmpty ? "Choose pages" : "Selected pages " + added.map(String.init).joined(separator: ", "))
                        }.frame(minHeight: 44, alignment: .leading)
                    }
                }
            } header: {
                Text("Paperwork (\(choice.pages.count) of \(ClaimSelection.maxPages) pages)")
            } footer: {
                Text("Only selected pages are attached as visual copies. Check names, addresses and signatures. Keep the full document separately.")
            }
        }
    }

    private func contains(_ id: UUID, in values: Binding<Set<UUID>>) -> Binding<Bool> {
        Binding(get: { values.wrappedValue.contains(id) }, set: { status in
            if status { values.wrappedValue.insert(id) } else { values.wrappedValue.remove(id) }
        })
    }

    private func prepare(_ expected: ClaimCopy) async {
        defer { if !Task.isCancelled { requested = nil } }
        do {
            func validate() throws {
                try Task.checkCancellation()
                try work.refresh()
                let current = try ClaimReview(board: work.board, incidentID: incidentID).selected(choice)
                guard current == expected else { throw ClaimReviewError.stale }
            }
            try validate()
            let data = try await ClaimPacket.prepare(expected, household: work.board.move.householdId,
                captures: work.app.captureBlobStore, documents: work.app.documentBlobStore)
            try validate()
            preview = PreparedClaim(file: ClaimFile(bytes: data), copy: expected)
        } catch {
            if !Task.isCancelled { problem = (error as? ClaimReviewError)?.errorDescription ?? "Couldn’t prepare this PDF. Check the current issue and selected files." }
        }
    }
}

private struct ClaimPDFPreview: View {
    let work: MoveWorkspace
    let selection: ClaimSelection
    let prepared: PreparedClaim
    @Environment(\.dismiss) private var dismiss
    @State private var checked = false

    private var current: Bool {
        let copy = try? ClaimReview(board: work.board, incidentID: prepared.copy.incidentID).selected(selection)
        return copy == prepared.copy
    }

    var body: some View {
        NavigationStack {
            Group {
                if current {
                    InMemoryPDF(data: prepared.file.bytes, page: 1)
                        .safeAreaInset(edge: .bottom) {
                            VStack(alignment: .leading, spacing: 6) {
                                Toggle("I reviewed the pages and removed private details", isOn: $checked)
                                ShareLink(item: prepared.file, preview: SharePreview("Move review.pdf")) {
                                    Label("Share this PDF", systemImage: "square.and.arrow.up")
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                }.buttonStyle(.borderedProminent).disabled(!checked)
                            }.padding().background(.regularMaterial)
                        }
                } else {
                    ContentUnavailableView("Record changed", systemImage: "doc.badge.clock",
                        description: Text("Close this copy and prepare a new one using the current evidence."))
                }
            }
            .navigationTitle("Your copy").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back") { dismiss() } } }
        }
    }
}

private struct ClaimPagePicker: View {
    let work: MoveWorkspace
    let paper: ClaimPaper
    @Binding var selected: Set<ClaimPage>
    @Environment(\.dismiss) private var dismiss
    @State private var number = 1
    @State private var ready: (page: ClaimPage, bytes: Data)?
    @State private var problem: String?
    private var page: ClaimPage { ClaimPage(paper: paper, number: number) }
    private struct PageRequest: Equatable {
        let page: ClaimPage
        let revision: UUID
    }

    private var live: Bool {
        work.board.documents.contains { $0.id == paper.id && $0.sha256 == paper.sourceSHA256 && $0.pageCount == paper.pageCount }
    }

    var body: some View {
        NavigationStack {
            VStack {
                if live && paper.pageCount > 0 {
                    if paper.pageCount > 1 {
                        Stepper("Page \(number) of \(paper.pageCount)", value: $number, in: 1...paper.pageCount)
                            .padding(.horizontal)
                    }
                    if let ready, ready.page == page {
                        InMemoryPDF(data: ready.bytes, page: 1).id(number)
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Look for private details and access codes. Leave out any page that contains them.")
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                            if selected.contains(page) {
                                Button("Remove page \(number)") { selected.remove(page) }.buttonStyle(.bordered).frame(minHeight: 44)
                            } else {
                                Button("Add page \(number)") { selected.insert(page) }
                                    .buttonStyle(HomerPrimaryButtonStyle()).disabled(selected.count >= ClaimSelection.maxPages)
                            }
                        }.padding()
                    } else if let problem {
                        ContentUnavailableView("Page unavailable", systemImage: "doc.badge.ellipsis", description: Text(problem))
                        OriginalAction(app: work.app, target: .pdf(paper.id))
                        if selected.contains(page) { Button("Remove page \(number)") { selected.remove(page) }.frame(minHeight: 44) }
                    } else { ProgressView("Checking page…").frame(maxHeight: .infinity) }
                } else {
                    ContentUnavailableView("Document changed", systemImage: "doc.badge.clock", description: Text("Return to the issue to choose another document."))
                }
            }
            .homerScreen().navigationTitle(paper.label).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task(id: PageRequest(page: page, revision: work.app.fileRevision)) {
                let requested = page
                ready = nil
                problem = nil
                do {
                    guard live else { throw ClaimReviewError.stale }
                    let data = try await ClaimPacket.preview(requested, household: work.board.move.householdId,
                                                             documents: work.app.documentBlobStore)
                    try Task.checkCancellation()
                    guard live && requested == page else { return }
                    ready = (requested, data)
                } catch {
                    if !Task.isCancelled { problem = (error as? ClaimReviewError)?.errorDescription ?? "Couldn’t read this copy." }
                }
            }
        }
    }
}
