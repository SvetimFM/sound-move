import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

struct PaymentsView: View {
    let work: MoveWorkspace
    let reader: ScrollViewProxy?
    @State private var adding = false
    @State private var request: ItemizationRequest?
    @State private var comparing: Charge?
    @AccessibilityFocusState private var ledgerFocus: Bool

    var body: some View {
        let board = work.board
        let balance = MoveBalance(board)
        let requests = ExtraRequestHistory(board)
        VStack(alignment: .leading, spacing: 8) {
            DetailPair(name: "All payments, net", value: MoveMoney.usd(balance.paidCents))
            DetailPair(name: "All extra requests", value: MoveMoney.usd(balance.requestedCents))
            DetailPair(name: "Other expenses", value: MoveMoney.usd(balance.expensesCents))
            if let followUp = requests.followUp {
                DetailPair(name: "Requests needing follow-up", value: followUp)
                Text(ExtraRequestHistory.caution).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            Text("Refunds reduce net payments. Record each payment separately.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            if !board.charges.isEmpty {
                Button {
                    reader?.scrollTo("money.ledger", anchor: .top)
                    ledgerFocus = true
                } label: {
                    Label("See ledger (\(board.charges.count))", systemImage: "arrow.down")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("money.jump")
            }
            PublicHelpButton(work: work)
            if let offer = board.selected {
                Text(board.reference(offer)).font(.headline)
                HandoffNotice(work: work, offer: offer)
                if let warning = balance.receipts.warning {
                    ReceiptNotice(message: warning)
                } else if balance.unlinkedCount > 0 {
                    Label(
                        "\(balance.unlinkedCount) payments or refunds outside these terms.", systemImage: "info.circle"
                    )
                    .font(.footnote).foregroundStyle(HomerTheme.warning)
                }
            }
            CrewLink(work: work, resume: true, onlyUnfinished: true)
            Button("Record a charge or payment") { adding = true }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("money.add")
            DeliveryBillButton(work: work)
            ChargeCheckButton()
            PaymentHelpButton(work: work)
            Divider()
            if let offer = board.selected {
                MoveToolGroup(title: "Compare with the selected offer", id: "money.offer") {
                    DetailPair(name: offer.value.kind.label, value: MoveMoney.display(offer.value.terms.total))
                    DetailPair(name: "Linked payments, net", value: balance.receipts.net)
                    if balance.receipts.warning != nil {
                        Text("Confirm earlier credits first.").foregroundStyle(HomerTheme.warning)
                    } else if let difference = balance.differenceCents {
                        DetailPair(name: "Price less linked payments", value: MoveMoney.usd(difference))
                    }
                    Text(
                        "Includes linked payments and refunds on earlier revisions with the same parties. Check the amount due against the agreement and services."
                    )
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            MoveToolGroup(title: "Costs, crew & weight", id: "money.costs") {
                WeightButton(work: work)
                CrewLink(work: work)
                CostDeskLink(work: work)
            }
            MoveToolGroup(title: "Receipts, messages & protection", id: "money.files") {
                PaperScanButton(work: work, initialKind: .receipt)
                ReadMessageButton(work: work)
                ProtectionButton()
            }
        }
        .multilineTextAlignment(.leading)
        .openSheet(isPresented: $adding) { MoneySheet(work: work) }
        .openSheet(item: $comparing) { ShipmentComparisonView(work: work, chargeID: $0.id) }
        .openSheet(item: $request) { ItemizationSheet(work: work, source: $0) }
        if !board.charges.isEmpty {
            Text("Your ledger").font(HomerTheme.heading).accessibilityAddTraits(.isHeader)
                .id("money.ledger").accessibilityFocused($ledgerFocus)
                .accessibilityIdentifier("money.ledger")
        }
        ForEach(board.charges.reversed()) { row in
            VStack(alignment: .leading, spacing: 10) {
                if let entry = requests[row.id] {
                    Text(verbatim: entry.description).font(.headline)
                }
                DetailPair(name: row.value.kind.label, value: MoveMoney.display(row.value.amount))
                Text(row.value.reason).font(.headline)
                MessagePointers(board: board, entry: row.id)
                if row.value.kind != .expense {
                    Text(board.reference(for: row.value.offerId)).font(.subheadline)
                    if let explanation = balance.receipts.explanation(row) {
                        Text(explanation).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                    }
                }
                Text(row.occurredAt, format: .dateTime.month().day().year().hour().minute())
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                if row.value.kind == .extraRequested {
                    WeightButton(work: work, request: row.id)
                        .accessibilityHint("Extra request of " + MoveMoney.display(row.value.amount))
                    Button("Compare with the original inventory") { comparing = row }.buttonStyle(.bordered)
                    Button("Draft itemization request") { request = work.itemization(row) }.buttonStyle(.bordered)
                        .accessibilityValue(Text(verbatim: requests[row.id]?.description ?? ""))
                    MoveRowLink(work: work, destination: .issues, title: "Review dispute",
                                incident: IncidentTarget(row.id, on: board))
                        .accessibilityValue(Text(verbatim: requests[row.id]?.description ?? ""))
                        .accessibilityIdentifier("money.review-dispute")
                }
                DeleteEntryButton(work: work, id: row.id)
            }.homerSurface()
        }
        if board.usesMover { RegistryGuide(route: board.route, complaints: true) }
    }
}

struct ReceiptNotice: View {
    let message: String
    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .foregroundStyle(HomerTheme.warning)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("money.receipt.notice")
    }
}

struct MoneySheet: View {
    let work: MoveWorkspace
    @State private var kind = MoveMoneyRecordedKind.extraRequested
    @State private var amount = ""
    @State private var reason = ""
    @State private var offerID: UUID?
    @State private var reportedVolume = ""
    @State private var reportedWeight = ""

    init(work: MoveWorkspace) {
        self.work = work
        _offerID = State(initialValue: work.board.selected?.id)
    }

    var body: some View {
        MoveEditor(title: "Money record", enabled: !amount.isEmpty, save: {
            guard let price = try MoveMoney.parse(amount) else { throw MoveInputError.noAmount }
            let size = kind == .extraRequested ? try ShipmentReading.parse(volume: reportedVolume, weight: reportedWeight) : nil
            try work.save(.money(kind, price, reason: reason.trimmedValue ?? kind.label,
                                 link: .specified(kind == .expense ? nil : offerID)), measurement: size)
        }) {
            Section {
                Picker("What happened?", selection: $kind) {
                    ForEach(MoveMoneyRecordedKind.allKnown, id: \.self) { Text($0.label).tag($0) }
                }.pickerStyle(.inline)
                if kind != .expense {
                    Picker("Linked offer", selection: $offerID) {
                        Text("No linked offer").tag(UUID?.none)
                        ForEach(work.board.offers.filter { $0.value.kind != .proposed }) { offer in
                            Text(work.board.reference(offer)).tag(Optional(offer.id))
                        }
                    }
                    Text("Choose the exact offer and payee. If you’re unsure, leave it unlinked.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                if kind == .payment || kind == .extraRequested,
                   let offer = work.board.offers.first(where: { $0.id == offerID }) {
                    let check = HandoffCheck(board: work.board, offer: offer, now: Date())
                    if !check.concerns.isEmpty {
                        Label(check.firstAction, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                    }
                }
                TextField("Amount in USD", text: $amount).keyboard(.decimalPad)
                    .accessibilityIdentifier("money.amount")
                TextField("Reason or receipt reference", text: $reason, axis: .vertical)
                if kind == .extraRequested {
                    DisclosureGroup("New volume or weight claimed") {
                        StatedSize(volume: $reportedVolume, weight: $reportedWeight)
                    }
                }
            } footer: {
                Text("An extra request opens an issue. Record any later payment separately. Leave out payment credentials and codes.")
            }
        }
    }
}

struct IncidentsView: View {
    let work: MoveWorkspace
    let reader: ScrollViewProxy?
    @State private var selected: IncidentTarget?
    @AccessibilityFocusState private var reportFocus: UUID?
    @State private var filter = IncidentDirectory.Filter()
    @State private var resetFilter = false

    init(work: MoveWorkspace, reader: ScrollViewProxy?, requested: IncidentTarget?) {
        self.work = work
        self.reader = reader
        _selected = State(initialValue: requested)
    }

    @State private var editing: MoveIncident?
    @State private var separate: SeparateReview?
    @State private var drafting: MoveIncident?
    @State private var asking: ItemizationRequest?

    var body: some View {
        if work.app.household?.id == work.board.move.householdId {
            current
        } else {
            HomerSectionHeading(title: "This move is no longer available",
                                detail: "Return to your household before opening a report.")
        }
    }

    @ViewBuilder private var current: some View {
        let board = work.board
        let reports = board.reports(focusing: selected)
        let compact = selected == nil && reports.count > IncidentDirectory.inlineLimit
        if selected != nil {
            PublicHelpButton(work: work)
            if reports.isEmpty {
                HomerSectionHeading(title: "This report is no longer available",
                                    detail: "It may have been removed or replaced. Open all issues to choose another report.")
            } else if let row = reports.first, board.issues[row.id]?.value.state == .resolved,
                      board.openIncidents.isEmpty {
                HomerSectionHeading(title: "No open reports", detail: "You marked this report resolved.")
            }
            Button {
                showAll(keeping: reports.first?.id)
            } label: { Label("All issues", systemImage: "list.bullet") }
                .frame(minHeight: 44)
                .accessibilityIdentifier("issues.all")
        } else {
            let anyOpen = reports.contains { board.issues[$0.id]?.value.state != .resolved }
            HomerSectionHeading(title: anyOpen ? "Keep the evidence together" : "No open reports",
                                detail: "Homer organizes facts you record. Check your agreement and the carrier’s filing process and deadlines directly. A regulator complaint is separate from a claim with the mover.")
            PublicHelpButton(work: work)
            ReleaseButton(work: work, opened: { id in
                if let target = work.board.targetForNewReport(id, after: work.saveStatus) {
                    focus(target)
                }
            })
            LossButton(work: work)
            if compact {
                let pending = reports.count { board.issues[$0.id]?.value.state != .resolved }
                Text("\(reports.count) reports · \(pending) still open, including submitted reports")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                IncidentDirectoryView(directory: IncidentDirectory(board: board, reports: reports),
                                      reader: reader, rowFocus: $reportFocus, filter: $filter,
                                      reset: $resetFilter, open: open)
            }
            OfflineFilesLink(work: work)
            CustodyEvidenceLink(work: work)
            if !reports.isEmpty {
                NavigationLink {
                    ScrollView { QuoteLibrary(work: work).homerContent() }
                        .homerScreen().navigationTitle("Paperwork").navigationBarTitleDisplayMode(.inline)
                } label: {
                    Label("Add paperwork or a receipt", systemImage: "doc.badge.plus").frame(minHeight: 44)
                }
            }
            if reports.isEmpty {
                MoveRowLink(work: work, destination: .truck, title: "Report a missing or damaged item")
                MoveRowLink(work: work, destination: .money, title: "Record a surprise charge")
            }
        }
        ForEach(compact ? [] : reports) { incident in
            let update = board.issues[incident.id]?.value
            VStack(alignment: .leading, spacing: 12) {
                HomerEyebrow(title: update?.state.rawValue ?? "Open")
                Text(board.reviewTitle(for: incident)).font(HomerTheme.heading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($reportFocus, equals: incident.id)
                if let label = board.deliveryReportLabel(incident.id) ?? board.chargeReportLabel(incident.id) {
                    Text(verbatim: label + " · Recorded " + incident.at.formatted(date: .abbreviated, time: .shortened))
                } else {
                    Text(incident.at, format: .dateTime.month().day().year().hour().minute())
                }
                switch incident {
                case .release(let row):
                    ReleaseDetails(work: work, review: ReleaseReview(row, in: board))
                case .condition(let line, _):
                    if let note = line.deliveryNote?.value.detail { Text(note) }
                    if line.reviewSeparate {
                        Text("Review the pickup and delivery records before preparing a claim. Your original report stays here.")
                            .font(.subheadline)
                        Button("Review pickup") { separate = SeparateReview(line, on: board) }
                            .buttonStyle(.bordered).accessibilityIdentifier("issue.pickup")
                    } else if line.deliveryRecount {
                        MoveRowLink(work: work, destination: .truck, title: "Recheck the count before preparing a claim")
                    }
                    if line.beforeNote != nil || line.pickupNote != nil || line.deliveryPhotoID != nil {
                        DisclosureGroup("Review photos and condition") {
                            InspectionButtons(work: work, review: ConditionReview(line, on: board), draft: nil)
                            ConditionHistory(work: work, line: line)
                        }
                    }
                case .charge(let row):
                    Text(row.value.reason)
                    WeightButton(work: work, request: row.id)
                    Button("Draft itemization request") { asking = work.itemization(row) }.buttonStyle(.bordered)
                }
                if let value = update?.amount { DetailPair(name: "Requested remedy", value: MoveMoney.display(value)) }
                if let remedy = update?.remedy { Text(remedy) }
                if let values = board.lossValues[incident.id]?.value.reportedValues {
                    ForEach(values, id: \.self) { value in Text(value).font(.footnote) }
                }
                Button("Edit remedy or status") { editing = incident }.buttonStyle(.bordered)
                    .accessibilityValue(Text(verbatim: board.deliveryReportLabel(incident.id) ?? ""))
                if update?.state != .resolved {
                    if case .release = incident {
                        Button("Review delivery request") { drafting = incident }
                            .buttonStyle(HomerPrimaryButtonStyle())
                            .accessibilityValue(Text(verbatim: board.deliveryReportLabel(incident.id) ?? ""))
                            .accessibilityIdentifier("release.request")
                    } else if case .condition(let line, _) = incident {
                        if !line.reviewSeparate {
                            Button("Ask about this report") { drafting = incident }.buttonStyle(.bordered)
                                .accessibilityIdentifier("issue.question")
                            if (update?.state ?? .open) == .open && !line.deliveryRecount {
                                LossButton(work: work, report: incident.id)
                            }
                        }
                    } else {
                        Button("Review claim draft") { drafting = incident }.buttonStyle(HomerPrimaryButtonStyle())
                    }
                }
            }.homerSurface().id(incident.id)
        }
        if board.usesMover { RegistryGuide(route: board.route, complaints: true) }
        LossHelp(work: work)
            .onChange(of: work.saveStatus.pending != nil) { waiting, nowWaiting in
                if waiting, !nowWaiting, let selected { reveal(selected.entryID, inList: false) }
            }
            .openSheet(item: $editing) { IssueSheet(work: work, incident: $0) }
            .openSheet(item: $separate) { SeparateArrivalSheet(work: work, review: $0) }
            .openSheet(item: $drafting) { PacketSheet(work: work, incidentID: $0.id) }
            .openSheet(item: $asking) { ItemizationSheet(work: work, source: $0) }
    }

    private func open(_ id: UUID) {
        focus(IncidentTarget(id, on: work.board))
    }

    private func focus(_ target: IncidentTarget) {
        guard work.app.household?.id == work.board.move.householdId, target.belongs(to: work.board) else { return }
        selected = target
        resetFilter = false
        if work.saveStatus.pending == nil { reveal(target.entryID, inList: false) }
    }

    private func showAll(keeping target: UUID?) {
        let board = work.board
        let list = board.reportsForReview
        if list.count > IncidentDirectory.inlineLimit {
            let result = IncidentDirectory(board: board, reports: list).results(filter, keeping: target)
            filter = result.filter
            resetFilter = result.reset
        } else {
            filter = .init()
            resetFilter = false
        }
        selected = nil
        if let target { reveal(target, inList: true) }
    }

    private func reveal(_ id: UUID, inList: Bool) {
        reportFocus = nil
        Task { @MainActor in
            await Task.yield()
            guard work.app.household?.id == work.board.move.householdId,
                  inList ? selected == nil : selected?.entryID == id
            else { return }
            reader?.scrollTo(id, anchor: .top)
            reportFocus = id
        }
    }
}

private struct IssueSheet: View {
    let work: MoveWorkspace
    @State private var edit: IssueRevision

    init(work: MoveWorkspace, incident: MoveIncident) {
        self.work = work
        _edit = State(initialValue: IssueRevision(incident, in: work.board))
    }

    var body: some View {
        MoveEditor(title: "Update issue", save: {
            try work.record(.issue) {
                try work.app.store.saveIssue(edit, context: work.app.context())
            }
        }) {
            Section(edit.title) {
                if let line = edit.deliveryRecord { Text(verbatim: line).font(.subheadline) }
                Picker("Status", selection: $edit.state) {
                    Text("Open").tag(MoveIssueUpdatedState.open)
                    Text("I submitted this").tag(MoveIssueUpdatedState.submitted)
                    Text("Resolved").tag(MoveIssueUpdatedState.resolved)
                }.accessibilityIdentifier("issue.state")
                TextField("Requested remedy or resolution", text: $edit.remedy, axis: .vertical)
                TextField("Requested amount in USD", text: $edit.amount).keyboard(.decimalPad)
                Text("Open requests include the remedy and amount you enter here. Changing status leaves the truck count and ledger unchanged.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            if edit.isLoss {
                Section {
                    TextField("Declared value", text: $edit.declared).keyboard(.decimalPad)
                    TextField("Replacement estimate", text: $edit.replacement).keyboard(.decimalPad)
                    TextField("Repair estimate", text: $edit.repair).keyboard(.decimalPad)
                    if edit.clearing {
                        Toggle("Erase all versions of these values on synced devices", isOn: $edit.erasePreviousValues)
                    }
                } header: {
                    Text("Amounts for this loss in USD")
                } footer: {
                    Text("Use the total for the affected group. Leave unknown amounts blank. Record what you declared only if you know it. These values stay separate from your request. You decide whether to share them.")
                }
            }
            Text("These are your records. Homer does not file a claim, contact the mover or verify a settlement.")
        }
    }
}
