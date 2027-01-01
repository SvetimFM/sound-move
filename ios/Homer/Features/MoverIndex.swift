import HomerContracts
import HomerDomain
import SwiftUI

/// A row opens one captured ID. Never turn its current position into an action.
struct MoverIndexRow: View {
    let work: MoveWorkspace
    let row: OfferIndex.Row
    @Binding var destination: UUID?
    var search = false

    var body: some View {
        let board = work.board
        if let offer = row.offer(on: board) {
            Button {
                guard row.offer(on: work.board) != nil else {
                    work.problem = "The offers changed. Find the version again by its company and price."
                    return
                }
                destination = row.id
            } label: {
                contents(offer, board: board)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain).multilineTextAlignment(.leading)
            .accessibilityIdentifier((search ? "movers.result." : "movers.offer.") + String(row.number))
            .accessibilityHint("Opens this offer for review. Your plan stays the same.")
        }
    }

    private func contents(_ offer: Offer, board: MoveBoard) -> some View {
        let terms = offer.value.terms
        let handoff = HandoffCheck(board: board, offer: offer, now: Date())
        let prior = board.offers.firstIndex { $0.id == offer.value.baselineId }
        return VStack(alignment: .leading, spacing: 7) {
            let tag = (row.selected ? "In plan · " : "") + "#\(row.number) · " + offer.value.kind.label
            Text(tag).font(.subheadline.weight(.semibold)).foregroundStyle(HomerTheme.secondaryInk)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(terms.vendor).font(HomerTheme.heading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            Text(MoveMoney.display(terms.total) + " · " + terms.quoteType.labelText)
                .font(.headline).monospacedDigit()
            Text(
                [row.role.labelText, row.registration, row.carrier.map { "Carrier " + $0 }]
                    .compactMap { $0 }.joined(separator: " · "))
            Text((prior.map { "Revises #\($0 + 1) · " } ?? "") + CalendarDate.civil(offer.occurredAt).human)
                .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            if let issue = handoff.alerts.first {
                Label(issue.summary, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(HomerTheme.warning)
                Text(issue.action(in: board)).font(.subheadline.weight(.semibold))
            } else if row.selected, let gap = handoff.gaps.first {
                Label(gap, systemImage: "magnifyingglass").font(.subheadline)
            }
            if prior != nil, let warning = ReceiptSummary(board, for: row.id).warning {
                Label(warning, systemImage: "receipt").foregroundStyle(HomerTheme.warning)
            }
            if !search, prior != nil {
                let count = OfferReview(board: board, offer: offer, now: Date()).changes.count
                if count > 0 {
                    Text(count == 1 ? "1 change to review" : "\(count) changes to review").font(.headline)
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }
}

struct FindOfferView: View {
    let work: MoveWorkspace
    @State private var query = ""
    @State private var destination: UUID?
    @FocusState private var editing: Bool

    var body: some View {
        let index = OfferIndex(work.board)
        let matches = index.matches(query)
        List {
            Section {
                TextField("Company, carrier, registration or #", text: $query)
                    .accessibilityLabel("Find by company, carrier, registration or number")
                    .accessibilityIdentifier("movers.search")
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .focused($editing)
                    .onSubmit { editing = false }
                    .frame(minHeight: 44)
                if !query.isEmpty {
                    Button("Clear search") {
                        query = ""
                        editing = true
                    }
                    .frame(minHeight: 44).accessibilityIdentifier("movers.clear")
                }
                Text(matches.isEmpty ? "No matching offers" : "\(matches.count) of \(index.rows.count) offers")
                    .font(.headline)
                    .accessibilityIdentifier("movers.hits")
            } footer: {
                Text(
                    "Try #2 for the second offer or a word from the company name. Opening a result leaves your plan unchanged."
                )
            }
            ForEach(matches) { row in
                MoverIndexRow(work: work, row: row, destination: $destination, search: true)
            }
        }
        .navigationDestination(item: $destination) { id in OfferDetail(work: work, id: id) }
        .scrollDismissesKeyboard(.interactively)
        .scrollContentBackground(.hidden).homerScreen()
        .navigationTitle("Find an offer").navigationBarTitleDisplayMode(.inline)
        .task { await work.observe() }
        .moveAlert(work)
    }
}

struct OfferChoiceSheet: View {
    let work: MoveWorkspace
    let choice: OfferChoice
    var body: some View {
        let fresh = choice.matches(work.board, now: Date())
        MoveEditor(
            title: choice.clearing ? "Clear selection?" : "Use for planning?",
            button: choice.clearing ? "Clear" : "Select", enabled: fresh,
            save: { try work.save(.chooseReference(choice)) }
        ) {
            if !fresh {
                Section {
                    Label(
                        "The plan changed. Close this review and check the latest details.",
                        systemImage: "arrow.clockwise"
                    )
                    .foregroundStyle(HomerTheme.warning)
                }
            }
            side("After this change", choice.preview)
            Section {
                if choice.changesMethod {
                    let before = choice.current.method?.label ?? "Undecided"
                    Label("Moving method changes from \(before) to Professional mover.", systemImage: "truck.box")
                }
                ForEach(choice.conflicts, id: \.self) { issue in
                    Label(issue, systemImage: "calendar.badge.exclamationmark").foregroundStyle(HomerTheme.warning)
                }
                if choice.clearing {
                    Text("New payments start without a linked offer. Your moving method stays the same.")
                } else {
                    Text("New payments start linked to these terms. Dates you set in Timeline take priority.")
                }
                Text("No booking, contact or payment. This does not accept any terms.")
            }
            side("Current plan", choice.current)
            Section {
                Text(
                    "Your offers, checks and receipts stay on file. Only earlier linked versions for the same parties carry payments forward. Confirm credits with the office before paying again."
                )
            }
        }
    }

    private func side(_ title: String, _ value: OfferChoice.Side) -> some View {
        Section(title) {
            Text(value.reference).font(.headline)
            if let check = value.handoff {
                ForEach(check.concerns, id: \.self) { concern in
                    Label(concern, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
                }
                if let gap = check.gaps.first { Text(gap).font(.subheadline) }
            }
            if let warning = value.receipts.warning { ReceiptNotice(message: warning) }
            LabeledContent("Net paid", value: value.net)
            LabeledContent("Pickup", value: value.pickupText)
            LabeledContent("Delivery", value: value.deliveryText)
        }
    }
}
