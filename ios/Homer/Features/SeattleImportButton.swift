import Foundation
import HomerContracts
import HomerData
import HomerDomain
import SwiftUI
import UniformTypeIdentifiers

/// The URL belongs to Files. Read it once, release the scope, then review the
/// exact decoded value that will be saved. No persistent file access or uploads.
struct SeattleImportButton: View {
    @Environment(AppEnvironment.self) private var app
    var hasSetup = false
    let onMoveCreated: (UUID) -> Void
    @Environment(\.scenePhase) private var phase
    @State private var choosing = false
    @State private var picker: SeattleCopySession.Selection?
    @State private var session = SeattleCopySession()

    private var sheet: Binding<SeattleCopySession.Selection?> {
        Binding(
            get: { session.sheet },
            set: { value in
                if value == nil, session.sheet != nil { session.close() }
            })
    }

    var body: some View {
        Button {
            picker = session.choose(in: app.store)
            choosing = picker != nil
        } label: {
            Label("Open a Homer Seattle copy", systemImage: "doc.badge.plus")
                .frame(minHeight: 44)
        }
        .disabled(choosing || session.busy || session.sheet != nil)
        .accessibilityIdentifier("move.import-guide")
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            guard let selected = picker else { return }
            picker = nil
            do {
                let urls = try result.get()
                guard urls.count == 1, let url = urls.first else { throw SeattleCopyError.unavailable }
                session.read(url, from: selected, in: app.store)
            } catch { session.failedPicker(selected, error: error) }
        } onCancellation: {
            if let picker { session.failedPicker(picker, error: CocoaError(.userCancelled)) }
            picker = nil
        }
        .openSheet(item: sheet) { selected in
            if session.sheet == selected {
                if let copy = session.review {
                    SeattleFileReview(copy: copy, hasSetup: hasSetup) { move in
                        session.close()
                        onMoveCreated(move)
                    }
                } else {
                    SeattleUnlockForm(selection: selected, session: session)
                }
            }
        }
        .onChange(of: app.household?.id) { _, id in session.changed(to: id) }
        .onChange(of: phase) { _, phase in
            if phase == .background && session.busy && session.sheet == nil { session.close() }
        }
        .onDisappear {
            if session.busy && session.sheet == nil { session.close() }
        }
        if session.sheet == nil {
            if session.busy {
                ProgressView("Checking your saved move…")
                Button("Stop reading") { session.close() }
            }
            if let problem = session.notice {
                Text(problem).font(.footnote).foregroundStyle(HomerTheme.danger)
            }
        }
    }
}

/// Only an authenticated, validated move can replace this view. No passphrase
/// binding or encrypted bytes cross into the move review or the save callback.
private struct SeattleUnlockForm: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.scenePhase) private var phase
    let selection: SeattleCopySession.Selection
    let session: SeattleCopySession
    @State private var password = ""
    @State private var help: TruckGuideStart?
    @FocusState private var entering: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PublicHelpButton { request in
                        forget()
                        help = request
                    }
                }
                Section {
                    SecureField("File password", text: $password)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .privacySensitive()
                        .focused($entering)
                        .submitLabel(.go)
                        .onSubmit(unlock)
                        .accessibilityIdentifier("move.import-password")
                        .disabled(session.busy)
                    if let notice = session.notice {
                        Text(notice).foregroundStyle(HomerTheme.danger)
                    }
                    if session.busy {
                        ProgressView("Unlocking on this device…")
                    } else {
                        Button("Unlock and review", action: unlock)
                            .accessibilityIdentifier("move.import-unlock")
                            .disabled(password.isEmpty)
                    }
                } header: {
                    Text("Protected copy")
                } footer: {
                    Text(
                        "Enter the password used to save the file. Spaces and capitalization count. Homer can’t recover it. You can review the move before deciding whether to add it to this household."
                    )
                }
            }
            .navigationTitle("Unlock your copy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        forget()
                        session.close()
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .openCover(item: $help) { PublicHelpSheet(spanish: $0.spanish, editing: true) }
        }
        .onChange(of: phase) { _, phase in if phase == .background { forget() } }
        .onDisappear { forget() }
    }

    private func forget() {
        entering = false
        password = ""
        session.pauseUnlock()
    }

    private func unlock() {
        guard !password.isEmpty, !session.busy, help == nil, phase == .active else { return }
        let input = password
        password = ""
        entering = false
        session.unlock(input, for: selection, in: app.store)
    }
}

private typealias GuideCandidate = SeattleCopySession.Review

/// A copy is a user report. A mover check, payment or damaged piece in it has
/// exactly the same evidentiary limits as a manually typed report.
private struct SeattleFileReview: View {
    @Environment(AppEnvironment.self) private var app
    @Environment(\.dismiss) private var dismiss
    let copy: GuideCandidate
    let hasSetup: Bool
    let onSave: (UUID) -> Void
    @State private var packing: MovePlanSelectedPacking
    @State private var priority: MovePlanSelectedPriority

    init(copy: GuideCandidate, hasSetup: Bool, onSave: @escaping (UUID) -> Void) {
        self.copy = copy
        self.hasSetup = hasSetup
        self.onSave = onSave
        let answers = copy.file.choices?.answers ?? MethodAnswers()
        _packing = State(initialValue: answers.packing)
        _priority = State(initialValue: answers.priority)
    }

    private func answer(_ value: Bool?) -> String {
        value.map { $0 ? "Yes" : "No" } ?? "Unsure"
    }
    @State private var saving = false
    @State private var problem: String?

    private var file: SeattleFile { copy.file }
    private var book: SeattleBook { file.book }

    var body: some View {
        NavigationStack {
            Form {
                if hasSetup {
                    Section {
                        Label(
                            "Starting from this file will replace the setup you began. Cancel to keep it.",
                            systemImage: "info.circle")
                    }
                }
                if copy.wasProtected {
                    Section {
                        Text(
                            "The file is unlocked for review. After saving, the records follow this household’s storage and sync settings. The file password stays separate."
                        )
                    }
                }
                overview
                if !copy.preview.agreements.isEmpty {
                    Section {
                        sections(copy.preview.agreements)
                    } header: {
                        Text("Quotes and changes")
                    } footer: {
                        if copy.preview.hasCalls {
                            Text(
                                "The file describes phone calls and company checks. Look up the office independently and confirm the carrier and payee before handing anything over."
                            )
                        }
                    }
                }
                if !book.items.isEmpty { belongings }
                if !copy.preview.rentals.isEmpty {
                    Section {
                        sections(copy.preview.rentals)
                    } header: {
                        Text("Rental walkthroughs")
                    } footer: {
                        Text(
                            "Review each visit and its descriptions. These are personal notes. Photos stay separate. Check the original signed checklist."
                        )
                    }
                    .privacySensitive()
                }
                if !file.shifts.isEmpty {
                    Section("Crew logs") {
                        LabeledContent("Logs", value: String(file.shifts.count))
                        LabeledContent("Unfinished", value: String(file.shifts.filter { !$0.shift.finished }.count))
                        Text("Review times, earlier readings and bill figures under Records. This copy cannot verify who was present. It creates no payment.")
                            .font(.subheadline)
                    }
                }
                if let delivery = file.deliveryReports {
                    Section("Delivery problems") {
                        LabeledContent("Reports", value: String(delivery.reports.count))
                        LabeledContent("Follow-ups", value: String(delivery.contacts.count))
                        Text(
                            "Review the reports under Records. Amounts in a report do not change the payment ledger. A release note does not confirm which pieces arrived."
                        )
                        .font(.subheadline)
                    }
                }
                if !copy.preview.records.isEmpty {
                    Section("Records") { sections(copy.preview.records) }
                }
                if let answers = file.choices {
                    Section {
                        LabeledContent("Driver available", value: answer(answers.canDrive))
                        LabeledContent("Own vehicle available", value: answer(answers.vehicle))
                        LabeledContent("Container placement", value: answer(answers.placement))
                        LabeledContent("Hired loading help", value: answer(answers.hiredLoading))
                        LabeledContent("Firm days needed", value: answer(answers.firmDays))
                        if let budget = answers.budget {
                            LabeledContent("Spending limit", value: MoveMoney.display(budget))
                        }
                    } header: {
                        Text("Saved answers")
                    } footer: {
                        Text(
                            "Review these answers in Timeline after saving. Recheck placement and dates with both buildings before booking."
                        )
                    }
                }
                Section("Plan the rest") {
                    Picker("Packing", selection: $packing) {
                        Text("My household").tag(MovePlanSelectedPacking.household)
                        Text("Hired help").tag(MovePlanSelectedPacking.mover)
                        Text("Shared").tag(MovePlanSelectedPacking.shared)
                    }
                    Picker("Priority", selection: $priority) {
                        Text("Lower cost").tag(MovePlanSelectedPriority.cost)
                        Text("Less work").tag(MovePlanSelectedPriority.convenience)
                        Text("Exact timing").tag(MovePlanSelectedPriority.timing)
                    }
                    if let previous = file.choices?.answers,
                        previous.packing != packing || previous.priority != priority
                    {
                        Text("Changing these answers reopens the reminders specific to this plan.").font(.footnote)
                    }
                }
                Section {
                    Text(
                        "This saves a new move each time. Your original copy stays in Files. Remove it there when you’re done. If iCloud sync is on, these records can reach your other household devices."
                    )
                    Text(
                        "Check the notes for personal details or access codes. The file contains no photos or signed documents. You can add them separately."
                    )
                    if let problem { Text(problem).foregroundStyle(HomerTheme.danger) }
                    if saving {
                        ProgressView("Saving the move…")
                    } else {
                        Button("Save as a new move", action: save)
                            .accessibilityIdentifier("move.import-confirm")
                    }
                }
            }
            .disabled(saving)
            .navigationTitle("Review your copy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.barButton(off: saving)
                }
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private var overview: some View {
        Section {
            LabeledContent("From", value: file.origin.shortLabel)
            LabeledContent("To", value: file.destination.shortLabel)
            LabeledContent("Stage", value: MoveStageChangedStage(rawValue: book.stage.rawValue).label)
            LabeledContent("Method", value: MovePlanSelectedMethod(rawValue: book.profile.method.rawValue).label)
            LabeledContent(
                "Pickup",
                value: book.profile.pickupOn?.description ?? file.selected?.terms.pickup?.dates(showYear: true)
                    ?? "Open")
            LabeledContent(
                "Delivery",
                value: book.profile.deliveryOn?.description ?? file.selected?.terms.delivery?.dates(showYear: true)
                    ?? "Open")
            if let chosen = file.selected {
                LabeledContent("Selected", value: copy.preview.selected ?? chosen.terms.vendor)
                LabeledContent("Selected price", value: MoveMoney.display(chosen.terms.total))
            }
            LabeledContent("Extra requested", value: MoveMoney.usd(file.requestedCents))
            LabeledContent("Net paid across movers", value: MoveMoney.usd(file.paidCents))
            if let followUp = copy.preview.requestHistory.followUp {
                LabeledContent("Requests needing follow-up", value: followUp)
                Text(ExtraRequestHistory.caution)
                Text("Charge numbers refer to this copy. Find them under Charges and payments.")
            }
        } footer: {
            Text(
                "These amounts, checks and times are reports from the copy. Confirm them against your receipts and official records. Recheck Seattle parking for the new move."
            )
        }
    }

    private var belongings: some View {
        Section {
            DisclosureGroup("\(file.movingUnits) moving · \(file.totalUnits) total") {
                lines(copy.preview.belongings)
            }
        } header: {
            Text("Belongings in \(file.rooms.count) rooms")
        } footer: {
            Text(
                "Homer keeps your numbered boxes. For other pieces, missing volume or weight gets a rough estimate from the name. Review these before sizing a truck. A packed check records the current state at import."
            )
        }
    }

    private func sections(_ groups: [SeattlePreview.Group]) -> some View {
        ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
            DisclosureGroup(group.title) { lines(group.lines) }
        }
    }

    private func lines(_ rows: [SeattlePreview.Line]) -> some View {
        ForEach(Array(rows.enumerated()), id: \.offset) { _, line in
            VStack(alignment: .leading, spacing: 4) {
                Text(line.title)
                if !line.detail.isEmpty {
                    Text(line.detail).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        problem = nil
        let context = app.context()
        let store = app.store
        let file = copy.file
        let household = copy.household
        let pack = packing
        let focus = priority
        Task {
            do {
                let id = try await Task.detached(priority: .userInitiated) {
                    let batch = try file.prepare(in: household, context: context, packing: pack, priority: focus)
                    try store.saveSeattleImport(batch)
                    return batch.moveID
                }.value
                guard (try? store.launchState().id) == household, app.household?.id == household else {
                    throw SeattleFileError.account
                }
                app.triggerSync()
                onSave(id)
            } catch {
                saving = false
                problem = MoveWorkspace.message(error)
            }
        }
    }
}
