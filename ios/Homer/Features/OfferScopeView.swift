import HomerContracts
import HomerDomain
import SwiftUI

struct OfferScopeCard: View {
    let work: MoveWorkspace
    let offer: Offer
    @State private var checking = false
    @State private var writing = false

    var body: some View {
        let result = ScopeReview(work.board, offer: offer)
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "What does this cover?", detail: result.scopeSummary)
            if result.saved {
                DetailPair(name: "Price with known extras", value: result.arithmetic)
                if !result.findings.isEmpty {
                    Text("Partial subtotal. Check the gaps below.").font(.footnote).foregroundStyle(HomerTheme.warning)
                }
                DisclosureGroup("How this adds up") { Text(result.method).font(.footnote) }
            }
            if let question = result.boxQuestion {
                Label(question, systemImage: "shippingbox").foregroundStyle(HomerTheme.warning)
            }
            ForEach(result.differences.prefix(3)) { line in
                Label(line.title, systemImage: "list.bullet").font(.subheadline)
            }
            if result.differences.count > 3 {
                Text("And \(result.differences.count - 3) other differences").font(.subheadline)
            }
            if !result.itemChanges.isEmpty {
                DisclosureGroup("Changed counts · \(result.itemChanges.count)") {
                    Text("Previous offer → This version").font(.footnote)
                    ForEach(result.itemChanges) { edit in
                        DetailPair(name: edit.piece.summary, value: edit.detail)
                    }
                }
                .privacySensitive()
            }
            ForEach(result.terms) { term in
                DetailPair(name: term.id.label, value: term.summary)
            }
            if !result.servicesReviewed {
                Text("Set building access and services once to compare the same fees on every offer.")
                    .font(.footnote)
            }
            AccessReviewButton(work: work)
            Button(result.saved ? "Review counts and charges" : "Compare my list to this offer") { checking = true }
                .buttonStyle(HomerPrimaryButtonStyle())
            if !result.questions.isEmpty {
                Button("Ask for a corrected list") { writing = true }.frame(minHeight: 44)
            }
        }
        .homerSurface()
        .openSheet(isPresented: $checking) { OfferScopeView(work: work, offer: offer) }
        .openSheet(isPresented: $writing) { ScopeLetter(result: result) }
    }
}

private struct ScopeLetter: View {
    let result: ScopeReview
    @Environment(\.dismiss) private var dismiss
    @State private var names = false
    @State private var editing = false
    var body: some View {
        NavigationStack {
            Form {
                if !result.differences.isEmpty {
                    Toggle("Include names of items with different counts", isOn: $names)
                    Text("Review before sharing. Names may reveal valuable or private belongings.")
                        .font(.footnote)
                }
                Text(result.discrepancyRequest(includeLabels: names)).textSelection(.enabled)
                Button("Edit and review sharing options") { editing = true }
            }
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("Compare counts").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .openSheet(isPresented: $editing) {
                DraftSheet(title: "Request a correction", text: result.discrepancyRequest(includeLabels: names))
            }
        }
    }
}

private struct OfferScopeView: View {
    let work: MoveWorkspace
    let offer: Offer
    @State private var draft: OfferScopeDraft
    @State private var search = ""
    @State private var pasting = false
    @State private var confirming = false
    @State private var filter = OfferCountProgress.Filter.all
    @FocusState private var editing: UUID?

    init(work: MoveWorkspace, offer: Offer) {
        self.work = work
        self.offer = offer
        _draft = State(initialValue: .init(work.board, offer: offer))
    }

    var body: some View {
        MoveEditor(title: "Compare the written list", save: { try work.save(.scope(draft)) }) {
            Section {
                Text(offer.value.terms.vendor).font(.headline)
                Text("Use counts from this version only. Leave unknowns blank and use 0 for an item left out.")
                if let id = offer.value.documentId, let doc = work.board.documents.first(where: { $0.id == id }) {
                    OriginalPDFButton(work: work, document: doc)
                }
                Button { pasting = true } label: {
                    Label("Read the mover’s list", systemImage: "list.clipboard").frame(minHeight: 44)
                }
                .accessibilityIdentifier("scope.read")
                .openSheet(isPresented: $pasting) { OfferListView(work: work, draft: $draft) }
            }
            cartons
            serviceTerms
            looseLines
        }
    }

    private var cartons: some View {
        Section {
            DetailPair(name: "Numbered boxes", value: "\(draft.inventory.numbered)")
            DetailPair(name: "Box units in inventory", value: "\(draft.inventory.listed)")
            if draft.inventory.ambiguous {
                Text("These can overlap. Pick the most complete source or enter a single total.")
                    .font(.footnote).foregroundStyle(HomerTheme.warning)
            }
            Picker("Your count", selection: $draft.basis) {
                ForEach(MoveScopeRecordedBoxBasis.allKnown, id: \.self) { Text($0.label).tag($0) }
            }.pickerStyle(.inline)
            if draft.basis == .manual {
                TextField("Your total planned boxes", text: $draft.planned).keyboard(.numberPad)
            }
            TextField("Boxes on the offer", text: $draft.quotedBoxes).keyboard(.numberPad)
        } header: { Text("Boxes") } footer: {
            Text("Homer keeps the two counts separate. \(draft.inventory.insideBoxes) inventory lines already inside boxes are outside the loose list.")
        }
    }

    @ViewBuilder private var serviceTerms: some View {
        if !draft.answers.isEmpty {
            Section("Services and access") {
                Text("Enter separate charges for the whole job in USD. For a flat fee use the same amount twice. Leave both amounts blank for an unpriced extra.")
                    .font(.footnote)
                ForEach($draft.answers) { $answer in
                    VStack(alignment: .leading, spacing: 8) {
                        Picker(answer.id.label, selection: $answer.treatment) {
                            ForEach(OfferServiceTermTreatment.allKnown, id: \.self) { Text($0.label).tag($0) }
                        }
                        if answer.treatment == .extra {
                            TextField("Low extra", text: $answer.low).keyboard(.decimalPad)
                                .accessibilityLabel(answer.id.label + ", low extra in USD")
                            TextField("High extra", text: $answer.high).keyboard(.decimalPad)
                                .accessibilityLabel(answer.id.label + ", high extra in USD")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var looseLines: some View {
        let progress = OfferCountProgress(draft)
        if !progress.all.isEmpty {
            let visible = visiblePieces(progress)
            Section {
                Text("\(progress.checked) of \(progress.all.count) checked · \(progress.different.count) different")
                    .font(.headline).monospacedDigit()
                if !progress.invalid.isEmpty {
                    Text("Check \(progress.invalid.count) entries. Use a whole number from 0 to 10,000.")
                        .foregroundStyle(HomerTheme.warning)
                }
                if progress.all.count > 5 || filter != .all || !progress.invalid.isEmpty {
                    Picker("Show", selection: $filter) {
                        ForEach(OfferCountProgress.Filter.allCases, id: \.self) { group in
                            Text("\(group.rawValue) · \(progress.rows(group).count)").tag(group)
                        }
                    }
                    .onChange(of: filter) { editing = nil }
                }
                TextField("Find a loose item or room", text: $search)
                if search.isEmpty && !progress.open.isEmpty && (filter == .all || filter == .open) {
                    Button("I checked all remaining counts") { confirming = true }
                        .frame(minHeight: 44)
                        .confirmationDialog("Did every unchecked line have exactly the count shown in your inventory?", isPresented: $confirming, titleVisibility: .visible) {
                            Button("Yes, copy unchecked counts") { draft.markUncheckedLinesListed() }
                            Button("Keep checking", role: .cancel) {}
                        }
                }
                if visible.isEmpty {
                    Text("No items in this view. Change the filter or search.")
                        .font(.footnote)
                }
                ForEach(visible) { line in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(line.summary).font(.headline)
                        if line.delicate {
                            Label("Review handling and protection", systemImage: "shippingbox").font(.footnote)
                        }
                        TextField("Count on offer", text: Binding(
                            get: { draft.counts[line.id] ?? "" }, set: { draft.counts[line.id] = $0 }
                        )).keyboard(.numberPad).focused($editing, equals: line.id)
                            .accessibilityLabel(line.summary + ", count on offer")
                    }
                }
            } header: { Text("Loose inventory") } footer: {
                Text("Moving and undecided pieces are included. Review any estimates against your current list.")
            }
        }
    }

    /// Stay on the same row while typing a multi-digit answer in a filtered list.
    private func visiblePieces(_ progress: OfferCountProgress) -> [ScopePiece] {
        let found = progress.rows(filter, matching: search)
        guard let editing, filter != .all, !found.contains(where: { $0.id == editing }) else { return found }
        let ids = Set(found.map(\.id))
        return progress.all.filter { $0.id == editing || ids.contains($0.id) }
    }
}
