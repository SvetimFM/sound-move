import HomerContracts
import HomerDomain
import SwiftUI

struct PersonalLeadCheck: View {
    let work: MoveWorkspace
    let lead: Prospect
    @State private var review: LeadCheckReview
    @State private var given = ""
    @State private var independent = ""
    @State private var permitRow = ""

    init(work: MoveWorkspace, lead: Prospect) {
        self.work = work
        self.lead = lead
        _review = .init(initialValue: LeadCheckReview(work.board, lead))
    }

    private var comparison: MoverLeadCheckedPhone { .comparing(given, independent) }
    private var live: Bool { review.snapshot.matches(work.board) }

    var body: some View {
        MoveEditor(title: "Your company check", button: "Record", enabled: live && review.confirmed, save: {
            var checked = review
            checked.phone = comparison
            try work.save(.prospect(.check(checked)))
            given = ""
            independent = ""
        }) {
            if !live {
                Text("The company or route changed. Reopen it to check the latest details.").foregroundStyle(HomerTheme.warning)
            }
            Section("What the company claimed") {
                if let company = review.snapshot.version?.value.profile {
                    Text(company.names.joined(separator: " · ")).font(.headline).textSelection(.enabled)
                    Text(([company.role.label] + company.identifiers).joined(separator: " · ")).textSelection(.enabled)
                    if review.snapshot.route == .washington, let url = company.companyPage {
                        Link("Open Company Detail at UTC ↗", destination: url).frame(minHeight: 44)
                    }
                }
            }
            Section { RegistryGuide(route: review.snapshot.route).buttonStyle(.borderless) }
            publicRecord
            telephone
            previous
            Section {
                Toggle("I reviewed these findings", isOn: $review.confirmed)
            } footer: {
                Text("Homer keeps your findings and the date. Recheck after 30 days or any change. A company listing alone cannot authenticate the caller or confirm an offer or payee.")
            }
        }
        .onChange(of: given) { _, _ in changed() }
        .onChange(of: independent) { _, _ in changed() }
        .onChange(of: review.identity) { _, _ in changed() }
        .onChange(of: review.service) { _, _ in changed() }
        .onChange(of: review.complaints) { _, _ in changed() }
        .onChange(of: review.addressesConcerns) { _, _ in review.confirmed = false }
    }

    private func changed() {
        review.confirmed = false
        review.addressesConcerns = false
    }

    private var publicRecord: some View {
        Section("Registration and role") {
            if !review.canCompareID {
                Text("Add the relevant public registration to the company record before recording a match. You can still note a discrepancy.")
            }
            Picker("Business identity", selection: $review.identity) {
                ForEach(MoverLeadCheckedIdentity.allKnown.filter { $0 != .matches || review.canCompareID }, id: \.self) {
                    Text($0.label).tag($0)
                }
            }.pickerStyle(.inline)
            if review.snapshot.route == .washington {
                DisclosureGroup("Read a permit row") {
                    Text("Copy just the line beginning with 207 in Permits / Industry. A pasted line can be altered. Compare it directly with UTC.")
                        .font(.footnote)
                    TextField("207  Household Goods Carriers…", text: $permitRow, axis: .vertical)
                        .autocorrectionDisabled().lineLimit(2...5)
                    if let row = WashingtonPermitRow(permitRow) {
                        Text("\(row.permit) · \(row.status) · \(row.temporary ? "Temporary" : "Permanent")")
                        if row.permit != review.snapshot.version?.value.profile.permit || row.authority == .restricted {
                            Label("Check the status and permit against the profile.", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(HomerTheme.warning)
                        }
                    } else if !permitRow.isEmpty { Text("Couldn’t read a complete household goods permit line.") }
                }
            }
            Picker("Authority for this work", selection: $review.service) {
                ForEach(review.serviceChoices, id: \.self) { Text($0.label).tag($0) }
            }.pickerStyle(.inline)
            Picker("Complaints", selection: $review.complaints) {
                ForEach(MoverLeadCheckedComplaints.allKnown, id: \.self) { Text($0.label).tag($0) }
            }.pickerStyle(.inline)
        }
    }

    private var telephone: some View {
        Section("Compare the office phone") {
            Text("Use the regulator’s record or another independent source. Call that office and ask who takes custody and who gets paid.")
            TextField("Phone they gave you", text: $given).keyboard(.phonePad).autocorrectionDisabled()
            TextField("Phone you found independently", text: $independent).keyboard(.phonePad).autocorrectionDisabled()
            Text(comparison.label).font(.headline)
            Text("Ten US digits with optional +1. Only the comparison result is saved. Caller ID can be imitated.").font(.footnote)
        }
    }

    @ViewBuilder private var previous: some View {
        let concerns = LeadAssessment(lead, route: review.snapshot.route, now: Date()).concerns
        if !concerns.isEmpty || lead.currentChecks.count > 1 {
            Section("Earlier questions") {
                ForEach(lead.currentChecks) { check in
                    Text(check.value.checkedAt, style: .date).font(.caption)
                    Text(check.value.summary)
                }
                ForEach(concerns, id: \.self) { Text($0).foregroundStyle(HomerTheme.warning) }
                Toggle("I resolved the earlier concerns with independent sources", isOn: $review.addressesConcerns)
                Text("To close earlier concerns, verify the full identity, phone, role and service. Review complaint history. The history remains visible.").font(.footnote)
            }
        }
    }
}

struct FederalLeadCheck: View {
    let work: MoveWorkspace
    let lead: Prospect
    @Environment(\.dismiss) private var dismiss
    @State private var query: FederalQuery?
    @State private var result: FederalResult?
    @State private var issue: String?
    @State private var committed = false

    var body: some View {
        NavigationStack {
            Form {
                if let result, result.query.snapshot.matches(work.board) {
                    details(result)
                } else if result != nil {
                    Text("The route or company changed. Reopen this check to compare the current details.")
                } else {
                    Section("Choose one public number") {
                        Text(lead.name).font(.headline)
                        Text("This sends the number you choose through Homer’s gateway to look up the FMCSA registration. The lookup body contains no name, move, contact or address. The gateway authenticates the app and can cache public results for up to a day.")
                        if !work.app.onlineAvailable {
                            OnlineToolsLink(manual: "Use the official registry links below, then record what you found.")
                        } else if query == nil {
                            if lead.profile?.usdot != nil, let dot = try? FederalQuery(work.board, lead) {
                                send(dot)
                            }
                            if lead.profile?.mc != nil, let mc = try? FederalQuery(work.board, lead, useMC: true) {
                                send(mc)
                            }
                        } else {
                            ProgressView("Looking up registration")
                            Button("Stop") { query = nil }.frame(minHeight: 44)
                        }
                    }
                }
                if let issue { Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning) }
                Section { RegistryGuide(route: work.board.route).buttonStyle(.borderless) }
            }
            .navigationTitle("Federal registration")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden).homerScreen()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task(id: query?.id) {
                guard let pending = query else { return }
                do {
                    let value = try await work.checkFederalRecord(pending)
                    guard !Task.isCancelled, pending.id == query?.id else { return }
                    result = value
                } catch {
                    if !Task.isCancelled, pending.id == query?.id { issue = MoveWorkspace.message(error) }
                }
                if pending.id == query?.id { query = nil }
            }
        }
    }

    private func send(_ request: FederalQuery) -> some View {
        Button("Look up " + request.label) {
            issue = nil
            query = request
        }.frame(minHeight: 44)
    }

    @ViewBuilder private func details(_ result: FederalResult) -> some View {
        Section("Review the result") {
            ForEach(result.alerts, id: \.self) {
                Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
            }
            Text("Registration as of " + result.date.formatted()).font(.subheadline)
            ForEach(Array(result.details.enumerated()), id: \.offset) { _, detail in Text(detail).textSelection(.enabled) }
            Text("A cargo listing does not confirm household goods authority. Check the service and actual carrier with FMCSA. Confirm the caller independently.").font(.headline)
        }
        Section {
            Button("Save public check summary") {
                guard !committed else { return }
                committed = true
                do {
                    var reviewed = result.review
                    reviewed.confirmed = true
                    try work.save(.prospect(.check(reviewed)))
                    dismiss()
                } catch { committed = false; issue = MoveWorkspace.message(error) }
            }.disabled(committed).frame(minHeight: 44)
        } footer: {
            Text("Only the date, source, identity comparison, operating role or restriction and cargo finding go into your list. Check safety ratings and complaints directly.")
        }
    }
}
