import HomerContracts
import HomerDomain
import SwiftUI

struct HomeItemView: View {
    let work: MoveWorkspace
    let id: UUID
    @State private var edit: HomeCardEdit?
    @State private var logging: HomeWork?
    @State private var correction: ItemProjection?
    @State private var confirming: HomeSnapshot?

    var body: some View {
        ScrollView {
            if let item = work.board.homeSnapshot(id) {
                VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                    HomerSectionHeading(title: item.item.label,
                        detail: "\(item.room) · \(item.item.quantity) pieces · " + (item.afterMove ? "Added after move-in" : item.personal ? "Brought home separately" : "From this move"))
                    if item.afterMove {
                        Button("Edit or remove this possession") { correction = item.item }.frame(minHeight: 44)
                    }
                    if !item.atHome {
                        Label("The arrival is no longer confirmed. Recheck the item before adding details.", systemImage: "shippingbox")
                        MoveRowLink(work: work, destination: .truck, title: "Review delivery")
                    } else if item.history.incomplete {
                        Label("Part of this history is missing. Check sync before editing.", systemImage: "arrow.triangle.2.circlepath")
                    } else {
                        details(item)
                        services(item)
                    }
                    if !item.history.empty {
                        Divider()
                        VStack(alignment: .leading, spacing: 10) {
                            if item.history.cards.count > 1 {
                                DisclosureGroup("Earlier home details") {
                                    let active = Set(item.history.versions.map(\.id))
                                    ForEach(item.history.cards.reversed().filter { !active.contains($0.id) }) { row in
                                        HomeCardDisplay(row: row, showTime: true)
                                            .padding(.vertical, 8)
                                        Divider()
                                    }
                                }
                            }
                            Button("Erase home details and service history", role: .destructive) { confirming = item }
                                .frame(minHeight: 44)
                            Text("This keeps the inventory line, the delivery record, any payments to movers and your photos. Copies you saved or shared elsewhere stay there.")
                                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                        }
                    }
                }.homerContent()
            } else {
                ContentUnavailableView("This item is no longer here", systemImage: "shippingbox")
            }
        }
        .homerScreen()
        .navigationTitle("Item history")
        .navigationBarTitleDisplayMode(.inline)
        .task { await work.observe() }
        .moveAlert(work)
        .openSheet(item: $edit) { HomeDetailsSheet(work: work, draft: $0) }
        .openSheet(item: $logging) { HomeWorkSheet(work: work, draft: $0) }
        .openSheet(item: $correction) { InventoryCorrectionView(work: work, item: $0) }
        .alert("Erase this private history?", isPresented: .init(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
               presenting: confirming) { snapshot in
            Button("Erase history", role: .destructive) {
                do { try work.saveHome(.erase(snapshot)) } catch { work.problem = MoveWorkspace.message(error) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { snapshot in
            Text("This removes all saved home details, item reminders and service entries for \(snapshot.item.label), including earlier versions. Other devices update when sync succeeds. This cannot be undone.")
        }
    }

    private func details(_ item: HomeSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if item.history.conflict {
                Label("Two or more edits are waiting for review. Compare them before recording another visit.", systemImage: "arrow.triangle.branch")
                    .foregroundStyle(HomerTheme.warning)
            } else if let row = item.history.current {
                HomeCardDisplay(row: row)
                if item.careChecked {
                    Text("Service reminder checked. Use the work log below to record a completed visit and choose the next date.")
                        .font(.subheadline)
                }
                if item.warrantyChecked {
                    Text("Warranty reminder checked. Verify the recorded date against your paperwork.")
                        .font(.subheadline)
                }
            } else {
                Text("Keep the model, warranty date and next service with this item.")
            }
            Button(item.history.conflict ? "Review home edits" : (item.history.current == nil ? "Add home details" : "Edit home details")) {
                edit = HomeCardEdit(item)
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("home.edit")
        }.homerSurface()
    }

    private func services(_ item: HomeSnapshot) -> some View {
        let history = item.history
        return VStack(alignment: .leading, spacing: 14) {
            HomerSectionHeading(title: "Work log")
            if !history.jobs.isEmpty {
                if history.costUnknown < history.jobs.count {
                    DetailPair(name: "Known service costs", value: MoveMoney.usd(history.serviceCost))
                }
                if history.costUnknown > 0 {
                    Text("Cost open or disputed for \(history.costUnknown) entries. Those amounts are left out.")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            if !history.conflict {
                Button {
                    logging = HomeWork(item, today: .civil(Date()))
                } label: {
                    Label("Record completed work", systemImage: "wrench.and.screwdriver")
                }.buttonStyle(HomerPrimaryButtonStyle())
                .accessibilityIdentifier("home.service")
            }
            Text("A visit can be logged separately from a reminder. These costs stay out of the moving total.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            ForEach(history.jobs) { job in
                Divider()
                if let entry = job.current {
                    ServiceDisplay(row: entry)
                } else {
                    Label(job.incomplete ? "Some service records have yet to sync." : "Review \(job.versions.count) versions of this visit.",
                          systemImage: "arrow.triangle.branch").foregroundStyle(HomerTheme.warning)
                }
                if !history.conflict && !job.incomplete {
                    Button(job.current == nil ? "Review service edits" : "Correct or erase this entry") {
                        logging = HomeWork(item, correcting: job, today: .civil(Date()))
                    }.frame(minHeight: 44)
                }
            }
        }
    }
}

struct HomeCardDisplay: View {
    let row: HomeItemRecord
    var showTime = false
    @State private var revealed = false

    var body: some View {
        let value = row.value
        VStack(alignment: .leading, spacing: 9) {
            if showTime {
                Text(row.occurredAt, format: .dateTime.month().day().year().hour().minute().second())
                    .font(.headline)
            }
            if let room = value.roomLabel { DetailPair(name: "Room", value: room) }
            if let maker = value.manufacturer { DetailPair(name: "Manufacturer", value: maker) }
            if let model = value.model { DetailPair(name: "Model", value: model) }
            if let when = value.careOn {
                DetailPair(name: "Next service", value: when.description)
                    .accessibilityIdentifier("home.next")
                if let n = value.intervalMonths {
                    Text(n == 1 ? "Monthly after completed work" : "Every \(n) months after completed work")
                        .font(.subheadline)
                }
            }
            if let when = value.warrantyEndsOn { DetailPair(name: "Warranty ends", value: when.description) }
            if let when = value.purchasedOn { DetailPair(name: "Purchased", value: when.description) }
            if let price = value.paid { DetailPair(name: "Purchase price for this line", value: MoveMoney.display(price)) }
            if value.serial != nil || value.receipt != nil || value.careNote != nil {
                Button(revealed ? "Hide private details" : "Show private details") { revealed.toggle() }
                    .buttonStyle(.borderless).frame(minHeight: 44)
                if revealed {
                    if let serial = value.serial { DetailPair(name: "Serial number", value: serial) }
                    if let receipt = value.receipt { DetailPair(name: "Receipt", value: receipt) }
                    if let note = value.careNote { DetailPair(name: "Care note", value: note) }
                }
            }
        }
        .privacySensitive()
        .onChange(of: row.id) { revealed = false }
    }
}

struct ServiceDisplay: View {
    let row: ServiceRecord
    var showTime = false
    var body: some View {
        let v = row.value
        VStack(alignment: .leading, spacing: 6) {
            if showTime {
                Text(row.occurredAt, format: .dateTime.month().day().year().hour().minute().second())
                    .font(.subheadline)
            }
            Text(v.kind.label + " · " + v.performedOn.description).font(.headline)
            if let name = v.provider { Text(name) }
            DetailPair(name: "Paid", value: v.paid.map { MoveMoney.display($0) } ?? "Unknown")
            if let note = v.note { Text(note) }
            if let receipt = v.receipt { DetailPair(name: "Receipt", value: receipt) }
        }.privacySensitive()
    }
}
