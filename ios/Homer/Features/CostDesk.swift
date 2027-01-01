import HomerContracts
import HomerDomain
import SwiftUI

struct CostDeskLink: View {
    let work: MoveWorkspace

    var body: some View {
        NavigationLink { CostDesk(work: work) } label: {
            Label("Compare moving costs", systemImage: "dollarsign.circle").frame(minHeight: 44)
        }.accessibilityIdentifier("costs.open")
    }
}

struct CostDesk: View {
    let work: MoveWorkspace
    @State private var draft: CostDraft?
    @State private var a: UUID?
    @State private var b: UUID?
    @State private var choosingPlan = false

    var body: some View {
        let board = work.board
        let now = Date()
        let reviews = board.costReviews(now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                VStack(alignment: .leading, spacing: 10) {
                    HomerSectionHeading(title: "What will the move cost?",
                        detail: "Compare a mover, a rental, containers or your own vehicle. Keep one option per plan, even if some prices are still open.")
                    Button { draft = CostDraft(board) } label: {
                        Label("New cost option", systemImage: "plus")
                    }.buttonStyle(HomerPrimaryButtonStyle()).accessibilityIdentifier("costs.new")
                    RateCalculatorButton(route: board.route)
                    TripButton(work: work)
                    MovingListButton(work: work)
                    Text("Saving an option leaves your plans, bookings and payments unchanged.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
                if !reviews.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HomerSectionHeading(title: "Saved options")
                        ForEach(Array(reviews.enumerated()), id: \.element.id) { index, row in
                            NavigationLink { CostDetail(work: work, id: row.id) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HomerEyebrow(title: "\(index + 1) · " + (row.method?.label ?? "Review versions"))
                                    Text(row.title).font(HomerTheme.heading)
                                    if let problem = row.changes.first ?? row.open.first {
                                        Label(problem, systemImage: "exclamationmark.circle")
                                            .foregroundStyle(HomerTheme.warning)
                                    }
                                    if let subtotal = row.subtotal {
                                        DetailPair(name: "Known subtotal", value: subtotal.display)
                                    }
                                    Text(row.status).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                                }.frame(maxWidth: .infinity, alignment: .leading).homerSurface()
                            }.buttonStyle(.plain).accessibilityIdentifier("costs.option.\(index)")
                        }
                    }
                }
                if reviews.count > 1 {
                    VStack(alignment: .leading, spacing: 12) {
                        HomerSectionHeading(title: "Compare two options",
                            detail: "Use the same dates, load, services and access needs. Check remaining questions before relying on a difference.")
                        choice("First option", selection: $a, excluding: b, rows: reviews)
                        choice("Second option", selection: $b, excluding: a, rows: reviews)
                        if let a, let b, let pair = try? CostComparison(board, leftID: a, rightID: b, now: now) {
                            ForEach([pair.left, pair.right]) { side in
                                Divider()
                                Text(side.title).font(.headline)
                                if let pending = side.changes.first ?? side.open.first {
                                    Label(pending, systemImage: "exclamationmark.circle").foregroundStyle(HomerTheme.warning)
                                }
                                if let subtotal = side.subtotal { DetailPair(name: "Known subtotal", value: subtotal.display) }
                                if let method = side.method { Text(method.tradeoff).font(.subheadline) }
                            }
                            Text(pair.explanation).font(.headline).accessibilityIdentifier("costs.difference")
                            Text("A price comparison cannot certify a company or guarantee a final bill. Confirm who will handle the move and collect payment.")
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    }.homerSurface()
                }
                VStack(alignment: .leading, spacing: 10) {
                    HomerSectionHeading(title: "Your plan", detail: board.planAdvice)
                    Button("Compare ways to move") { choosingPlan = true }.frame(minHeight: 44)
                        .accessibilityIdentifier("methods.open")
                    AccessReviewButton(work: work)
                    MoveRowLink(work: work, destination: .movers, detail: "Review identity, written prices and services.")
                    MoveRowLink(work: work, destination: .transport, detail: "Record equipment or moving help.")
                    MoveRowLink(work: work, destination: .money, detail: "Keep deposits, refunds and requests separate.")
                }
            }.homerContent()
        }.homerScreen().navigationTitle("Compare costs")
        .openSheet(item: $draft) { CostEditor(work: work, draft: $0) }
        .openSheet(isPresented: $choosingPlan) { PlanSheet(work: work) }
        .onChange(of: reviews.map(\.id), initial: true) { _, ids in
            if let a, !ids.contains(a) { self.a = nil }
            if let b, !ids.contains(b) { self.b = nil }
        }
    }

    private func choice(_ title: String, selection: Binding<UUID?>, excluding: UUID?, rows: [CostReview]) -> some View {
        LabeledContent(title) {
            Picker(title, selection: selection) {
                Text("Choose").tag(nil as UUID?)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if row.id != excluding {
                        Text("\(index + 1) · " + row.title).tag(Optional(row.id))
                    }
                }
            }.labelsHidden().accessibilityLabel(title).frame(minHeight: 44)
        }
    }
}

struct CostDetail: View {
    let work: MoveWorkspace
    let id: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CostDraft?
    @State private var erase: CostOption?
    @State private var problem: String?

    var body: some View {
        let board = work.board
        ScrollView {
            if let option = board.costOptions.first(where: { $0.id == id }),
               let row = board.costReviews(now: Date()).first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    VStack(alignment: .leading, spacing: 12) {
                        HomerSectionHeading(title: row.title, detail: row.method?.tradeoff)
                        ForEach(Array((row.changes + row.open).enumerated()), id: \.offset) { _, issue in
                            Label(issue, systemImage: "exclamationmark.circle").foregroundStyle(HomerTheme.warning)
                        }
                        if let subtotal = row.subtotal {
                            CostTotalView(subtotal: subtotal)
                        }
                        if let version = option.current {
                            Button { start(option, version) } label: {
                                Label("Revise option", systemImage: "pencil")
                            }.buttonStyle(HomerPrimaryButtonStyle())
                            Button("Duplicate as a new option") { start(option, version, copy: true) }.frame(minHeight: 44)
                            sources(version.value.sheet, board)
                        } else {
                            ForEach(option.heads) { version in
                                Divider()
                                CostVersionView(version: version, board: board)
                                Button("Start review from this version") { start(option, version) }.frame(minHeight: 44)
                            }
                        }
                    }
                    if !row.questions.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HomerSectionHeading(title: "Before you decide")
                            ForEach(Array(row.questions.enumerated()), id: \.offset) { _, item in Text(item) }
                        }.homerSurface()
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        DisclosureGroup("Worksheet history · \(option.versions.count)") {
                            ForEach(option.versions.reversed()) { version in
                                Divider()
                                CostVersionView(version: version, board: board)
                            }
                        }
                        Text("History keeps the rates you entered. Removed prices from offers or bookings disappear with their sources.")
                            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        Button("Erase option and history", role: .destructive) { erase = option }.frame(minHeight: 44)
                    }
                }.homerContent()
            } else { Text("This option is no longer available.").homerContent() }
        }.homerScreen().navigationTitle("Cost option")
        .openSheet(item: $draft) { CostEditor(work: work, draft: $0) }
        .confirmationDialog("Erase every version of this option?", isPresented: Binding(
            get: { erase != nil }, set: { if !$0 { erase = nil } }), titleVisibility: .visible, presenting: erase) { option in
                Button("Erase option and history", role: .destructive) {
                    do { try work.save(.eraseCost(option)); dismiss() }
                    catch { problem = MoveWorkspace.message(error) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("This removes its worksheet history from the household. Offers, reservations, payments and separate copies stay.")
            }
        .alert("Check this option", isPresented: .constant(problem != nil), presenting: problem) { _ in
            Button("OK") { problem = nil }
        } message: { Text($0) }
    }

    private func start(_ option: CostOption, _ version: CostVersion, copy: Bool = false) {
        do { draft = try option.edit(work.board, version: version, copy: copy) }
        catch { problem = MoveWorkspace.message(error) }
    }

    @ViewBuilder private func sources(_ sheet: MoveCostSheet, _ board: MoveBoard) -> some View {
        if let key = sheet.offerId, board.offers.contains(where: { $0.id == key }) {
            NavigationLink("Review written terms and identity") { OfferDetail(work: work, id: key) }.frame(minHeight: 44)
        }
        ForEach(board.reservations.filter { sheet.reservationIds.contains($0.id) }) { booking in
            NavigationLink("Review " + booking.value.terms.vendor) { ReservationView(work: work, id: booking.id) }
                .frame(minHeight: 44)
        }
    }
}

struct CostTotalView: View {
    let subtotal: CostSubtotal

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HomerEyebrow(title: "Known subtotal")
            Text(subtotal.display).font(.title2).monospacedDigit().accessibilityIdentifier("costs.subtotal")
            ForEach(Array(subtotal.sources.enumerated()), id: \.offset) { _, row in
                DetailPair(name: row.title, value: row.display)
            }
            ForEach(Array(subtotal.calculations.enumerated()), id: \.offset) { _, row in
                DetailPair(name: row.heading, value: row.display)
                Text(row.method).font(.subheadline)
            }
            if let paid = subtotal.linkedPayments {
                Divider()
                DetailPair(name: "Net paid on linked offer", value: MoveMoney.usd(paid))
            }
            Text("Only selected prices and added lines are summed. Payments, refunds and demands stay in Money.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            Text(CostCalculation.explanation).font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }.homerSurface()
    }
}

struct CostVersionView: View {
    let version: CostVersion
    let board: MoveBoard

    var body: some View {
        let sheet = version.value.sheet
        VStack(alignment: .leading, spacing: 8) {
            Text(sheet.title + " · " + sheet.method.label).font(.headline)
            Text(version.occurredAt, format: .dateTime.month().day().year().hour().minute()).font(.caption)
            if let offer = sheet.offerId { Text(board.reference(for: offer)) }
            ForEach(sheet.reservationIds, id: \.self) { id in
                if let r = board.reservations.first(where: { $0.id == id }) {
                    Text(r.value.terms.vendor + " · " + MoveMoney.display(r.value.terms.total))
                } else { Text("Earlier or removed reservation") }
            }
            ForEach(Array(sheet.lines.enumerated()), id: \.offset) { _, line in
                if let result = try? CostCalculation(line) {
                    DetailPair(name: result.heading, value: result.display)
                    Text(result.method).font(.subheadline)
                }
            }
            Text("\(sheet.checked.count) of \(MoveCostCategory.allKnown.count) cost areas checked").font(.subheadline)
            if sheet.aligned { Text("Marked comparable when saved.").font(.caption) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
