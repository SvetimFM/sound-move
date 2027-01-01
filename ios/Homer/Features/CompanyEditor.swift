import HomerContracts
import HomerDomain
import SwiftUI

struct CompanyEditor: View {
    let work: MoveWorkspace
    @State var review: MoverProfileReview
    private var board: MoveBoard { work.board }

    var body: some View {
        let matches = review.overlaps(board)
        MoveEditor(title: review.existing == nil ? "Add a company" : "Company details",
                   enabled: review.confirmed && (matches.isEmpty || review.keepSeparate), save: {
            try work.save(.prospect(.record(review)))
        }) {
            if let id = review.existing?.id, let lead = board.prospect(id), lead.currentProfiles.count > 1 {
                Section("Choose a starting point") {
                    Text("Household members saved competing edits. Check each version. Saving here keeps the history and sets one current version.")
                    ForEach(lead.currentProfiles) { version in
                        let profile = version.value.profile
                        Button {
                            review.fields = .init(profile)
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(profile.names.joined(separator: " · ")).font(.headline)
                                Text(([profile.role.label, profile.origin.label] + profile.identifiers).joined(separator: " · "))
                                Text(version.occurredAt.formatted()).font(.footnote)
                            }
                        }.frame(minHeight: 44)
                    }
                }
            }
            if let source = review.suggestion {
                Section("Suggested from row \(source.id)") {
                    Label(source.hint, systemImage: "magnifyingglass")
                    Text("A pasted row can be edited or out of date. Check Company Detail on the official site. This suggestion does not confirm the permit.").font(.footnote)
                    if let url = source.profile.companyPage {
                        Link("Open UTC company record ↗", destination: url).frame(minHeight: 44)
                    }
                }
            }
            Section {
                TextField("Public business name", text: $review.fields.name)
                    .autocorrectionDisabled().accessibilityIdentifier("lead.name")
                TextField("Trade name or DBA, if any", text: $review.fields.tradeName).autocorrectionDisabled()
                Picker("Claimed role", selection: $review.fields.role) {
                    ForEach(MoverProfileRole.allKnown, id: \.self) { Text($0.label).tag($0) }
                }
                Picker("How you found it", selection: $review.fields.origin) {
                    ForEach(MoverProfileOrigin.allKnown, id: \.self) { Text($0.label).tag($0) }
                }
            } footer: {
                Text("Use only public business details here. Leave out names of contacts, addresses, phone numbers and links.")
            }
            Section {
                if board.route == .washington { washingtonNumbers }
                number("USDOT", $review.fields.usdot)
                number("MC", $review.fields.mc)
                if board.route != .washington {
                    DisclosureGroup("Washington details") { washingtonNumbers }
                }
            } header: { Text("Public numbers · optional") }
              footer: { Text("Leave unknowns blank. The UTC company ID, state permit, USDOT and MC numbers have different meanings.") }
            if !matches.isEmpty {
                Section("Possible duplicate") {
                    ForEach(matches) { lead in
                        Text(lead.name + " · " + (lead.profile?.identifiers.joined(separator: " · ") ?? "Review competing edits"))
                    }
                    Toggle("Keep a separate company record", isOn: $review.keepSeparate)
                }
            }
            Section {
                Toggle("I reviewed these company details", isOn: $review.confirmed).accessibilityIdentifier("lead.reviewed")
            } footer: { Text("Authority, identity and availability still need separate checks.") }
        }
        .onChange(of: review.fields) { _, _ in
            review.confirmed = false
            review.keepSeparate = false
        }
    }

    @ViewBuilder private var washingtonNumbers: some View {
        number("UTC ID", $review.fields.utcID)
        TextField("Household goods permit, e.g. HG012345", text: $review.fields.permit)
            .autocorrectionDisabled().textInputAutocapitalization(.characters)
    }

    private func number(_ label: String, _ binding: Binding<String>) -> some View {
        TextField(label + " · digits only", text: binding)
            .keyboard(.numberPad).autocorrectionDisabled()
    }
}

struct DirectorySheet: View {
    let work: MoveWorkspace
    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""
    @State private var listing: WashingtonDirectory?
    @State private var issue: String?
    @State private var editing: MoverProfileReview?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Copy selected rows from the UTC list, from UTC ID through status. Keep the columns separated by tabs or |. Leave out contact and address sections.")
                    if let url = MoveRoute.washington.registry { Link("Open the UTC directory ↗", destination: url).frame(minHeight: 44) }
                    TextEditor(text: $pasted)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .frame(minHeight: 124).accessibilityLabel("Pasted directory rows")
                    Button("Find company details") { read() }.disabled(pasted.trimmedValue == nil).frame(minHeight: 44)
                } footer: { Text("Read on this device. Only the business details you choose and review can be saved.") }
                if let issue { Label(issue, systemImage: "exclamationmark.circle").foregroundStyle(HomerTheme.warning) }
                if let listing {
                    Section("Choose a company") {
                        if listing.skipped > 0 {
                            Text("Skipped \(listing.skipped) lines, including any headers, other industries and unclear rows. Enter missing businesses by hand.").font(.footnote)
                        }
                        ForEach(listing.suggestions) { result in
                            Button { editing = .init(work.board, suggestion: result) } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    Text(result.profile.names.joined(separator: " · ")).font(.headline)
                                    Text(result.profile.identifiers.joined(separator: " · "))
                                    Text(result.hint).foregroundStyle(HomerTheme.secondaryInk).font(.subheadline)
                                }
                            }.frame(minHeight: 44)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollContentBackground(.hidden).homerScreen()
            .navigationTitle("UTC rows")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .openSheet(item: $editing) { CompanyEditor(work: work, review: $0) }
        }
    }

    private func read() {
        issue = nil
        listing = nil
        defer { pasted = "" }
        do { listing = try WashingtonDirectory(pasted: pasted) }
        catch { issue = MoveWorkspace.message(error) }
    }
}

struct LinkedCompany: View {
    let work: MoveWorkspace
    let offer: Offer
    @State private var linking = false

    var body: some View {
        let related = work.board.prospects(for: offer)
        if !work.board.shortlist.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if related.isEmpty {
                    Button { linking = true } label: { Label("Link a shortlisted company", systemImage: "link") }
                        .frame(minHeight: 44)
                } else {
                    ForEach(related) { p in
                        NavigationLink { ProspectDetail(work: work, id: p.id) } label: {
                            Label("Shortlist · " + p.name, systemImage: "person.text.rectangle")
                        }.frame(minHeight: 44)
                        ForEach(p.links.filter { $0.value.offerId == offer.id }) { link in
                            UnlinkButton(work: work, link: link)
                        }
                    }
                }
            }.openSheet(isPresented: $linking) { OfferLinkSheet(work: work, offer: offer) }
        }
    }
}

private struct UnlinkButton: View {
    let work: MoveWorkspace
    let link: LeadAssociation
    @State private var confirming = false
    var body: some View {
        Button("Remove this link", role: .destructive) { confirming = true }.frame(minHeight: 44)
            .confirmationDialog("Remove the link to this version?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Remove link", role: .destructive) { work.perform(.delete(link.id)) }
            } message: {
                Text("The company, offer and payment records stay intact. Links on earlier versions still matter when checking revisions.")
            }
    }
}

struct OfferLinkSheet: View {
    let work: MoveWorkspace
    @State private var snapshot: LeadSnapshot?
    @State private var offerID: UUID?
    @State private var confirmed = false
    let fixOffer: Bool

    init(work: MoveWorkspace, company: Prospect) {
        self.work = work
        _snapshot = .init(initialValue: .init(work.board, company))
        fixOffer = false
    }

    init(work: MoveWorkspace, offer: Offer) {
        self.work = work
        _offerID = .init(initialValue: offer.id)
        fixOffer = true
    }

    var body: some View {
        MoveEditor(title: "Link an offer", button: "Link", enabled: confirmed && snapshot != nil && offerID != nil, save: {
            guard let snapshot, let offerID else { throw ProspectError.missing }
            try work.save(.prospect(.link(snapshot, offerID: offerID)))
        }) {
            Section("Choose a record") {
                if fixOffer {
                    if let offerID, let o = work.board.offers.first(where: { $0.id == offerID }) { Text(o.linkLabel).font(.headline) }
                    ForEach(work.board.shortlist.filter { $0.version != nil && $0.profile?.role != .labor }) { p in
                        Button {
                            snapshot = .init(work.board, p)
                            confirmed = false
                        } label: {
                            Label(p.name, systemImage: snapshot?.id == p.id ? "checkmark.circle.fill" : "circle")
                                .frame(minHeight: 44)
                        }
                    }
                    Text("Resolve competing company details first. Record labor-only services in Rentals & moving help.").font(.footnote)
                } else {
                    if let p = snapshot?.version?.value.profile { Text(p.name).font(.headline) }
                    let available = work.board.offers.filter { work.board.prospects(for: $0).isEmpty }
                    if available.isEmpty { Text("All offers already have a link. Check the offer to review an existing link.") }
                    ForEach(available) { o in
                        Button {
                            offerID = o.id
                            confirmed = false
                        } label: {
                            Label(o.linkLabel, systemImage: offerID == o.id ? "checkmark.circle.fill" : "circle")
                                .frame(minHeight: 44)
                        }
                    }
                }
            }
            Section {
                Toggle("I checked the company and offer to link", isOn: $confirmed)
            } footer: {
                Text("The two records stay separate. Check any changes to names, roles or public numbers before proceeding.")
            }
        }
    }
}

private extension Offer {
    var linkLabel: String {
        [value.terms.vendor, value.terms.role.labelText, value.kind.label, MoveMoney.display(value.terms.total),
         CalendarDate.civil(occurredAt).description].joined(separator: " · ")
    }
}
