import HomerContracts
import HomerDomain
import SwiftUI

/// Comparison never commits a plan. All edits happen back on the source.
struct OfferComparison: View {
    let work: MoveWorkspace
    let fromTrio: BidTrio.Selection?
    @State private var choice: BidPair.Display?
    @State private var trio: BidTrio.Selection?
    @Environment(\.dismiss) private var dismiss
    @State private var questions: BidPreview?
    @Environment(\.scenePhase) private var phase

    init(work: MoveWorkspace, initial: BidPair.Display? = nil, fromTrio: BidTrio.Selection? = nil) {
        self.work = work
        self.fromTrio = fromTrio
        _choice = State(initialValue: initial ?? BidPair.Display.start(work.board))
    }

    private var current: Bool {
        choice?.current(work.board) == true && fromTrio?.current(work.board) != false
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    Color.clear.frame(height: 1).id("comparison.top").accessibilityHidden(true)
                    if current, let choice, let pair = BidPair(work.board, choice.selection, now: Date()) {
                        review(pair, display: choice)
                    } else {
                        HomerSectionHeading(
                            title: "Choose two current offers",
                            detail: "An offer may have been removed. Compare versions that are still in this move.")
                        if fromTrio != nil {
                            Button("Return to the three offers") { dismiss() }
                                .buttonStyle(HomerPrimaryButtonStyle())
                        } else if work.board.offers.count >= 2 {
                            Button("Start another comparison") {
                                refresh()
                                if work.problem == nil { choice = BidPair.Display.start(work.board) }
                            }
                                .buttonStyle(HomerPrimaryButtonStyle())
                        }
                    }
                    if !work.board.offers.isEmpty {
                        BidCountView(work: work)
                        NavigationLink {
                            FullOfferComparison(work: work)
                        } label: {
                            Label("Full comparison", systemImage: "tablecells").frame(minHeight: 44)
                        }.accessibilityIdentifier("bids.all")
                    }
                }.homerContent()
            }.onChange(of: choice) { reader.scrollTo("comparison.top", anchor: .top) }
        }
        .homerScreen()
        .navigationTitle("Compare offers")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $trio) { selection in
            BidTrioView(work: work, initial: selection)
        }
        .openSheet(item: $questions) { preview in
            TimelineView(.periodic(from: .now, by: 30)) { frame in
                DraftSheet(
                    title: "Questions · " + preview.label, text: preview.text,
                    current: current && work.problem == nil
                        && preview.current(work.board, selection: choice?.selection, now: frame.date),
                    note:
                        "For this version only. Check the original and use an independently listed office for questions about the offer or payee."
                )
            }
        }
        .onChange(of: phase) { if phase == .active { refresh() } }
        .task { await work.observe() }
        .moveAlert(work)
    }

    private func refresh() {
        do { try work.refresh() } catch { work.problem = "Reopen this move to compare the latest records." }
    }

    private func active(_ display: BidPair.Display) -> Bool {
        guard display == choice, questions == nil, trio == nil else { return false }
        refresh()
        return work.problem == nil && current
    }

    @ViewBuilder private func review(_ pair: BidPair, display: BidPair.Display) -> some View {
        if pair.disputed { BidChecks(work: work, pair: pair) }
        VStack(alignment: .leading, spacing: 8) {
            if let detail = fromTrio?.explanation(for: pair) {
                Text(detail).font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("bids.letters")
            }
            chooser(pair.a, beside: pair.b, display: display)
            Divider()
            chooser(pair.b, beside: pair.a, display: display)
            Button {
                guard active(display) else { return }
                choice = display.swapped(on: work.board)
                AccessibilityNotification.Announcement("A and B swapped. A is now offer #\(pair.b.number).").post()
            } label: {
                Label("Swap A and B", systemImage: "arrow.up.arrow.down").frame(minHeight: 44)
            }.accessibilityIdentifier("bids.swap")
            if fromTrio == nil && work.board.offers.count >= 3 {
                Button {
                    guard active(display) else { return }
                    guard let proposed = display.addingThird(on: work.board) else {
                        work.problem = "Choose three offers that are still in this move."
                        return
                    }
                    trio = proposed
                } label: {
                    Label("Add a third offer", systemImage: "rectangle.split.3x1").frame(minHeight: 44)
                }.accessibilityIdentifier("bids.third")
            }
            Text("Comparing offers leaves your plan as it is.").font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.homerSurface()
        if !pair.disputed { BidChecks(work: work, pair: pair) }
        if let common = pair.common {
            Label(
                common.detail + " Check each record separately. A check on one offer never clears another.",
                systemImage: "link"
            )
            .foregroundStyle(HomerTheme.warning)
        }
        VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: "Who takes custody?")
            party(pair.a)
            Divider()
            party(pair.b)
        }.homerSurface()
        BidAmounts(pair: pair)
        questionsButtons(pair, display: display)
        BidWork(pair: pair)
        BidRecord(work: work, side: pair.a)
        BidRecord(work: work, side: pair.b)
    }

    private func chooser(_ side: BidSide, beside other: BidSide, display: BidPair.Display) -> some View {
        let board = work.board
        let rows = OfferIndex(board).rows.sorted { $0.number < $1.number }
        return Menu {
            ForEach(rows) { row in
                if row.id != other.id {
                    Button {
                        guard active(display) else { return }
                        guard let changed = display.replacing(side.id, with: row, on: work.board) else {
                            work.problem = "The list changed. Choose the version again."
                            return
                        }
                        choice = changed
                        AccessibilityNotification.Announcement("\(side.letter) is now offer #\(row.number).").post()
                    } label: {
                        let title = row.reference + (row.selected ? " · In plan" : "")
                        if row.id == side.id { Label(title, systemImage: "checkmark") } else { Text(title) }
                    }
                }
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HomerEyebrow(title: side.label + (board.selected?.id == side.id ? " · In plan" : ""))
                    Text(side.offer.value.terms.vendor).font(.headline)
                    Text(side.offer.value.kind.label).font(.subheadline)
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
            }.multilineTextAlignment(.leading)
        }
        .accessibilityLabel("Change offer \(side.letter)")
        .accessibilityValue(
            "Offer #\(side.number) · \(side.offer.value.terms.vendor) · \(side.offer.value.kind.label)"
                + (board.selected?.id == side.id ? " · In plan" : "")
        )
        .accessibilityIdentifier("bids.pick." + side.letter)
    }

    private func party(_ side: BidSide) -> some View {
        let terms = side.offer.value.terms
        return VStack(alignment: .leading, spacing: 7) {
            HomerEyebrow(title: side.label + " · " + terms.role.labelText)
            Text(terms.vendor).font(.headline)
            Text(
                terms.carrier.map { "Named carrier · " + $0 }
                    ?? (terms.role == .carrier ? "Listed as the carrier" : "Carrier not named"))
            ForEach(Array(side.handoff.parties.enumerated()), id: \.offset) { index, p in
                DetailPair(name: index == 0 ? "Company" : "Carrier", value: p.label)
            }
            if let reason = side.omission {
                Text("Outside count · " + reason.detail).foregroundStyle(HomerTheme.warning)
            }
        }
    }

    private func questionsButtons(_ pair: BidPair, display: BidPair.Display) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HomerSectionHeading(
                title: "Ask one mover",
                detail:
                    "Review a short draft for one version. It leaves out private notes, inventory labels and other offers."
            )
            ForEach([pair.a, pair.b]) { side in
                Button {
                    guard active(display) else { return }
                    guard let result = BidPreview(work.board, selection: pair.selection, id: side.id, now: Date())
                    else {
                        work.problem = "An offer changed. Choose two current versions."
                        return
                    }
                    questions = result
                } label: {
                    Label("Questions for \(side.letter) · #\(side.number)", systemImage: "square.and.pencil")
                        .frame(minHeight: 44)
                }.buttonStyle(.bordered).accessibilityIdentifier("bids.ask." + side.letter)
            }
        }
    }
}

private struct BidChecks: View {
    let work: MoveWorkspace
    let pair: BidPair

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if pair.disputed {
                Label("Pause before paying or handing over your things.", systemImage: "exclamationmark.circle")
                    .foregroundStyle(HomerTheme.warning).font(.headline).accessibilityAddTraits(.isHeader)
                Text("Check the original with an office you found independently.")
            } else {
                HomerSectionHeading(title: "First checks")
            }
            if let first = pair.next.first { prompt(first) }
            if pair.next.count > 1 {
                DisclosureGroup(pair.next.count == 2 ? "1 more check" : "2 more checks") {
                    ForEach(Array(pair.next.dropFirst().enumerated()), id: \.offset) { _, item in prompt(item) }
                }.frame(minHeight: 44)
            }
            if !pair.related.isEmpty {
                DisclosureGroup("Where these concerns came from") {
                    Text(
                        "The finding belongs to the offer where it was recorded. A possible link is a reason to check the original."
                    )
                    ForEach(Array(pair.related.enumerated()), id: \.offset) { _, item in prompt(item) }
                }.frame(minHeight: 44)
            }
            let route = work.board.route
            DisclosureGroup(route.title) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(route.guidance)
                    if let url = route.registry {
                        Link(
                            route == .washington ? "UTC company directory ↗" : "FMCSA mover search ↗", destination: url
                        )
                        .frame(minHeight: 44)
                    }
                    if route == .washington {
                        Link("Hiring a mover · UTC ↗", destination: MoveRoute.stateGuide).frame(minHeight: 44)
                    }
                    if route == .interstate {
                        Link("Moving checklist · FMCSA ↗", destination: MoveRoute.federalChecklist).frame(minHeight: 44)
                    }
                    Text("Confirm the entire route. A record is only one check. Official links open online.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            }.frame(minHeight: 44)
        }.homerSurface()
    }
    private func prompt(_ item: BidPrompt) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HomerEyebrow(title: item.label)
            Text(item.detail).fixedSize(horizontal: false, vertical: true)
            NavigationLink {
                OfferDetail(work: work, id: item.source)
            } label: {
                Label("Review offer · " + item.label, systemImage: "arrow.right.circle").frame(minHeight: 44)
            }.accessibilityIdentifier("bids.source." + item.label)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BidRow: View {
    let title: String
    let a: String
    let b: String

    init(_ title: String, _ a: String, _ b: String) {
        self.title = title
        self.a = a
        self.b = b
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
            DetailPair(name: "A", value: a)
            DetailPair(name: "B", value: b)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). A, \(a). B, \(b).")
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BidAmounts: View {
    let pair: BidPair

    var body: some View {
        let a = pair.a
        let b = pair.b
        VStack(alignment: .leading, spacing: 12) {
            HomerEyebrow(title: "B compared with A")
            HomerSectionHeading(title: pair.difference.message)
            VStack(alignment: .leading, spacing: 10) {
                DetailPair(name: "Quoted totals", value: pair.difference.quoteText)
                DetailPair(name: "With known extras", value: pair.difference.knownText)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
            BidRow("Quote", MoveMoney.display(a.offer.value.terms.total), MoveMoney.display(b.offer.value.terms.total))
            BidRow("Separate prices", a.price.additionsLabel, b.price.additionsLabel)
            Divider()
            BidRow("Known subtotal", a.price.subtotalLabel, b.price.subtotalLabel)
            BidRow(
                "Deposit requested", MoveMoney.display(a.offer.value.terms.deposit),
                MoveMoney.display(b.offer.value.terms.deposit))
            Text(
                "No deposit is added here. The subtotals leave out unpriced work and changes to the load. Confirm the full price in writing."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            DisclosureGroup("How the range works") {
                Text(BidDifference.method)
                Text(
                    "The quote may be verbal, proposed, hourly or nonbinding. These figures cannot predict the bill or tell you what to pay."
                )
            }.frame(minHeight: 44)
        }.monospacedDigit().homerSurface()
    }
}

private struct BidWork: View {
    let pair: BidPair
    var body: some View {
        let a = pair.a
        let b = pair.b
        VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: "What’s covered?")
            if a.scope.plannedBoxes != b.scope.plannedBoxes {
                Label("The planned carton counts differ. Check both against the same load.", systemImage: "shippingbox")
                    .foregroundStyle(HomerTheme.warning)
            }
            BidRow("Loose items", a.counts, b.counts)
            BidRow("Boxes", a.boxes, b.boxes)
            BidRow("Services", a.serviceStatus, b.serviceStatus)
            ForEach(a.scope.terms) { term in
                let other = b.scope.terms.first { $0.id == term.id }
                BidRow(term.id.label, term.summary, other?.summary ?? "Unchecked")
            }
            if !pair.lines.isEmpty {
                let count = pair.lines.count
                DisclosureGroup("Different counts on \(count) \(count==1 ? "line":"lines")") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Unchecked means there’s no recorded answer. Zero means the item was omitted.")
                        ForEach(Array(pair.lines.enumerated()), id: \.element.id) { i, line in
                            DetailPair(name: "\(i+1) · \(line.piece.label)", value: line.detail)
                            Divider()
                        }
                    }.padding(.top, 10)
                }.frame(minHeight: 44)
            }
            DisclosureGroup("Terms that differ (\(pair.changes.count))") {
                if pair.changes.isEmpty {
                    Text("Compare each original. Matching entries can still leave questions.")
                }
                ForEach(pair.changes) { change in
                    BidRow(change.field, change.before, change.after).padding(.top, 10)
                }
            }.frame(minHeight: 44)
        }.homerSurface()
    }
}

private struct BidRecord: View {
    let work: MoveWorkspace
    let side: BidSide

    var body: some View {
        let t = side.offer.value.terms
        VStack(alignment: .leading, spacing: 10) {
            HomerEyebrow(title: side.label + " · " + side.offer.value.kind.label)
            HomerSectionHeading(title: t.vendor)
            NavigationLink {
                OfferDetail(work: work, id: side.id)
            } label: {
                Label("Open \(side.letter) · offer #\(side.number)", systemImage: "doc.text").frame(minHeight: 44)
            }.accessibilityIdentifier("bids.open." + side.letter)
            DisclosureGroup("Check \(side.letter) · dates, payment & protection") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(side.handoff.gaps.enumerated()), id: \.offset) { _, gap in
                        Text(gap).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    ForEach(Array(side.prompts.enumerated()), id: \.offset) { _, action in
                        Label(
                            action.detail, systemImage: action.disputed ? "exclamationmark.circle" : "magnifyingglass")
                    }
                    ForEach(Array(side.access.dropFirst().enumerated()), id: \.offset) { _, note in Text(note) }
                    ForEach(Array(side.scope.findings.enumerated()), id: \.offset) { _, note in Text(note) }
                    Divider()
                    ForEach(t.fields(showYear: true), id: \.0) { name, value in DetailPair(name: name, value: value) }
                    Text(
                        "Use the originals to confirm dates, the valuation you chose, exceptions and cancellation. Open this offer for the full question list."
                    )
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }.padding(.top, 8)
            }.frame(minHeight: 44)
        }.homerSurface()
    }
}
