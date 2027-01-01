import HomerContracts
import HomerDomain
import SwiftUI

struct ProspectEntry: View {
    let work: MoveWorkspace
    var body: some View {
        let rows = work.board.shortlist
        NavigationLink { ProspectsView(work: work) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HomerEyebrow(title: rows.isEmpty ? "Before the first offer" : "Your shortlist")
                HStack(alignment: .firstTextBaseline) {
                    Text(rows.isEmpty ? "Find and check movers" : rows.count == 1 ? "1 company" : "\(rows.count) companies")
                        .font(HomerTheme.heading)
                    Spacer()
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                if let lead = rows.first(where: { !$0.paused }) {
                    Text(lead.name + " · " + lead.nextAction(on: work.board, now: Date()))
                } else {
                    Text("Use the official directory or add a referral. Keep checks and requests together.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .homerSurface()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("movers.shortlist")
    }
}

struct BidCountView: View {
    let work: MoveWorkspace
    var body: some View {
        let count = BidComparison(work.board)
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                Text("Homer groups revisions, overlapping business names, registrations and common carriers. Separate groups can still be connected. Check the parties and compare the same inventory.")
                Text("\(count.repeated) grouped with another source · \(count.uncounted) outside this count")
                    .font(.headline)
                Text("Counted offers need written terms, a total above zero and a named carrier. Draft changes and offers marked with blanks stay out.")
                ForEach(Array(work.board.offers.enumerated()), id: \.element.id) { index, offer in
                    if let why = count.omission(offer.id) {
                        Text("#\(index + 1) · \(offer.value.terms.vendor) · \(why.detail)")
                    }
                }
                if work.board.route == .interstate {
                    Text("FMCSA suggests comparing estimates from at least three movers or brokers. Homer counts named carriers for an extra comparison of who would take custody.")
                    Link("FMCSA moving checklist ↗", destination: MoveRoute.federalChecklist).frame(minHeight: 44)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
        } label: { Text(count.summary).font(.headline) }
    }
}

private struct ProspectsView: View {
    let work: MoveWorkspace
    @State private var editing: MoverProfileReview?
    @State private var paste = false
    @State private var request = false

    var body: some View {
        let board = work.board
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                VStack(alignment: .leading, spacing: 12) {
                    HomerSectionHeading(title: "Who’s on your list?", detail: "Compare the same request, then check the business, the actual carrier and the terms. Homer earns nothing from these companies.")
                    Button { editing = .init(board) } label: { Label("Add a company", systemImage: "plus") }
                        .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("lead.add")
                    if board.route == .washington {
                        Button { paste = true } label: {
                            Label("Review pasted UTC rows", systemImage: "doc.on.clipboard")
                        }.frame(minHeight: 44)
                    }
                    if let url = board.route.registry {
                        Link(destination: url) {
                            Label(board.route == .washington ? "Search Washington UTC" : "Search FMCSA movers", systemImage: "arrow.up.right.square")
                        }.frame(minHeight: 44)
                    } else { Text(board.route.guidance) }
                }
                if !board.shortlist.isEmpty {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(board.shortlist) { lead in
                            NavigationLink { ProspectDetail(work: work, id: lead.id) } label: {
                                LeadRow(board: board, lead: lead)
                            }.buttonStyle(.plain).accessibilityIdentifier("lead.open." + lead.name)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    HomerSectionHeading(title: "Ask for the same service", detail: "Set the details once, then choose what each company sees.")
                    AccessReviewButton(work: work)
                    Button("Prepare a general request") { request = true }.frame(minHeight: 44)
                    if !board.offers.isEmpty { BidCountView(work: work) }
                }
                if board.route.registry != nil { RegistryGuide(route: board.route) }
            }.homerContent()
        }
        .homerScreen()
        .navigationTitle("Shortlist")
        .navigationBarTitleDisplayMode(.inline)
        .openSheet(item: $editing) { CompanyEditor(work: work, review: $0) }
        .openSheet(isPresented: $paste) { DirectorySheet(work: work) }
        .openSheet(isPresented: $request) { EstimateComposer(work: work) }
        .task { await work.observe() }
        .moveAlert(work)
    }
}

private struct LeadRow: View {
    let board: MoveBoard
    let lead: Prospect
    var body: some View {
        let alerts = board.outreachConcerns(lead, now: Date())
        VStack(alignment: .leading, spacing: 8) {
            HomerEyebrow(title: lead.latest?.value.kind.label ?? "No contact recorded")
            HStack(alignment: .firstTextBaseline) {
                Text(lead.name).font(HomerTheme.heading)
                Spacer()
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            if let profile = lead.profile {
                Text(profile.role.label + " · " + profile.origin.label).foregroundStyle(HomerTheme.secondaryInk)
            }
            let next = lead.nextAction(on: board, now: Date())
            if !alerts.isEmpty || !lead.activeQuestions.isEmpty {
                Label(next, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
            } else { Text(next) }
        }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
    }
}

struct ProspectDetail: View {
    let work: MoveWorkspace
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var editing: MoverProfileReview?
    @State private var deleting: LeadSnapshot?
    @State private var contact: ContactReview?
    @State private var draft: OfferDraft?
    @State private var request = false
    @State private var manual = false
    @State private var federal = false
    @State private var link = false

    var body: some View {
        ScrollView {
            if let p = work.board.prospect(id) {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    identity(p)
                    findings(p)
                    if let company = p.profile {
                        contactPanel(p)
                        if company.role != .labor { offers(p, company) }
                        else {
                            MoveRowLink(work: work, destination: .transport, title: "Record moving help",
                                        detail: "Track a labor reservation, payment terms and service dates separately.")
                        }
                    }
                    LeadHistory(p: p)
                    Button("Erase company history", role: .destructive) { deleting = .init(work.board, p) }
                        .frame(minHeight: 44)
                }
                .homerContent()
                .openSheet(isPresented: $manual) { PersonalLeadCheck(work: work, lead: p) }
                .openSheet(isPresented: $federal) { FederalLeadCheck(work: work, lead: p) }
                .openSheet(isPresented: $request) { EstimateComposer(work: work, prospect: p) }
                .openSheet(isPresented: $link) { OfferLinkSheet(work: work, company: p) }
            } else { Text("That company is no longer on this list.").homerContent() }
        }
        .homerScreen()
        .navigationTitle("Company record")
        .navigationBarTitleDisplayMode(.inline)
        .openSheet(item: $draft) { OfferEditor(work: work, draft: $0) }
        .openSheet(item: $editing) { CompanyEditor(work: work, review: $0) }
        .openSheet(item: $contact) { ContactSheet(work: work, edit: $0) }
        .confirmationDialog("Erase this company and its history?", isPresented: .init(get: { deleting != nil },
            set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { current in
            Button("Erase company and links", role: .destructive) {
                do { try work.save(.prospect(.erase(current))); dismiss() }
                catch { work.problem = MoveWorkspace.message(error) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This removes all versions, checks, contact history, follow-ups and links across synced devices. Earlier concerns from this list will disappear from offers. Offers, their own checks, payments, documents and shared copies stay separate.")
        }
        .task { await work.observe() }
        .moveAlert(work)
    }

    private func identity(_ p: Prospect) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HomerEyebrow(title: "Added " + CalendarDate.civil(p.original.occurredAt).description)
            Text(p.name).font(HomerTheme.display).textSelection(.enabled)
            if let profile = p.profile {
                if let trade = profile.tradeName { Text("Trading as " + trade) }
                Text(profile.role.label + " · " + profile.origin.label).foregroundStyle(HomerTheme.secondaryInk)
                if !profile.identifiers.isEmpty { Text(profile.identifiers.joined(separator: " · ")).textSelection(.enabled) }
                if work.board.route == .washington, let url = profile.companyPage {
                    Link("Open company detail at UTC ↗", destination: url).frame(minHeight: 44)
                }
            }
            ForEach(p.activeQuestions, id: \.self) { Text($0).foregroundStyle(HomerTheme.warning) }
            if !p.incomplete {
                Button(p.version == nil ? "Review both versions" : "Edit company details") {
                    editing = .init(work.board, editing: p)
                }.frame(minHeight: 44)
            }
        }
    }

    private func findings(_ p: Prospect) -> some View {
        let review = LeadAssessment(p, route: work.board.route, now: Date())
        return VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Before you proceed")
            ForEach(work.board.outreachConcerns(p, now: Date()), id: \.self) {
                Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(HomerTheme.warning)
            }
            ForEach(review.gaps.filter { !p.activeQuestions.contains($0) }, id: \.self) { Text($0) }
            if let date = review.personalReview {
                Text("Independent check recorded \(date.formatted(date: .abbreviated, time: .omitted)). Confirm any offer, crew and payee separately.")
            }
            if p.version != nil {
                Button("Check the company yourself") { manual = true }.buttonStyle(HomerPrimaryButtonStyle())
                if (try? FederalQuery(work.board, p)) != nil {
                    Button("Review a federal lookup") { federal = true }.frame(minHeight: 44)
                        .accessibilityIdentifier("lead.federal")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .homerSurface()
    }

    private func contactPanel(_ p: Prospect) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Contact and survey")
            ForEach(p.currentUpdates) { update in ContactSummary(update: update) }
            if p.updates.isEmpty { Text("No contact recorded. Opening a draft leaves this history unchanged.") }
            ForEach(p.contactQuestions(on: work.board, today: .civil(Date())), id: \.self) {
                Label($0, systemImage: "clock").foregroundStyle(HomerTheme.warning)
            }
            if !p.paused {
                Button("Prepare estimate request") { request = true }
                    .buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("lead.request")
            }
            Button(p.currentUpdates.count > 1 ? "Review contact updates" : "Update contact or follow-up") {
                contact = .init(work.board, p)
            }.frame(minHeight: 44)
        }
    }

    private func offers(_ p: Prospect, _ profile: MoverProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Written terms")
            ForEach(work.board.offers.filter { p.offerIDs.contains($0.id) }) { offer in
                NavigationLink { OfferDetail(work: work, id: offer.id) } label: {
                    Label(offer.value.kind.label + " · " + MoveMoney.display(offer.value.terms.total), systemImage: "doc.text")
                }.frame(minHeight: 44)
            }
            Button("Enter an offer from this company") {
                draft = .init(terms: profile.offerSeed(work.board.route), prospect: .init(work.board, p))
            }.frame(minHeight: 44).accessibilityIdentifier("lead.offer")
            if !work.board.offers.isEmpty {
                Button("Link a saved offer") { link = true }.frame(minHeight: 44)
            }
        }
    }
}

private struct LeadHistory: View {
    let p: Prospect
    var body: some View {
        DisclosureGroup("Company history") {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(p.profiles.reversed()) { v in
                    Text(v.occurredAt, style: .date).font(.caption)
                    let profile = v.value.profile
                    Text((profile.names + [profile.origin.label, profile.role.label] + profile.identifiers).joined(separator: " · "))
                }
                ForEach(p.checks.reversed()) { check in
                    Divider()
                    Text(check.value.checkedAt, style: .date).font(.caption)
                    Text(check.value.method == .resident ? "Your check" : "FMCSA registration lookup").font(.headline)
                    Text(check.value.summary)
                    if check.value.addressesConcerns { Text("Earlier concerns reviewed").font(.footnote) }
                }
                ForEach(p.updates.reversed()) { update in
                    Divider()
                    ContactSummary(update: update)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
        }
    }
}

struct ContactSummary: View {
    let update: LeadUpdate
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(update.occurredAt, style: .date).font(.caption)
            Text(update.value.kind.label).font(.headline)
            if let date = update.value.surveyOn { Text("Survey · " + date.description) }
            if let date = update.value.followUpOn { Text("Follow up · " + date.description) }
            if !update.value.included.isEmpty { Text(update.value.included.map(\.label).joined(separator: " · ")).font(.subheadline) }
        }
    }
}
