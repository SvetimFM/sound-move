import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

private struct EstimateFile: Transferable, Identifiable {
    let id = UUID()
    let bytes: Data
    let request: EstimateRequest
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { $0.bytes }.suggestedFileName("Estimate request.pdf")
    }
}

/// Freeze the reviewed scope. A store update can withdraw a preview but
/// must never substitute different text inside a pending share action.
struct EstimateComposer: View {
    let work: MoveWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var source: MoveBoard
    @State private var prospect: Prospect?
    @State private var included: Set<EstimateRequest.Group> = []
    @State private var reviewed: EstimateRequest?
    @State private var preparing: EstimateRequest?
    @State private var file: EstimateFile?
    @State private var contact: ContactReview?
    @State private var recorded = false
    @State private var problem: String?

    init(work: MoveWorkspace, prospect: Prospect? = nil) {
        self.work = work
        _source = .init(initialValue: work.board)
        _prospect = .init(initialValue: prospect)
    }

    var body: some View {
        let draft = EstimateRequest(source, lead: prospect, include: included)
        NavigationStack {
            Form {
                if recorded {
                    Label("Request recorded in contact history.", systemImage: "checkmark")
                } else if !draft.isCurrent(work.board) {
                    Text("Your move or company details changed. Reopen the request to review the current version.").foregroundStyle(HomerTheme.warning)
                } else {
                    if let prospect { OutreachNotice(board: work.board, prospect: prospect) }
                    choices
                    Section("Exact message") {
                        Text(draft.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("request.message")
                        Text("Read through the details. Choose a recipient independently. Keep a copy of the reply.").font(.footnote)
                        Button("I reviewed this message") { review(draft) }
                            .accessibilityIdentifier("request.review").frame(minHeight: 44)
                    }
                    if let reviewed, reviewed.isCurrent(work.board) { actions(reviewed) }
                }
                if let problem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning) }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("Estimate request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await work.observe() }
            .openSheet(item: $file) { WorksheetPreview(work: work, file: $0) }
            .openSheet(item: $contact) { ContactSheet(work: work, edit: $0, saved: { recorded = true }) }
            .task(id: preparing?.id) { if let preparing { await prepare(preparing) } }
            .onChange(of: included) { _, _ in
                reviewed = nil
                preparing = nil
                file = nil
                problem = nil
            }
        }
    }

    private var choices: some View {
        Section {
            if let prospect { Text(prospect.name).font(.headline) }
            Text("Start with a general request. Select only the groups you want this company to see. Names, exact addresses, item labels, private notes and other prices stay out.")
            ForEach(EstimateRequest.Group.allKnown, id: \.self) { group in
                let details = EstimateRequest.details(group, source)
                if !details.isEmpty {
                    Toggle(group.label, isOn: .init(get: { included.contains(group) }, set: { include in
                        if include { included.insert(group) } else { included.remove(group) }
                    })).accessibilityIdentifier("request.include." + group.rawValue)
                } else {
                    Text(group.label + " · no details ready").font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
            }
        } header: { Text("Optional details") }
    }

    private func review(_ draft: EstimateRequest) {
        do {
            try work.refresh()
            guard draft.isCurrent(work.board) else { throw ProspectError.stale }
            reviewed = draft
            problem = nil
        } catch { problem = MoveWorkspace.message(error) }
    }

    @ViewBuilder private func actions(_ request: EstimateRequest) -> some View {
        Section {
            ShareLink("Share message", item: request.text).frame(minHeight: 44)
            if preparing == nil {
                Button("Preview request and response sheet") {
                    problem = nil
                    preparing = request
                }.accessibilityIdentifier("request.pdf").frame(minHeight: 44)
            } else { ProgressView("Preparing both pages") }
        } footer: {
            Text("Homer cannot tell whether you sent anything. Opening a preview or share sheet does not record a contact.")
        }
        if let prospect {
            Section {
                Button("Record a request I sent") { contact = .init(work.board, prospect, request: request) }
                    .frame(minHeight: 44)
            } footer: { Text("Do this only after sending the reviewed details yourself.") }
        }
    }

    private func prepare(_ request: EstimateRequest) async {
        defer { if preparing?.id == request.id { preparing = nil } }
        do {
            let bytes = try await EstimateWorksheet.prepare(request)
            try Task.checkCancellation()
            try work.refresh()
            guard request.isCurrent(work.board), reviewed?.id == request.id else { throw ProspectError.stale }
            file = EstimateFile(bytes: bytes, request: request)
        } catch {
            if !Task.isCancelled { problem = MoveWorkspace.message(error) }
        }
    }
}

private struct WorksheetPreview: View {
    let work: MoveWorkspace
    let file: EstimateFile
    @Environment(\.dismiss) private var dismiss
    @State private var confirmed = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                if file.request.isCurrent(work.board) {
                    InMemoryPDF(data: file.bytes, page: 1)
                    Toggle("I checked both pages", isOn: $confirmed).padding(.horizontal)
                    if confirmed {
                        ShareLink(item: file, preview: SharePreview("Estimate request")) {
                            Label("Share or print both pages", systemImage: "square.and.arrow.up")
                        }.frame(minHeight: 44)
                    }
                } else {
                    Text("The request changed. Reopen it to prepare a new copy.").homerContent()
                }
            }
            .padding(.bottom).homerScreen()
            .navigationTitle("Request and reply")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct OutreachNotice: View {
    let board: MoveBoard
    let prospect: Prospect

    var body: some View {
        let issues = board.outreachConcerns(prospect, now: Date())
        if !issues.isEmpty {
            Section("Before sharing any details") {
                ForEach(issues, id: \.self) {
                    Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                }
                Text("Use an independently listed number to check the offer and payee. Review the original in Movers. These concerns stay out of the message and worksheet.").font(.footnote)
            }
        }
    }
}

struct ContactSheet: View {
    let work: MoveWorkspace
    @State var edit: ContactReview
    var saved: (() -> Void)? = nil

    var body: some View {
        MoveEditor(title: "Contact history", button: "Record", enabled: edit.confirmed, save: {
            try work.save(.prospect(.update(edit)))
            saved?()
        }) {
            if let lead = work.board.prospect(edit.snapshot.id) {
                OutreachNotice(board: work.board, prospect: lead)
                Section(lead.name) {
                    ForEach(lead.currentUpdates) { ContactSummary(update: $0) }
                    if !lead.currentUpdates.isEmpty {
                        Text("Saving replaces the current status and reminder dates. Check all updates first. Previous entries remain in company history.").font(.footnote)
                    }
                }
            }
            if let request = edit.request {
                Section("What you sent") {
                    Text(request.text).fixedSize(horizontal: false, vertical: true)
                    Text("Homer saves the date, the groups included and a fingerprint of these details. It uses that to flag later changes. Keep your original message.").font(.footnote)
                }
            } else {
                Section("What happened?") {
                    Picker("Status", selection: $edit.kind) {
                        ForEach(MoverLeadUpdateKind.allKnown.filter { $0 != .requested }, id: \.self) {
                            Text($0.label).tag($0)
                        }
                    }.pickerStyle(.inline)
                    Text("To track the scope of a request you sent, record it from the reviewed message.").font(.footnote)
                }
            }
            if !edit.kind.stopsContact {
                Section("Your timeline") {
                    if edit.kind == .survey {
                        DatePicker("Survey day", selection: .init(get: { edit.surveyOn?.noon() ?? Date() },
                            set: { edit.surveyOn = .civil($0) }), displayedComponents: .date)
                    }
                    OptionalDay(label: "Follow-up day", day: $edit.followUpOn)
                }
            }
            Section {
                Toggle(edit.request == nil ? "I reviewed this status and dates" : "I already sent these details", isOn: $edit.confirmed)
            } footer: {
                Text("This records your update only. It does not contact a company or book an appointment.")
            }
        }
        .onChange(of: edit.kind) { _, kind in
            edit.confirmed = false
            edit.surveyOn = kind == .survey ? .civil(Date()) : nil
            if kind.stopsContact { edit.followUpOn = nil }
        }
        .onChange(of: edit.surveyOn) { _, _ in edit.confirmed = false }
        .onChange(of: edit.followUpOn) { _, _ in edit.confirmed = false }
    }
}
