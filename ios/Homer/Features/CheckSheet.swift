import HomerContracts
import HomerDomain
import SwiftUI

struct CheckSheet: View {
    let work: MoveWorkspace
    let offer: Offer
    private let fixedSubject: Bool
    private let didSave: (() -> Void)?
    @State private var draft: CompanyCheckDraft

    init(work: MoveWorkspace, offer: Offer, subject target: MoverCheckRecordedSubject? = nil,
         didSave: (() -> Void)? = nil) {
        self.work = work
        self.offer = offer
        self.didSave = didSave
        self.fixedSubject = target != nil
        let subject = target ?? .company
        _draft = State(initialValue: .init(work.board, offer: offer, subject: subject))
    }

    private var subject: MoverCheckRecordedSubject { draft.subject }
    private var party: Binding<MoverCheckRecordedSubject> {
        Binding(get: { subject }, set: { next in
            guard next != subject else { return }
            draft = .init(work.board, offer: offer, subject: next)
        })
    }

    var body: some View {
        let current = draft.isCurrent(on: work.board)
        MoveEditor(title: "Independent check", enabled: current && draft.blocker == nil, save: {
            guard draft.isCurrent(on: work.board) else { throw MoveInputError.reference }
            try work.save(draft.action())
            didSave?()
        }) {
            let terms = offer.value.terms
            if !current {
                Section {
                    Label("The move or check changed. Close this review and reopen the offer for the latest details.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(HomerTheme.warning)
                        .accessibilityIdentifier("check.changed")
                }
            }
            if !fixedSubject, let carrier = terms.carrier, work.board.reviewsCarrier(offer) {
                Section("Check one party at a time") {
                    Picker("Whose record?", selection: party) {
                        Text(terms.vendor).tag(MoverCheckRecordedSubject.company)
                        Text("Carrier · " + carrier).tag(MoverCheckRecordedSubject.carrier)
                    }
                    .pickerStyle(.inline)
                    Text("Switching companies clears any unsaved answers.").font(.footnote)
                }
            }
            Section(subject == .carrier ? "Named carrier" : "Company on the offer") {
                Text(work.board.reference(offer)).font(.headline).accessibilityIdentifier("check.version")
                if subject == .carrier {
                    Text(terms.carrier ?? "Carrier unnamed").textSelection(.enabled)
                }
                if draft.separate {
                    TextField("Number on the carrier’s paperwork", text: $draft.carrierPaper)
                        .autocorrectionDisabled().accessibilityIdentifier("check.paper")
                    Text("Use the carrier’s own document. Only the result of this comparison is kept.").font(.footnote)
                } else {
                    Text(terms.identifier ?? "No registration stated").textSelection(.enabled)
                }
            }
            Section { RegistryGuide(route: draft.route).buttonStyle(.borderless) }
            if let last = (subject == .company ? work.board.checks : work.board.carrierChecks)[offer.id] {
                Section("Latest check") {
                    Text(last.occurredAt, style: .date)
                    Text(last.value.registeredName ?? "No name recorded")
                    Text(last.value.registration ?? "No number recorded")
                    if let comparison = last.value.carrierComparison { Text(comparison) }
                    Text(last.value.inquiry?.summary ?? "No separate phone or authority check")
                    if last.fromGuide { Text("Imported note. Recheck independently.") }
                }
            }
            registration
            contact
            conclusion
            if !draft.snapshot.concerns.isEmpty {
                Section("Unresolved on this offer") {
                    ForEach(draft.snapshot.concerns, id: \.self) {
                        Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                    }
                    Text("A new check by itself leaves these open. Close them only after matching the name and number on this offer, checking authority and matching both phones, then confirming the offer and payee with the office.").font(.footnote)
                    Toggle("I resolved these concerns independently", isOn: $draft.resolve)
                        .accessibilityIdentifier("check.resolve")
                }
            }
            if let blocker = draft.blocker {
                Section {
                    Label(blocker, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(HomerTheme.warning)
                }
            }
        }
    }

    private var registration: some View {
        Section("1 · Official company details") {
            Text(draft.hint).font(.footnote)
            CheckListing(work: work, draft: $draft).id(draft.sessionID)
            TextField("Registered name or listed DBA", text: $draft.name).autocorrectionDisabled()
                .accessibilityIdentifier("check.name")
            TextField("Registration, include the prefix", text: $draft.number).autocorrectionDisabled()
                .accessibilityIdentifier("check.listed")
            if let guidance = draft.guidance {
                Text(guidance).foregroundStyle(HomerTheme.warning)
            }
            if draft.route == .washington {
                DisclosureGroup("Read one UTC permit row") {
                    Text("Copy just the line beginning 207 from Company Detail. Check the name yourself. Text you paste can be altered.")
                        .font(.footnote)
                    TextField("207  Household Goods Carriers…", text: $draft.rawRow, axis: .vertical)
                        .accessibilityLabel("Household goods line from the UTC directory").lineLimit(2...5)
                    if let row = draft.permit {
                        Text("\(row.permit) · \(row.status) · \(row.temporary ? "Temporary · check effective dates" : "Permanent")")
                        Button("Use this permit number") { draft.usePermit() }
                            .disabled(draft.listing != nil || draft.permitConflict != nil)
                        Text("Check the original record and confirm authority for this service yourself.").font(.footnote)
                    }
                    if let issue = draft.permitConflict {
                        Text(issue).foregroundStyle(HomerTheme.warning)
                    }
                }
            }
            Picker("Status for this role", selection: $draft.authority) {
                ForEach(CompanyInquiryAuthority.allKnown, id: \.self) { Text($0.label).tag($0) }
            }.pickerStyle(.inline)
        }
    }

    private var contact: some View {
        Section("2 · Call the listed office") {
            Text("A caller can copy a real registration. Use a number from the regulator or another independent source. Ask the office to confirm any changed payment instructions.")
            TextField("Phone on the offer", text: $draft.offeredPhone).keyboard(.phonePad)
                .accessibilityIdentifier("check.phoneOffered")
            TextField("Independently listed phone", text: $draft.officialPhone).keyboard(.phonePad)
                .accessibilityIdentifier("check.phoneListed")
            Text(draft.inquiry.phone.label).font(.headline)
            if let prompt = draft.phonePrompt {
                Text(verbatim: prompt).foregroundStyle(HomerTheme.warning)
            }
            Text("Compare ten digits, with optional +1. Homer keeps the result and leaves the digits out of this check.")
                .font(.footnote)
            DisclosureGroup("What to ask on the call") {
                Text(offer.value.terms.callScript(for: subject)).textSelection(.enabled)
            }
            Picker("What did the office say?", selection: $draft.callback) {
                ForEach(CompanyInquiryCallback.allKnown, id: \.self) { Text($0.label).tag($0) }
            }.pickerStyle(.inline)
        }
    }

    private var conclusion: some View {
        Section("3 · Record what you found") {
            if draft.concerns.isEmpty {
                Picker("Your comparison", selection: $draft.result) {
                    Text("Still checking").tag(MoverCheckRecordedResult.unresolved)
                    Text("Discrepancy").tag(MoverCheckRecordedResult.discrepancy)
                    Text("I matched the listing").tag(MoverCheckRecordedResult.matched)
                }.pickerStyle(.inline)
                if let guidance = draft.guidance, draft.result == .matched {
                    Text(guidance).foregroundStyle(HomerTheme.warning)
                }
                Text("A listing can’t authenticate the person contacting you. Confirm the actual carrier separately.")
            } else {
                ForEach(draft.concerns, id: \.self) {
                    Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                }
                Text("Saving will record a discrepancy. Contact the regulator or independently listed office before paying or handing over your belongings.")
            }
        }
    }
}

struct HandoffNotice: View {
    let work: MoveWorkspace
    let offer: Offer
    @State private var checking = false
    @State private var showing: CompanyAlert?

    var body: some View {
        let review = HandoffCheck(board: work.board, offer: offer, now: Date())
        VStack(alignment: .leading, spacing: 4) {
            Label(review.firstAction, systemImage: review.concerns.isEmpty ? "phone" : "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(review.concerns.isEmpty ? HomerTheme.secondaryInk : HomerTheme.warning)
            if let alert = review.alerts.first {
                CompanyAlertButton(work: work, alert: alert, showing: $showing)
            } else {
                Button("Check the company and payee") { checking = true }.frame(minHeight: 44)
            }
        }
        .openSheet(item: $showing) { CompanyEvidenceSheet(work: work, alert: $0) }
        .openSheet(isPresented: $checking) { CheckSheet(work: work, offer: offer) }
    }
}
