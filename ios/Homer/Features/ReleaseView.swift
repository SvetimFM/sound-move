import HomerContracts
import HomerDomain
import SwiftUI

struct ReleaseButton: View {
    let work: MoveWorkspace
    var opened: ((UUID) -> Void)? = nil
    @State private var showing = false
    @State private var recorded: UUID?

    var body: some View {
        Button {
            showing = true
        } label: {
            Label("Record a delivery problem", systemImage: "shippingbox")
                .multilineTextAlignment(.leading).frame(minHeight: 44)
        }
        .accessibilityIdentifier("release.new")
        .openSheet(isPresented: $showing, onDismiss: {
            if let id = recorded { opened?(id) }
            recorded = nil
        }) { ReleaseSheet(work: work, recorded: $recorded) }
    }
}

private struct ReleaseSheet: View {
    let work: MoveWorkspace
    @Binding var recorded: UUID?
    @State private var entry = ReleaseInput()

    var body: some View {
        MoveEditor(
            title: "Delivery problem", button: "Save report", enabled: entry.kind != nil,
            save: {
                recorded = try work.save(.release(entry.report(), offerID: entry.offerID))
            }
        ) {
            ReleaseFields(entry: $entry, offers: work.board.offers)
            Section {
                Text("Find the report in Issues. Add the office’s response or prepare a written request there.")
            }
        }
    }
}

/// The same choices and money parser serve an empty phone and a household.
/// No contact name, current balance or currently selected mover is copied.
struct ReleaseFields: View {
    @Binding var entry: ReleaseInput
    let offers: [Offer]

    var body: some View {
        Section {
            ForEach(ReleaseReportKind.allKnown, id: \.self) { kind in
                Button {
                    entry.kind = kind
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: entry.kind == kind ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(HomerTheme.secondaryInk).accessibilityHidden(true)
                        Text(kind.label).foregroundStyle(.primary).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("release.kind." + kind.rawValue)
                .accessibilityAddTraits(entry.kind == kind ? .isSelected : [])
            }
        } header: {
            Text("What happened?")
        } footer: {
            Text("Only this choice is required. A missed date or no reply can be recorded without assuming a refusal.")
        }

        Section {
            TextField("Public company name", text: $entry.company)
                .accessibilityIdentifier("release.company")
            if !versions.isEmpty || entry.offerID != nil {
                Picker("Link one reviewed version", selection: $entry.offerID) {
                    Text("No linked offer").tag(UUID?.none)
                    ForEach(versions) { offer in
                        Text(version(offer)).tag(Optional(offer.id))
                    }
                    if let id = entry.offerID, !versions.contains(where: { $0.id == id }) {
                        Text("Removed version · choose again").tag(Optional(id))
                    }
                }.pickerStyle(.navigationLink)
                if let offer = versions.first(where: { $0.id == entry.offerID }) {
                    OfferIdentity(offer: offer)
                }
            }
            TextField("Your note", text: $entry.note, axis: .vertical)
                .lineLimit(2...8).accessibilityIdentifier("release.note")
        } header: {
            Text("Optional details")
        } footer: {
            Text(
                "Include when this happened. Leave out access codes, addresses and account details. Save the original messages separately."
            )
        }

        Section {
            TextField("Amount they requested", text: $entry.demand).keyboard(.decimalPad)
                .accessibilityIdentifier("release.demand")
            Picker("How they described it", selection: $entry.basis) {
                ForEach(ReleaseReportBasis.allKnown, id: \.self) { Text($0.label).tag($0) }
            }
            TextField("Amount you offered", text: $entry.offered).keyboard(.decimalPad)
                .accessibilityIdentifier("release.offered")
            TextField("Amount you actually paid", text: $entry.paid).keyboard(.decimalPad)
                .accessibilityIdentifier("release.paid")
        } header: {
            Text("If money came up · USD")
        } footer: {
            Text(
                "Leave unknown amounts blank. These figures can overlap. The report records the time you save and leaves your payment ledger unchanged. Keep receipts and record any payment separately in Money."
            )
        }
    }

    private var versions: [Offer] { offers.filter { [.estimate, .agreed].contains($0.value.kind) } }
    private func version(_ offer: Offer) -> String {
        let index = offers.firstIndex(where: { $0.id == offer.id }).map { $0 + 1 } ?? 1
        return
            "\(index) · \(offer.value.terms.vendor) · \(offer.value.kind.label) · \(MoveMoney.display(offer.value.terms.total)) · \(offer.occurredAt.formatted())"
    }
}

private struct OfferIdentity: View {
    let offer: Offer
    var body: some View {
        let terms = offer.value.terms
        VStack(alignment: .leading, spacing: 6) {
            Text("\(offer.value.kind.label) · \(offer.occurredAt.formatted())").font(.subheadline)
            DetailPair(name: "Offer from", value: terms.vendor)
            DetailPair(name: "Role on offer", value: terms.role.labelText)
            if let name = terms.carrier { DetailPair(name: "Named carrier", value: name) }
            DetailPair(name: "Offer total", value: MoveMoney.display(terms.total))
        }
    }
}

private struct ReleaseContactSheet: View {
    let work: MoveWorkspace
    let review: ReleaseReview
    @State private var kind: ReleaseContactKind?
    @State private var note = ""

    var body: some View {
        MoveEditor(
            title: "Add a follow-up", button: "Save", enabled: kind != nil && note.trimmedValue != nil,
            save: {
                guard let kind, let value = note.trimmedValue else { throw ReleaseProblem.contact }
                try work.save(.releaseContact(review.revision, .init(kind: kind, detail: value)))
            }
        ) {
            Section {
                Text(review.notice.title)
                Text(verbatim: review.recordedLine).font(.subheadline)
            }
            Section {
                Picker("What changed?", selection: $kind) {
                    Text("Choose one").tag(ReleaseContactKind?.none)
                    ForEach(ReleaseContactKind.allKnown, id: \.self) { Text($0.label).tag(Optional($0)) }
                }.accessibilityIdentifier("release.update-kind")
                TextField("What happened or needs correcting?", text: $note, axis: .vertical)
                    .lineLimit(2...10)
                    .accessibilityIdentifier("release.update-text")
                if kind == .correction {
                    Text(
                        "A correction preserves the original for review and leaves the earlier figures out of new drafts."
                    )
                }
            } footer: {
                Text(
                    "Include when it happened. Leave out addresses, access codes and account details. The follow-up records the current time. Only you change the issue status and check each piece at the truck."
                )
            }
        }
    }
}

private struct ReleaseRemoval: Identifiable {
    let review: ReleaseReview
    var revision: ReleaseRevision { review.revision }
    let followup: ReleaseFollowup?
    var id: UUID { followup?.id ?? revision.reportID }
    var name: String { followup == nil ? "Remove report" : "Remove follow-up" }
    var detail: String {
        var lines = [review.notice.title, review.recordedLine]
        if let followup {
            let label = review.followupLabel(for: followup.id) ?? "Follow-up"
            lines.append(
                label + " · " + followup.value.contact.kind.label + " · Recorded " + followup.occurredAt.formatted())
            if let warning = review.removalWarning(for: followup.id) { lines.append(warning) }
        } else {
            lines.append("This removes the report, all its follow-ups and all its status changes.")
        }
        lines.append("Separate offers, payments, truck records and earlier exports are unchanged.")
        return lines.joined(separator: "\n")
    }
}


private struct HistoryTurns: View {
    let window: ReportWindow
    let noun: String
    var correction: Int? = nil
    @Binding var page: Int
    @AccessibilityFocusState private var focused: Bool

    var body: some View {
        if window.pages > 1 {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(window.range.lowerBound + 1)–\(window.range.upperBound) · Page \(window.page + 1) of \(window.pages)")
                    .font(.subheadline.weight(.medium))
                    .accessibilityFocused($focused)
                    .accessibilityAddTraits(.isHeader)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { turn.fixedSize() }
                    VStack(alignment: .leading) { turn }
                }
                if window.page > 1 {
                    Button("Latest \(noun)") { go(0) }.frame(minHeight: 44)
                }
                if window.page + 2 < window.pages, correction != window.pages - 1 {
                    Button("Oldest \(noun)") { go(window.pages - 1) }.frame(minHeight: 44)
                }
                if let correction, correction != window.page {
                    Button("Go to latest correction") { go(correction) }.frame(minHeight: 44)
                        .accessibilityIdentifier("release.correction")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var turn: some View {
        if window.page > 0 {
            Button("Newer \(noun)") { go(window.page - 1) }.frame(minHeight: 44)
        }
        if window.page + 1 < window.pages {
            Button("Older \(noun)") { go(window.page + 1) }.frame(minHeight: 44)
        }
    }

    private func go(_ number: Int) {
        page = number
        focused = true
    }
}

struct ReleaseDetails: View {
    let work: MoveWorkspace
    let review: ReleaseReview
    private struct Edit: Identifiable {
        let review: ReleaseReview
        var id: UUID { review.entry.id }
    }
    @State private var editing: Edit?
    @State private var removal: ReleaseRemoval?
    @State private var agency: AgencyCallSession?
    @AccessibilityFocusState private var agencyFocus: Bool
    @State private var reminder = false
    @State private var contactsPage = 0
    @State private var outcomePage = 0

    var body: some View {
        let followups = ReportWindow(count: review.contacts.count, page: contactsPage)
        let outcomes = ReportWindow(count: review.outcomes.count, page: outcomePage)
        VStack(alignment: .leading, spacing: 12) {
            if review.entry.fromGuide {
                Label("Imported report · check the source and date", systemImage: "doc").font(.subheadline)
            }
            if review.hasCorrection {
                Label(
                    "Review the correction and original together. Drafts leave out earlier figures.",
                    systemImage: "info.circle"
                )
                .font(.subheadline).foregroundStyle(HomerTheme.warning)
            }
            Button {
                guard work.saveStatus.pending == nil, work.app.household?.id == work.board.move.householdId,
                    let entry = work.board.releases.first(where: { $0.id == review.entry.id }),
                    ReleaseRevision(entry, in: work.board) == review.revision
                else { return }
                agency = AgencyCallSession(entry.id, in: work.board)
            } label: {
                Label(CallWords()(.entry) + " · English / Español", systemImage: "list.bullet.clipboard")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44)
            }
            .accessibilityLabel(Text(verbatim: CallWords()(.entry) + " · English / Español · " + review.reportLabel))
            .accessibilityFocused($agencyFocus)
            .accessibilityIdentifier("release.call")
            if review.hasCorrection {
                DisclosureGroup("Original report before correction") { original }
            } else {
                original
            }
            Button("Add a follow-up") { editing = .init(review: review) }.buttonStyle(.bordered)
                .accessibilityValue(Text(verbatim: review.reportLabel))
                .accessibilityIdentifier("release.follow")
            if !review.contacts.isEmpty {
                DisclosureGroup("Follow-ups (\(review.contacts.count))") {
                    HistoryTurns(window: followups, noun: "follow-ups", correction: review.latestCorrectionPage, page: $contactsPage)
                    ForEach(review.contacts[followups.range].reversed()) { update in
                        VStack(alignment: .leading, spacing: 6) {
                            let label = review.followupLabel(for: update.id) ?? "Follow-up"
                            Text(verbatim: label + " · " + update.value.contact.kind.label).font(.headline)
                            Text(verbatim: "Recorded " + update.occurredAt.formatted()).font(.caption)
                            Text(update.value.contact.detail).textSelection(.enabled)
                            Button("Remove follow-up", role: .destructive) {
                                removal = .init(review: review, followup: update)
                            }.frame(minHeight: 44)
                                .accessibilityValue(Text(verbatim: review.reportLabel + " · " + label))
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    }
                }
            }
            if review.releaseReported {
                Text("A release or partial delivery note leaves your issue status and truck count unchanged.").font(
                    .footnote)
                MoveRowLink(work: work, destination: .truck, title: "Check each piece at delivery")
            }
            records
            if !review.outcomes.isEmpty {
                DisclosureGroup("Outcome history (\(review.outcomes.count))") {
                    HistoryTurns(window: outcomes, noun: "outcomes", page: $outcomePage)
                    ForEach(review.outcomes[outcomes.range].reversed()) { row in
                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(row.value.state.rawValue.capitalized) · Recorded \(row.occurredAt.formatted())")
                                .font(
                                    .subheadline)
                            if let remedy = row.value.remedy { Text(remedy) }
                            if let amount = row.value.amount { Text(MoveMoney.display(amount)) }
                        }.padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            Button("Add a follow-up date") { reminder = true }.frame(minHeight: 44)
            Button("Remove report", role: .destructive) { removal = .init(review: review, followup: nil) }
                .frame(minHeight: 44).accessibilityValue(Text(verbatim: review.reportLabel))
                .accessibilityIdentifier("release.remove")
        }
        .onChange(of: review.contacts.count) { old, count in
            contactsPage = count > old ? 0 : ReportWindow(count: count, page: contactsPage).page
        }
        .onChange(of: review.outcomes.count) { old, count in
            outcomePage = count > old ? 0 : ReportWindow(count: count, page: outcomePage).page
        }
        .openCover(item: $agency, onDismiss: { agencyFocus = true }) {
            AgencyCallView(work: work, initial: $0)
        }
        .openSheet(item: $editing) { ReleaseContactSheet(work: work, review: $0.review) }
        .openSheet(isPresented: $reminder) { BookingSheet(work: work, kind: .reminder, reminder: "Follow up on delivery") }
        .confirmationDialog(
            "Remove from all synced devices?",
            isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } }), titleVisibility: .visible,
            presenting: removal
        ) { item in
            Button(item.name, role: .destructive) {
                work.perform(.removeRelease(item.revision, followupID: item.followup?.id))
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text($0.detail)
        }
    }

    private var original: some View {
        let report = review.entry.value.report
        return VStack(alignment: .leading, spacing: 10) {
            if review.notice.focus != .original {
                let prefix = review.hasCorrection ? "" : "Original report · "
                Text(verbatim: prefix + report.kind.label).font(.headline)
            }
            if let company = report.company { DetailPair(name: "Reported company", value: company) }
            if let demand = report.demandLine { Text(demand).fontWeight(.medium) }
            ForEach(report.moneyNotes, id: \.self) { Text($0) }
            if report.demanded != nil || !report.moneyNotes.isEmpty {
                Text("Reported amounts can overlap. They have no effect on your ledger.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            if let note = report.note { Text(note).textSelection(.enabled) }
            if let offer = review.offer {
                DisclosureGroup("Linked terms") { OfferIdentity(offer: offer).padding(.vertical, 8) }
            } else {
                Text(review.entry.value.offerId == nil ? "No linked offer" : "Offer removed").font(.footnote)
            }
        }
    }

    private var records: some View {
        DisclosureGroup("Records to look for") {
            VStack(alignment: .leading, spacing: 9) {
                Text(
                    "Keep the originals. A note or synced record alone cannot show that a document was signed or sent.")
                ForEach(review.evidence, id: \.self) { text in
                    Label(text, systemImage: "doc")
                }
                Text(review.guidance)
                if let url = review.source { Link("Official guidance ↗", destination: url).frame(minHeight: 44) }
                Text("A complaint is separate from a written claim with a carrier. Homer never submits either.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }.padding(.vertical, 8)
        }
    }
}
