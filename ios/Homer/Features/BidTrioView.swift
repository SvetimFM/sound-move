import HomerContracts
import HomerDomain
import SwiftUI

/// Keep the letters within this review. Originals and checks open by
/// captured record ID. Reading or changing the three never edits a plan.
struct BidTrioView: View {
    let work: MoveWorkspace
    @State private var choice: BidTrio.Selection?
    @State private var pair: BidPair.Display?
    @State private var original: UUID?
    @State private var evidence: CompanyAlert?
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss

    init(work: MoveWorkspace, initial: BidTrio.Selection? = nil) {
        self.work = work
        _choice = State(initialValue: initial ?? BidTrio.start(work.board))
    }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    Color.clear.frame(height: 1).id("trio.top").accessibilityHidden(true)
                    if let choice, let page = BidTrio(work.board, choice, now: Date()) {
                        if !page.notices.isEmpty { findings(page) }
                        chooser(page)
                        companies(page)
                        TrioPrices(page: page)
                        TrioScope(page: page)
                        pairs(page)
                        Button {
                            reader.scrollTo("trio.top", anchor: .top)
                        } label: {
                            Label("Back to the three offers", systemImage: "arrow.up").frame(minHeight: 44)
                        }
                    } else {
                        restart
                    }
                }.homerContent()
            }
        }
        .homerScreen()
        .navigationTitle("Compare three offers")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $original) { id in OfferDetail(work: work, id: id) }
        .navigationDestination(item: $pair) { current in
            OfferComparison(work: work, initial: current, fromTrio: choice)
        }
        .openSheet(item: $evidence) { alert in
            CompanyEvidenceSheet(work: work, alert: alert)
        }
        .onChange(of: phase) { if phase == .active { refresh() } }
        .task { await work.observe() }
        .moveAlert(work)
    }

    private func refresh() {
        do { try work.refresh() } catch { work.problem = "Reopen this move to see the latest offers." }
    }

    private func active(_ shown: BidTrio.Selection) -> Bool {
        guard choice == shown, evidence == nil, pair == nil, original == nil else { return false }
        refresh()
        return work.problem == nil && shown.current(work.board)
    }

    @ViewBuilder private var restart: some View {
        HomerSectionHeading(
            title: "The offers changed",
            detail: "A record or its number changed. Choose current offers before continuing.")
        if work.board.offers.count >= 3 {
            Button("Start with three current offers") {
                refresh()
                if work.problem == nil { choice = BidTrio.start(work.board) }
            }.buttonStyle(HomerPrimaryButtonStyle())
        } else {
            Button("Return to available offers") { dismiss() }.buttonStyle(HomerPrimaryButtonStyle())
        }
    }

    private func findings(_ page: BidTrio) -> some View {
        let extra = page.notices.count - 3
        let showing = Binding<CompanyAlert?>(
            get: { evidence },
            set: { alert in
                guard let alert else {
                    evidence = nil
                    return
                }
                guard active(page.selection) else { return }
                guard alert.evidence(in: work.board, now: Date()) != nil else {
                    work.problem = "That check changed. Reopen it from the current comparison."
                    return
                }
                evidence = alert
            })
        return VStack(alignment: .leading, spacing: 10) {
            Text("Check before paying or handing over your things")
                .font(.headline).foregroundStyle(HomerTheme.warning).accessibilityAddTraits(.isHeader)
            ForEach(page.notices.prefix(3)) { issue in
                CompanyAlertButton(work: work, alert: issue.alert, showing: showing, heading: issue.context)
            }
            if extra > 0 {
                DisclosureGroup(extra == 1 ? "1 more record to check" : "\(extra) more records to check") {
                    ForEach(page.notices.dropFirst(3)) { issue in
                        CompanyAlertButton(work: work, alert: issue.alert, showing: showing, heading: issue.context)
                    }
                }.frame(minHeight: 44)
            }
            Text("Contact the office independently. A finding belongs to its original record.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.homerSurface()
    }

    private func chooser(_ page: BidTrio) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(page.summary).font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("trio.plan")
            if work.board.offers.count > 3 {
                DisclosureGroup("Change offers") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Choose a different version for any letter. Your plan stays the same.")
                            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                        ForEach(BidTrio.Position.allCases) { slot in
                            menu(page, slot)
                        }
                    }.padding(.top, 6)
                }.frame(minHeight: 44).accessibilityIdentifier("trio.change")
            }
        }
    }

    private func menu(_ page: BidTrio, _ slot: BidTrio.Position) -> some View {
        let shown = page.selection
        let side = page.versions[slot.rawValue]
        return Menu {
            ForEach(shown.alternatives(slot, on: work.board)) { row in
                Button {
                    guard active(shown) else { return }
                    guard let revised = shown.replacing(slot, with: row, on: work.board),
                        let updated = BidTrio(work.board, revised, now: Date())
                    else {
                        work.problem = "The list changed. Choose the version again."
                        return
                    }
                    choice = revised
                    let warning = updated.notices.first.map { " Check the warning above. " + $0.alert.summary } ?? ""
                    AccessibilityNotification.Announcement("\(slot.letter) is now offer #\(row.number)." + warning)
                        .post()
                } label: {
                    let title = row.reference + (row.selected ? " · In plan" : "")
                    if row.id == side.id { Label(title, systemImage: "checkmark") } else { Text(title) }
                }
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(side.label + " · " + side.vendor + " · " + side.kind)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
            }.multilineTextAlignment(.leading)
        }
        .accessibilityLabel("Change offer " + slot.letter)
        .accessibilityValue(shown.rows[slot.rawValue].reference)
        .accessibilityIdentifier("trio.pick." + slot.letter)
    }

    private func companies(_ page: BidTrio) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Who takes custody?")
            ForEach(page.versions) { side in
                VStack(alignment: .leading, spacing: 6) {
                    HomerEyebrow(title: side.label + " · " + side.kind + (side.selected ? " · In plan" : ""))
                    Text(side.vendor).font(.headline)
                    Text(side.company)
                    if let carrier = side.carrier { Text(carrier) }
                    ForEach(side.checks, id: \.self) { check in
                        Text(check).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    }
                    ForEach(side.watch, id: \.self) { line in Text(line).foregroundStyle(HomerTheme.warning) }
                }.accessibilityElement(children: .combine)
                Button {
                    guard active(page.selection), page.selection.ids.contains(side.id) else { return }
                    original = side.id
                } label: {
                    Label(side.openLabel, systemImage: "doc.text").frame(minHeight: 44)
                }.accessibilityIdentifier("trio.open." + side.letter)
                Divider()
            }
            Text(page.providerCount).font(.headline)
            ForEach(page.comparisons) { match in
                if let overlap = match.common {
                    Text(match.title + " · " + overlap.detail).foregroundStyle(HomerTheme.warning)
                }
            }
            Text(
                "Check each role, registration and payee independently. Overlapping names and paperwork can affect this count."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.homerSurface()
    }

    private func pairs(_ page: BidTrio) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HomerSectionHeading(
                title: "Read two offers in detail", detail: "Check the differences and draft questions for one mover.")
            ForEach(page.comparisons) { match in
                let a = page.versions[match.first.rawValue]
                let b = page.versions[match.second.rawValue]
                Button {
                    guard active(page.selection) else { return }
                    pair = page.selection.display(match, on: work.board)
                } label: {
                    Label(a.label + " and " + b.label, systemImage: "rectangle.split.2x1")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityLabel("Compare \(a.letter), offer #\(a.number), and \(b.letter), offer #\(b.number)")
                .accessibilityIdentifier("trio.pair." + match.id)
                .buttonStyle(.bordered)
            }
        }
    }
}

private struct TrioPrices: View {
    let page: BidTrio
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Subtotals for known work")
            ForEach(page.comparisons) { match in
                if let message = match.message {
                    Text(message).font(.headline)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(HomerTheme.accentSurface, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityIdentifier("trio.reversal." + match.id)
                }
            }
            ForEach(page.versions) { side in
                VStack(alignment: .leading, spacing: 6) {
                    HomerEyebrow(title: side.label + " · " + side.estimate)
                    Text("Quote · " + side.quote)
                    Text(side.additions)
                    Text("Known subtotal · " + side.subtotal).font(.headline)
                    Text("Deposit requested · " + side.deposit).font(.subheadline)
                    ForEach(side.missing, id: \.self) { line in
                        Text(line).foregroundStyle(HomerTheme.warning)
                    }
                }.accessibilityElement(children: .combine)
                Divider()
            }
            Text(page.method + " Ask if the extras are already included. These figures cannot predict the bill.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.monospacedDigit().homerSurface()
    }
}

private struct TrioScope: View {
    let page: BidTrio
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "What’s covered?")
            Text(page.coverage.summary)
            Text(page.cartons.summary)
            DisclosureGroup("Item and box counts") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(page.versions) { side in
                        VStack(alignment: .leading, spacing: 5) {
                            HomerEyebrow(title: side.label)
                            Text(side.counts)
                            Text("Boxes · " + side.boxes)
                        }.accessibilityElement(children: .combine)
                    }
                    Text(
                        "A recorded zero means omitted. A difference takes priority over a missing answer. These counts don’t establish volume, weight or price."
                    )
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            }.frame(minHeight: 44)
            if !page.services.isEmpty {
                DisclosureGroup("Services and exclusions") {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(page.services) { service in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(service.title).font(.headline)
                                ForEach(BidTrio.Position.allCases) { slot in
                                    let version = page.versions[slot.rawValue]
                                    Text(version.label + " · " + service.values[slot.rawValue])
                                }
                            }.accessibilityElement(children: .combine)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                }.frame(minHeight: 44)
            }
            if let issue = page.accessConcern {
                Label(issue, systemImage: "calendar.badge.exclamationmark").foregroundStyle(HomerTheme.warning)
            }
            DisclosureGroup("Pickup and delivery windows") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(page.versions) { side in
                        VStack(alignment: .leading, spacing: 5) {
                            HomerEyebrow(title: side.label)
                            Text("Pickup · " + side.pickup)
                            Text("Delivery · " + side.delivery)
                            if side.checkAccess { Text("Check booked access").foregroundStyle(HomerTheme.warning) }
                        }.accessibilityElement(children: .combine)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            }.frame(minHeight: 44)
        }.homerSurface()
    }
}
