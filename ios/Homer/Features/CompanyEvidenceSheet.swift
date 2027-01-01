import HomerContracts
import HomerDomain
import SwiftUI

/// The presenter owns the captured alert. A new lead on the move page
/// must not switch an open sheet to another company or offer.
struct CompanyAlertButton: View {
    let work: MoveWorkspace
    let alert: CompanyAlert
    @Binding var showing: CompanyAlert?
    var heading: String? = nil

    var body: some View {
        Button {
            showing = alert
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                if let heading {
                    Label(heading, systemImage: "exclamationmark.triangle")
                        .font(.headline).foregroundStyle(HomerTheme.warning)
                    Text(alert.summary).font(.subheadline).foregroundStyle(HomerTheme.ink)
                }
                Label(alert.action(in: work.board), systemImage: "doc.text.magnifyingglass")
                    .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .accessibilityLabel(
            [
                heading, heading == nil ? alert.name : alert.summary, alert.action(in: work.board),
                alert.contextLabel(in: work.board),
            ]
            .compactMap { $0 }.joined(separator: ". ")
        )
        .buttonStyle(.borderless)
        .multilineTextAlignment(.leading)
        .accessibilityIdentifier("concern.review")
    }
}

struct CompanyEvidenceSheet: View {
    let work: MoveWorkspace
    let alert: CompanyAlert
    var originatingOffer: UUID? = nil
    @Environment(\.dismiss) private var dismiss

    private struct Target: Identifiable {
        let offer: Offer
        let party: MoverCheckRecordedSubject
        var id: UUID { offer.id }
    }
    @State private var target: Target?
    @State private var saved = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    if let evidence = alert.evidence(in: work.board, now: Date()) {
                        VStack(alignment: .leading, spacing: 8) {
                            HomerEyebrow(
                                title: alert.subject == nil
                                    ? "Shortlist and offer"
                                    : alert.subject == .carrier ? "Named carrier" : "Company on the offer")
                            HomerSectionHeading(title: alert.name)
                            Label(alert.detail, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(HomerTheme.warning)
                            if saved {
                                Label("New check saved. This question is still open.", systemImage: "checkmark")
                            }
                        }
                        if let record = evidence.record, let subject = alert.subject {
                            check(evidence, record, subject)
                        } else {
                            shortlist(evidence)
                        }
                        if evidence.offer.id != originatingOffer {
                            link(evidence.offer, label: alert.earlier ? "Open the earlier offer" : "Open the offer")
                        }
                        if alert.earlier, evidence.context.id != originatingOffer {
                            link(evidence.context, label: "Open the later offer")
                        }
                    } else if saved {
                        Label("New check saved", systemImage: "checkmark.circle").font(HomerTheme.heading)
                        Text(
                            "This question is no longer on the list. Check any other open questions before you continue."
                        )
                    } else {
                        ContentUnavailableView(
                            "This question changed", systemImage: "arrow.clockwise",
                            description: Text("Close this view and review the latest company and offer details."))
                    }
                }.homerContent()
            }
            .homerScreen()
            .navigationTitle("Company record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("concern.done")
                }
            }
            .openSheet(item: $target) { selected in
                CheckSheet(work: work, offer: selected.offer, subject: selected.party) { saved = true }
            }
        }
        .task { await work.observe() }
        .moveAlert(work)
    }

    @ViewBuilder private func check(
        _ evidence: CompanyEvidence, _ record: MoveRecord<MoverCheckRecorded>, _ subject: MoverCheckRecordedSubject
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(work.board.reference(evidence.offer)).font(.headline).accessibilityIdentifier("concern.origin")
            Text(record.occurredAt, format: .dateTime.month().day().year().hour().minute().timeZone())
            Text(evidence.registry).font(.subheadline)
            if let inquiry = record.value.inquiry {
                Text(inquiry.summary)
            }
            if let name = record.value.registeredName { DetailPair(name: "Listed name", value: name) }
            if let number = record.value.registration { DetailPair(name: "Listed number", value: number) }
            if let comparison = record.value.carrierComparison { Text(comparison) }
            if record.fromGuide {
                Text("Imported note. Check the official source again.").font(.subheadline)
            }
            if alert.earlier {
                Text("Earlier version. The question belongs here, even if the carrier changed.")
                DetailPair(name: "Later offer", value: work.board.reference(evidence.context))
            }
        }
        VStack(alignment: .leading, spacing: 8) {
            Button(subject == .carrier ? "Recheck this carrier" : "Recheck this company") {
                target = .init(offer: evidence.offer, party: subject)
            }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("concern.recheck")
            Text(
                "Call an independently listed office. A new check leaves earlier concerns open unless you explicitly resolve them."
            )
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    @ViewBuilder private func shortlist(_ evidence: CompanyEvidence) -> some View {
        let terms = evidence.offer.value.terms
        VStack(alignment: .leading, spacing: 8) {
            Text(work.board.reference(evidence.offer)).font(.headline).accessibilityIdentifier("concern.origin")
            Text([terms.role.labelText, terms.identifier].compactMap { $0 }.joined(separator: " · "))
        }
        ForEach(evidence.companies) { company in
            VStack(alignment: .leading, spacing: 8) {
                HomerEyebrow(title: "Shortlist")
                Text(company.name).font(.headline)
                if let profile = company.profile {
                    Text(([profile.role.label] + profile.identifiers).joined(separator: " · "))
                }
                NavigationLink {
                    ProspectDetail(work: work, id: company.id)
                } label: {
                    Label("Review shortlist record", systemImage: "list.bullet.clipboard")
                        .frame(minHeight: 44)
                }.accessibilityHint(company.name)
            }
        }
    }

    private func link(_ offer: Offer, label: String) -> some View {
        NavigationLink {
            OfferDetail(work: work, id: offer.id)
        } label: {
            Label(label, systemImage: "doc.text").frame(minHeight: 44)
        }.accessibilityHint(work.board.reference(offer))
    }
}
