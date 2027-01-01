import HomerContracts
import HomerDomain
import SwiftUI

struct MoverDesk: View {
    let work: MoveWorkspace
    @State private var draft: OfferDraft?
    @State private var requesting = false
    @State private var destination: UUID?
    @State private var justSaved: UUID?

    var body: some View {
        let board = work.board
        let rows = OfferIndex(board).rows
        VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
            if rows.isEmpty {
                QuickMoverButtons()
                ProspectEntry(work: work)
            }
            VStack(alignment: .leading, spacing: 10) {
                HomerSectionHeading(
                    title: "Your offers",
                    detail: rows.isEmpty ? "Start with a written estimate or enter the details you have."
                    : board.selected == nil ? "No offer selected. Showing the newest entry." : nil)
                Button { draft = OfferDraft() } label: { Label("Enter an offer", systemImage: "plus") }
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("movers.add")
                if rows.count > 1 {
                    NavigationLink {
                        OfferComparison(work: work)
                    } label: {
                        Label("Compare two offers", systemImage: "rectangle.split.2x1").frame(minHeight: 44)
                    }.accessibilityIdentifier("bids.compare")
                    NavigationLink {
                        FindOfferView(work: work)
                    } label: {
                        Label("Find an offer (\(rows.count))", systemImage: "magnifyingglass").frame(minHeight: 44)
                    }.accessibilityIdentifier("movers.find")
                } else {
                    AgreementButton(work: work, saved: { destination = $0 })
                }
                if let first = rows.first {
                    MoverIndexRow(work: work, row: first, destination: $destination).homerSurface()
                }
            }
            if !rows.isEmpty {
                BidCountView(work: work)
                if rows.count >= 3 {
                    NavigationLink {
                        BidTrioView(work: work)
                    } label: {
                        Label("Compare three offers", systemImage: "rectangle.split.3x1").frame(minHeight: 44)
                    }.accessibilityIdentifier("bids.three")
                }
                ProspectEntry(work: work)
                MoveToolGroup(title: "Checks, paperwork & costs", id: "movers.tools") {
                    QuickMoverButtons()
                    if rows.count > 1 { AgreementButton(work: work, saved: { destination = $0 }) }
                    ProtectionButton()
                    ReadMessageButton(work: work)
                    CostDeskLink(work: work)
                }
            } else {
                ReadMessageButton(work: work)
                CostDeskLink(work: work)
                ProtectionButton()
            }
            MoveToolGroup(title: "Get comparable estimates", id: "movers.needs") {
                Text("Check access at both homes and request the same services from each company.")
                AccessReviewButton(work: work)
                Button("Draft an estimate request") { requesting = true }.frame(minHeight: 44)
            }
            if rows.count > 1 {
                HomerSectionHeading(
                    title: rows.count == 2 ? "One other offer" : "\(rows.count - 1) other offers",
                    detail: "Newest first. Open a version to check it or record a revision.")
                ForEach(rows.dropFirst()) { row in
                    MoverIndexRow(work: work, row: row, destination: $destination)
                    Divider()
                }
            }
            ForEach(board.documents.filter { $0.quoteExtraction != nil }, id: \.id) { document in
                if let terms = MoveTerms.from(document) {
                    Button {
                        draft = OfferDraft(documentID: document.id, terms: terms, readingDigest: document.sha256,
                                           quoteSource: QuoteDraftSource(document))
                    } label: {
                        Label("Review terms from \(terms.vendor.trimmedValue ?? "PDF") · \(MoveMoney.display(terms.total))", systemImage: "doc.text")
                            .frame(minHeight: 44)
                    }
                }
            }
            RegistryGuide(route: board.route)
            MoveHomeAttentionSection(board: board).id(board.documents)
            QuoteLibrary(work: work)
        }
        .openSheet(item: $draft, onDismiss: {
            if let justSaved { destination = justSaved }
            justSaved = nil
        }) { OfferEditor(work: work, draft: $0, saved: { justSaved = $0 }) }
        .openSheet(isPresented: $requesting) { EstimateComposer(work: work) }
        .navigationDestination(item: $destination) { id in OfferDetail(work: work, id: id) }
    }
}

struct RegistryGuide: View {
    let route: MoveRoute
    var complaints = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: route.title, detail: route.guidance)
            if let url = route.registry {
                Link(destination: url) {
                    Label(route == .washington ? "UTC household goods carrier search" : "FMCSA mover search", systemImage: "arrow.up.right.square")
                }.frame(minHeight: 44)
            }
            if route == .washington {
                Link("UTC hiring guide ↗", destination: MoveRoute.stateGuide).frame(minHeight: 44)
            }
            if route == .interstate {
                Link("How to choose a mover ↗", destination: MoveRoute.federalGuide).frame(minHeight: 44)
            }
            if let phone = route.phone, let url = URL(string: "tel:" + phone) {
                Link(destination: url) { Label(phone, systemImage: "phone") }.frame(minHeight: 44)
            }
            if complaints, let url = route.complaint { Link("Official complaint options ↗", destination: url).frame(minHeight: 44) }
            Text("Confirm the route with the regulator if this is one leg of a longer move. A listing is not a guarantee.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }
}

struct OfferDraft: Identifiable {
    let id = UUID()
    var documentID: UUID? = nil
    var baseline: Offer? = nil
    var terms: MoveTerms? = nil
    var kind: MoveOfferRecordedKind = .estimate
    var reading: OfferReading? = nil
    var readingDigest: String? = nil
    var quoteSource: QuoteDraftSource? = nil
    var prospect: LeadSnapshot? = nil
    var message: MessageCommit? = nil
}

struct OfferEditor: View {
    let work: MoveWorkspace
    let draft: OfferDraft
    let saved: ((UUID) -> Void)?
    @State private var vendor = ""
    @State private var role = VendorRole.unknown
    @State private var carrier = ""
    @State private var number = ""
    @State private var price = ""
    @State private var deposit = ""
    @State private var reportedVolume = ""
    @State private var reportedWeight = ""
    @State private var type = QuoteType.unknown
    @State private var valuation = ValuationType.unknown
    @State private var pickup: DateWindow?
    @State private var delivery: DateWindow?
    @State private var cancellation: DateWindow?
    @State private var notes = ""
    @State private var written = false
    @State private var surveyed = false
    @State private var cash = false
    @State private var blank = false
    @State private var kind: MoveOfferRecordedKind
    @State private var baselineID: UUID?
    @State private var sourcePage: SourcePage?
    @State private var accepted: TermsReview?

    init(work: MoveWorkspace, draft: OfferDraft, saved: ((UUID) -> Void)? = nil) {
        self.saved = saved
        self.work = work
        self.draft = draft
        _kind = State(initialValue: draft.kind)
        _baselineID = State(initialValue: draft.baseline?.id)
        guard let t = draft.terms else { return }
        _vendor = .init(initialValue: t.vendor)
        _role = .init(initialValue: t.role)
        _carrier = .init(initialValue: t.carrier ?? "")
        _number = .init(initialValue: t.identifier ?? "")
        _price = .init(initialValue: MoveMoney.input(t.total))
        _deposit = .init(initialValue: MoveMoney.input(t.deposit))
        _type = .init(initialValue: t.quoteType)
        _valuation = .init(initialValue: t.valuation)
        _pickup = .init(initialValue: t.pickup)
        _delivery = .init(initialValue: t.delivery)
        _cancellation = .init(initialValue: t.cancellationOn.map { .init(earliestOn: $0, latestOn: $0, flexibility: .exact) })
        _notes = .init(initialValue: t.terms ?? "")
        _written = .init(initialValue: t.written)
        _surveyed = .init(initialValue: t.surveyed)
        _cash = .init(initialValue: t.cashOnly)
        _blank = .init(initialValue: t.blankFields)
    }

    private func terms() throws -> MoveTerms {
        try .init(vendor: vendor.trimmedValue ?? "", role: role, carrier: carrier.trimmedValue, identifier: number.trimmedValue,
                  quoteType: type, total: MoveMoney.parse(price), deposit: MoveMoney.parse(deposit),
                  pickup: pickup, delivery: delivery, valuation: valuation, cancellationOn: cancellation?.earliestOn,
                  terms: notes.trimmedValue, written: written, surveyed: surveyed, cashOnly: cash, blankFields: blank)
    }

    private func proposed() throws -> (MoveAction, ShipmentReading?) {
        if let source = draft.quoteSource, source.id != draft.documentID || !source.matches(work.board) {
            throw MoveInputError.reference
        }
        if let digest = draft.readingDigest {
            guard work.board.documents.contains(where: { $0.id == draft.documentID && $0.sha256 == digest })
            else { throw MoveInputError.reference }
        }
        let reviewed = try terms()
        let anchors = draft.reading?.anchors(for: reviewed, message: draft.message?.source) ?? []
        let size = try ShipmentReading.parse(volume: reportedVolume, weight: reportedWeight)
        return (.offer(reviewed, kind: kind, baseline: baselineID, document: draft.documentID, anchors: anchors), size)
    }

    var body: some View {
        let needsReview = draft.terms != nil || draft.documentID != nil || baselineID != nil || kind == .agreed
        let snapshot = Result {
            let (action, size) = try proposed()
            return try TermsReview(action, measurement: size, on: work.board)
        }
        let current = try? snapshot.get()
        let confirmed = current != nil && current == accepted
        let edited = try? terms()
        let baseline = work.board.offers.first(where: { $0.id == baselineID })
        MoveEditor(title: "Review terms", enabled: vendor.trimmedValue != nil && (!needsReview || confirmed), save: {
            let (action, size) = try proposed()
            try draft.message?.verify(work)
            guard draft.message == nil || kind != .agreed else { throw MoveInputError.invalid }
            guard !needsReview || (accepted != nil && accepted == current) else { throw MoveInputError.reference }
            let id = try work.save(action, measurement: size, prospect: draft.prospect, review: needsReview ? accepted : nil)
            draft.message?.saved()
            saved?(id)
        }) {
            if let source = draft.quoteSource {
                if !source.matches(work.board) {
                    Section {
                        Label("The quote changed. Close this draft and open the latest reading before saving.",
                              systemImage: "arrow.clockwise")
                            .foregroundStyle(HomerTheme.warning)
                    }
                } else if let document = work.board.documents.first(where: { $0.id == source.id }) {
                    let open = document.quoteSchedule.rows.filter(\.needsReview)
                    if !open.isEmpty {
                        Section("Dates to check") {
                            ForEach(open) { row in
                                Text(row.stop.label + " · " + row.explanation)
                            }
                            Text("These dates were left blank. Check them against the original before entering a value.")
                                .font(.footnote)
                        }
                    }
                }
            }
            if let prospect = draft.prospect, let company = prospect.version?.value.profile {
                Section("From your shortlist") {
                    Text(company.name).font(.headline)
                    Text("Check the prefilled name, role and number against this offer. A saved link keeps any earlier concerns visible. This is a separate record.")
                    if !prospect.matches(work.board) { Text("The shortlist changed. Reopen this company first.").foregroundStyle(HomerTheme.warning) }
                }
            }
            if let edited, draft.reading != nil || baseline != nil {
                Section(baseline == nil ? "Check before you decide" : "Review changes first") {
                    if let baseline {
                        Text("Compared with " + work.board.reference(baseline)).font(.subheadline)
                    }
                    AgreementQuestions(review: .init(from: baseline?.value.terms, to: edited,
                                                      today: .civil(Date()), reading: draft.reading))
                }
            }
            if let reading = draft.reading {
                AgreementHints(reading: reading, edited: edited, message: draft.message != nil,
                               document: draft.documentID != nil, sourcePage: $sourcePage)
            }
            if draft.documentID != nil {
                Section {
                    Button("View original PDF") { sourcePage = SourcePage(id: 1) }.frame(minHeight: 44)
                    Text("A saved offer is an independent record of your entries. Deleting the source PDF leaves the saved offer in place.")
                }
            }
            Section {
                Picker("Record as", selection: $kind) {
                    ForEach(MoveOfferRecordedKind.allKnown.filter { draft.message == nil || $0 != .agreed }, id: \.self) { Text($0.label).tag($0) }
                }.pickerStyle(.inline)
                if !work.board.offers.isEmpty {
                    Picker("Revises which offer?", selection: $baselineID) {
                        Text("None").tag(nil as UUID?)
                        ForEach(work.board.offers) { o in
                            Text(work.board.reference(o)).tag(Optional(o.id))
                        }
                    }
                }
                if baselineID != nil {
                    Text("A revision keeps earlier company checks in view. Choose None for a separate bid.").font(.footnote)
                }
                TextField("Company name", text: $vendor)
                Picker("Company role", selection: $role) {
                    ForEach(VendorRole.allKnown, id: \.self) { Text($0.labelText).tag($0) }
                }
                TextField("Actual carrier, if known", text: $carrier)
                TextField("Permit, USDOT or MC number", text: $number)
            } footer: {
                Text("Verify each entry against the original. Blank amounts mean unknown. Saving makes an independent record of your entries. It does not sign, accept or send an agreement.")
            }
            Section("Price and protection") {
                TextField("Total in USD", text: $price).keyboard(.decimalPad)
                TextField("Deposit in USD", text: $deposit).keyboard(.decimalPad)
                Picker("Estimate", selection: $type) {
                    ForEach(QuoteType.allKnown, id: \.self) { Text($0.labelText).tag($0) }
                }
                Picker("Valuation", selection: $valuation) {
                    ForEach(ValuationType.allKnown, id: \.self) { Text($0.labelText).tag($0) }
                }
                Text("Check the signed choice separately. An option printed on a form may still be unselected.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                ProtectionButton()
                TextField("Inclusions, fees or cancellation terms", text: $notes, axis: .vertical)
            }
            Section("Size in this offer (optional)") {
                StatedSize(volume: $reportedVolume, weight: $reportedWeight)
            }
            Section("Dates in the offer") {
                WindowFields(label: "Pickup", value: $pickup, initial: work.board.pickup?.earliestOn)
                WindowFields(label: "Delivery", value: $delivery, initial: pickup?.earliestOn)
                WindowFields(label: "Cancel by", value: $cancellation, initial: pickup?.earliestOn, single: true)
            }
            Section("What did you see?") {
                Toggle("I have a written estimate", isOn: $written)
                Toggle("They surveyed my belongings", isOn: $surveyed)
                Toggle("They require cash only", isOn: $cash)
                Toggle("Blank fields to sign", isOn: $blank)
            }
            if let baseline, let proposed = edited {
                Section("What changed?") {
                    ChangesList(changes: proposed.changes(from: baseline.value.terms,
                        priorSize: work.board.reading(for: baseline.id),
                        updatedSize: try? ShipmentReading.parse(volume: reportedVolume, weight: reportedWeight)))
                }
            }
            ForEach(Array(work.board.conflicts(pickup: pickup, delivery: delivery).enumerated()), id: \.offset) { _, message in
                Label(message, systemImage: "calendar.badge.exclamationmark").foregroundStyle(HomerTheme.warning)
            }
            if needsReview {
                Section {
                    if let warning = current?.receipts?.warning { ReceiptNotice(message: warning) }
                    if let included = current?.receipts?.included { Text(included) }
                    if case .failure(let error) = snapshot {
                        Text(MoveWorkspace.message(error)).foregroundStyle(HomerTheme.warning)
                    }
                    Toggle("I checked these entries against the source", isOn: Binding(
                        get: { confirmed }, set: { accepted = $0 ? current : nil }
                    )).disabled(current == nil).accessibilityIdentifier("agreement.reviewed")
                    if kind == .agreed {
                        Text("Only record agreed terms if both sides already agreed. Keep the signed copy.")
                    }
                } footer: {
                    Text("Check that missing or changed terms are reflected above. Saving keeps your notes and does not accept an offer.")
                }
            }
        }
        .onChange(of: current) { accepted = nil }
        .onChange(of: [vendor, carrier, number, price, deposit, reportedVolume, reportedWeight, notes]) { accepted = nil }
        .openSheet(item: $sourcePage) { page in
            if let id = draft.documentID {
                OriginalPDFSheet(work: work, documentID: id, page: page.id,
                                 excerpt: page.excerpt, digest: draft.readingDigest)
            }
        }
    }
}

struct WindowFields: View {
    let label: String
    @Binding var value: DateWindow?
    var initial: CalendarDate?
    var single = false
    var body: some View {
        Toggle(label, isOn: Binding(get: { value != nil }, set: { on in
            let date = initial ?? .civil(Date())
            value = on ? .init(earliestOn: date, latestOn: date, flexibility: .exact) : nil
        }))
        if let current = value {
            DatePicker(single ? label : "Earliest", selection: Binding(get: { current.earliestOn.noon() }, set: {
                let date = CalendarDate.civil($0)
                let last = single || date.description > current.latestOn.description ? date : current.latestOn
                value = .init(earliestOn: date, latestOn: last, flexibility: date == last ? .exact : .flexible)
            }), displayedComponents: .date)
            if !single {
                DatePicker("Latest", selection: Binding(get: { current.latestOn.noon() }, set: {
                    let last = CalendarDate.civil($0)
                    value = .init(earliestOn: current.earliestOn, latestOn: last, flexibility: current.earliestOn == last ? .exact : .flexible)
                }), in: current.earliestOn.noon()..., displayedComponents: .date)
            }
        }
    }
}

private struct ChangesList: View {
    let changes: [TermChange]
    var earlier: [OfferField: AgreementSource] = [:]
    var current: [OfferField: AgreementSource] = [:]
    var work: MoveWorkspace?
    var body: some View {
        if changes.isEmpty { Text("No changes in the fields compared. Check the full document for other terms.") }
        ForEach(changes) { change in
            VStack(alignment: .leading, spacing: 4) {
                Text(change.field).font(.headline)
                Text(change.before).foregroundStyle(HomerTheme.secondaryInk)
                if let work, let key = OfferField(rawValue: change.field), let line = earlier[key] {
                    AgreementCitation(work: work, line: line, label: "Earlier copy")
                }
                Label(change.after, systemImage: "arrow.turn.down.right").foregroundStyle(HomerTheme.warning)
                if let work, let key = OfferField(rawValue: change.field), let line = current[key] {
                    AgreementCitation(work: work, line: line, label: "New copy")
                }
            }
        }
    }
}

struct OfferDetail: View {
    let work: MoveWorkspace
    let id: UUID
    @State private var draft: OfferDraft?
    @State private var checking = false
    @State private var checkingCarrier = false
    @State private var choice: OfferChoice?
    @State private var justSaved: UUID?
    @State private var destination: UUID?
    @State private var showing: CompanyAlert?
    @State private var showDraft = false

    private func choose(_ board: MoveBoard, _ target: UUID?) {
        do {
            guard board.offers.contains(where: { $0.id == id }),
                  target != nil || board.selected?.id == id else { throw MoveInputError.reference }
            choice = try OfferChoice(board, using: target, now: Date())
        } catch { work.problem = MoveWorkspace.message(error) }
    }

    private func tools(_ offer: Offer, on board: MoveBoard) -> some View {
        let terms = offer.value.terms
        let selected = board.selected?.id == id
        return VStack(alignment: .leading, spacing: 10) {
            Button("Check the company") { checking = true }
                .buttonStyle(HomerPrimaryButtonStyle()).accessibilityHint(terms.vendor)
            if let carrier = terms.carrier, board.reviewsCarrier(offer) {
                Button("Check the named carrier") { checkingCarrier = true }
                    .buttonStyle(.bordered).accessibilityHint(carrier)
                    .accessibilityIdentifier("movers.carrier")
            }
            AgreementButton(work: work, baseline: offer, saved: { destination = $0 })
            Button("Revise these entries by hand") {
                draft = OfferDraft(baseline: offer, terms: terms, kind: .proposed)
            }.frame(minHeight: 44).accessibilityIdentifier("movers.revise")
            Text("Start from this version for a manual revision. Use Check a new agreement for a different document.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            if offer.value.kind == .proposed {
                Text("A proposal can’t set your dates or payments. If both sides agreed, keep the new terms as a separate version.")
                Button("Record agreed version") {
                    draft = OfferDraft(baseline: offer, terms: terms, kind: .agreed)
                }.buttonStyle(.bordered)
            } else {
                Button(selected ? "Clear planning selection" : "Use for planning") {
                    choose(board, selected ? nil : id)
                }.buttonStyle(.bordered).accessibilityIdentifier("movers.choose")
                Text("Review your dates and receipts before changing the plan.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
        }
    }

    var body: some View {
        let board = work.board
        ScrollView {
            if let offer = board.offers.first(where: { $0.id == id }) {
                let terms = offer.value.terms
                let review = OfferReview(board: board, offer: offer, now: Date())
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    VStack(alignment: .leading, spacing: 8) {
                        let number = board.offers.firstIndex { $0.id == id }.map { "Offer #\($0 + 1) · " } ?? ""
                        HomerEyebrow(title: number + offer.value.kind.label + " · " + CalendarDate.civil(offer.occurredAt).human)
                        Text(terms.vendor).font(HomerTheme.display).accessibilityAddTraits(.isHeader)
                            .accessibilityLabel(board.reference(offer))
                        Text(MoveMoney.display(terms.total)).font(.title).monospacedDigit()
                        Text([terms.role.labelText, terms.quoteType.labelText, terms.identifier]
                            .compactMap { $0 }.joined(separator: " · ")).foregroundStyle(HomerTheme.secondaryInk)
                        if let carrier = terms.carrier { Text("Carrier · " + carrier) }
                        if board.selected?.id == id { Label("In your plan", systemImage: "checkmark.circle") }
                    }
                    if let alert = review.alert {
                        CompanyAlertButton(work: work, alert: alert, showing: $showing,
                                           heading: "Before handoff or payment")
                    }
                    if let warning = ReceiptSummary(board, for: id).warning { ReceiptNotice(message: warning) }
                    tools(offer, on: board)
                    LinkedCompany(work: work, offer: offer)
                    StatedSizeButton(work: work, entry: offer.id, name: "Shipment on offer")
                    if offer.value.baselineId != nil {
                        VStack(alignment: .leading, spacing: 12) {
                            HomerSectionHeading(title: review.changes.isEmpty ? "Details to confirm" : "What changed?")
                            if let earlier = board.offers.first(where: { $0.id == offer.value.baselineId }) {
                                Text("Compared with " + board.reference(earlier)).font(.subheadline)
                                AgreementQuestions(review: .init(from: earlier.value.terms, to: terms, today: .civil(Date())))
                                ChangesList(changes: review.changes,
                                            earlier: board.agreementSources(for: earlier.id),
                                            current: board.agreementSources(for: id),
                                            work: work)
                            } else { Text("Original terms no longer available.") }
                            ForEach(board.conflicts(pickup: terms.pickup, delivery: terms.delivery), id: \.self) { Text($0).foregroundStyle(HomerTheme.warning) }
                        }.homerSurface()
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HomerSectionHeading(title: "Before you commit", detail: review.checkLabel)
                        ForEach(review.findings.dropFirst(review.alert == nil ? 0 : 1), id: \.self) { finding in
                            Label(finding, systemImage: "magnifyingglass")
                        }
                        if let carrierCheck = review.carrierCheckLabel { Text(carrierCheck).font(.subheadline) }
                        PaymentHelpButton(work: work, offerID: id)
                        ProtectionButton()
                        Button("Review questions to send") { showDraft = true }.buttonStyle(.bordered)
                    }
                    if terms.pickup != nil || terms.delivery != nil {
                        DateChangeButton(work: work, offer: offer)
                    }
                    OfferScopeCard(work: work, offer: offer)
                    VStack(alignment: .leading, spacing: 12) {
                        HomerSectionHeading(title: "Terms you recorded", detail: "Compare these against the original document.")
                        RecordedTerms(work: work, offer: offer)
                        MessagePointers(board: board, entry: id)
                        if let source = offer.value.documentId {
                            if let doc = board.documents.first(where: { $0.id == source }) {
                                OriginalPDFButton(work: work, document: doc)
                                if doc.quoteExtraction != nil {
                                    DisclosureGroup("Extracted terms") { QuoteCardView(document: doc, board: board, app: work.app) }
                                }
                            } else { Text("Source document unavailable.") }
                        }
                    }.homerSurface()
                    MoveToolGroup(title: "Remove this version", id: "movers.remove") {
                        Text(board.reference(offer))
                        DeleteEntryButton(work: work, id: id, title: "Delete offer")
                    }
                }
                .homerContent()
                .openSheet(item: $draft, onDismiss: {
                    if let justSaved { destination = justSaved }
                    justSaved = nil
                }) { OfferEditor(work: work, draft: $0, saved: { justSaved = $0 }) }
                .openSheet(item: $choice) { OfferChoiceSheet(work: work, choice: $0) }
                .openSheet(isPresented: $checkingCarrier) { CheckSheet(work: work, offer: offer, subject: .carrier) }
                .openSheet(item: $showing) { CompanyEvidenceSheet(work: work, alert: $0, originatingOffer: id) }
                .openSheet(isPresented: $checking) { CheckSheet(work: work, offer: offer, subject: .company) }
                .openSheet(isPresented: $showDraft) { DraftSheet(title: "Questions for the mover", text: review.questions) }
            } else { ContentUnavailableView("Offer unavailable", systemImage: "doc") }
        }
        .navigationDestination(item: $destination) { id in OfferDetail(work: work, id: id) }
        .homerScreen().navigationTitle("Offer review").navigationBarTitleDisplayMode(.inline)
        .task { await work.observe() }
        .moveAlert(work)
    }
}

struct FullOfferComparison: View {
    let work: MoveWorkspace
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HomerSectionHeading(title: "Compare like with like", detail: "Offers stay in the order recorded. Check the scope and who takes custody before comparing prices.")
                AccessReviewButton(work: work)
                ForEach(work.board.offers) { offer in
                    let review = ScopeReview(work.board, offer: offer)
                    NavigationLink { OfferDetail(work: work, id: offer.id) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HomerEyebrow(title: work.board.reference(offer))
                            Text(offer.value.terms.vendor).font(HomerTheme.heading)
                            DetailPair(name: "Quote", value: MoveMoney.display(offer.value.terms.total))
                            DetailPair(name: "With known extras", value: review.arithmetic)
                            Text(review.scopeSummary).font(.subheadline)
                            if let finding = review.findings.first {
                                Label(finding, systemImage: "exclamationmark.circle").foregroundStyle(HomerTheme.warning)
                            }
                            Text("Review this offer").foregroundStyle(HomerTheme.accent)
                        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
                    }.buttonStyle(.plain)
                }
                Text("Known extras are the separate amounts you entered for the selected services. Unpriced services and inventory changes can affect the actual bill.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                ForEach(work.board.offers.first?.value.terms.fields(showYear: true).map { $0.0 } ?? [], id: \.self) { field in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(field).font(HomerTheme.heading)
                        ForEach(work.board.offers) { o in
                            if let value = o.value.terms.fields(showYear: true).first(where: { $0.0 == field })?.1 {
                                NavigationLink { OfferDetail(work: work, id: o.id) } label: {
                                    DetailPair(name: work.board.reference(o), value: value)
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }
                    }.homerSurface()
                }
            }.homerContent()
        }.homerScreen().navigationTitle("Full comparison").navigationBarTitleDisplayMode(.inline)
            .task { await work.observe() }
    }
}

struct DraftSheet: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String

    let current: Bool
    let note: String?
    init(title: String, text: String, current: Bool = true, note: String? = nil) {
        self.title = title
        self.current = current
        self.note = note
        _draft = State(initialValue: ClassERedaction.redactClassE(text))
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let note { Text(note).font(.subheadline) }
                if !current {
                    Label("The move or a check changed. Reopen the comparison before sharing.", systemImage: "exclamationmark.circle")
                        .foregroundStyle(HomerTheme.warning)
                }
                Text("Review and edit first. Sharing opens your choice of apps. Homer won’t send or file anything.")
                    .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                TextEditor(text: $draft).accessibilityLabel("Draft").scrollContentBackground(.hidden)
                let allowed = ClassERedaction.canShareDraft(draft)
                if !allowed && draft.trimmedValue != nil {
                    Text("Remove access codes and hidden control characters before sharing.").foregroundStyle(HomerTheme.danger)
                }
                ShareLink(item: ClassERedaction.redactClassE(draft)) {
                    Label("Share draft", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!allowed || !current)
            }.homerContent().homerScreen().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}
