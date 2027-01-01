import HomerContracts
import HomerDomain
import SwiftUI

struct HouseholdView: View {
    let work: MoveWorkspace
    @State private var addCare = false
    @State private var adding: HomeAcquisition?
    @State private var more = false

    var body: some View {
        let board = work.board
        let index = HomeScreenIndex(board, today: .civil(Date()))
        let receipt = index.cargo
        let home = index.overview
        HomerSectionHeading(title: "Welcome home", detail: home.summary)
        if index.unpacking.active && !index.unpacking.empty {
            UnpackingLink(work: work)
        }
        MoveRowLink(work: work, destination: .truck, title: "Review delivery", detail: receipt.deliverySummary)
        if !board.openIncidents.isEmpty { MoveRowLink(work: work, destination: .issues, detail: board.summary(for: .issues)) }
        if !receipt.pendingGroups.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HomerSectionHeading(title: "Still checking")
                ForEach(receipt.pendingGroups.prefix(3), id: \.key) { line in
                    Text(line.label).font(.headline)
                    Text(line.deliveryText).font(.subheadline)
                }
                if receipt.pendingGroups.count > 3 {
                    Text("And \(receipt.pendingGroups.count - 3) more groups.").font(.subheadline)
                }
                Text("A partial group stays out of the room list and the next move.")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                MoveRowLink(work: work, destination: .truck, title: "Update piece counts")
            }.homerSurface()
        }
        if !home.privateReviews.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HomerSectionHeading(title: "Arrival changed", detail: "Confirm what arrived or open an earlier home record here to erase it. Item reminders are paused.")
                ForEach(home.privateReviews) { item in
                    NavigationLink(item.label) { HomeItemView(work: work, id: item.id) }
                        .frame(minHeight: 44)
                }
            }
        }
        care(home)
        VStack(alignment: .leading, spacing: 10) {
            HomerSectionHeading(title: "Your rooms", detail: "Open an item to change its room, record a repair or update a warranty.")
            if board.stage == .closed {
                Button { adding = HomeAcquisition(board) } label: {
                    Label("Add an item after move-in", systemImage: "plus").frame(minHeight: 44)
                }.accessibilityIdentifier("home.add")
            }
            if board.householdStarted, home.total > 0 {
                NavigationLink { HomeInventoryScreen(work: work) } label: {
                    Label("Prepare a home inventory", systemImage: "doc.text").frame(minHeight: 44)
                }.accessibilityIdentifier("home.inventory")
            }
            if let select = work.selectMove, board.canReviewNextMove {
                NavigationLink {
                    NextMoveView(source: board.move.id, select: select)
                } label: {
                    Label("Move again from this home", systemImage: "house.and.flag").frame(minHeight: 44)
                }
                .accessibilityHint("Review which rooms and possessions to copy into a separate move")
            }
        }
        .openSheet(item: $adding) { HomeAdditionSheet(work: work, draft: $0) }
        HomeDirectory(work: work, board: board, index: index)
    }

    private func care(_ home: HomeOverview) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HomerSectionHeading(title: "Up next", detail: "\(home.carePlans) service dates · \(home.hasWarrantyDate) warranty dates")
            if home.pending.isEmpty {
                Text("No open item reminders. You can save a date on any item.").font(.subheadline)
            } else {
                ForEach(home.pending.prefix(more ? home.pending.count : 3)) { decision in
                    NavigationLink {
                        HomeItemView(work: work, id: decision.item.id)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Image(systemName: decision.kind == .review ? "arrow.triangle.branch" : "calendar")
                                .foregroundStyle(decision.needsAttention ? HomerTheme.warning : HomerTheme.secondaryInk)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(decision.title).font(.headline)
                                Text(decision.detail).font(.subheadline)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote).accessibilityHidden(true)
                        }.frame(minHeight: 48).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityIdentifier("home.decision." + decision.id)
                }
                if home.pending.count > 3 {
                    Button(more ? "Show fewer" : "Show all \(home.pending.count)") { more.toggle() }
                        .frame(minHeight: 44)
                }
            }
            if home.needsWarrantyReview > 0 {
                Text("Appliances or electronics with no warranty date · \(home.needsWarrantyReview)")
                    .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
            }
            Divider()
            MoveRowLink(work: work, destination: .schedule, title: "Checklist and dates", detail: "Checking a reminder leaves service history unchanged.")
            PhoneReminderLink(work: work)
            Button("Add a home reminder") { addCare = true }.frame(minHeight: 44)
                .openSheet(isPresented: $addCare) { BookingSheet(work: work, kind: .homeCare) }
        }.homerSurface()
    }
}

private struct HomeDirectory: View {
    let work: MoveWorkspace
    let board: MoveBoard
    let index: HomeScreenIndex
    @State private var search = ""

    var body: some View {
        let view = index.search(search)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Find a room, item, box or model", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("home.search")
                if !search.isEmpty {
                    Button { search = "" } label: {
                        Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                    }.accessibilityLabel("Clear search").accessibilityIdentifier("home.clear")
                }
            }
            UnpackingLink(work: work, query: search, matches: view.pending, offLoad: view.offLoad)
            if let message = view.message { Text(verbatim: message) }
        }
        LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(view.rooms) { room in
                HomerSectionHeading(title: room.name, detail: "\(room.pieces) pieces · \(room.boxes.count) boxes")
                    .padding(.top, 10)
                ForEach(room.items) { item in
                    NavigationLink { HomeItemView(work: work, id: item.id) } label: {
                        HomeRow(item: item, board: board, personal: index.unpacking.isPersonal(item: item.id))
                    }.buttonStyle(.plain)
                    .accessibilityHint("Review home details and service history")
                    Divider()
                }
                ForEach(room.boxes) { box in
                    NavigationLink { BoxDetailView(boxId: box.id, homeId: box.homeId, moveID: board.move.id) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(index.title(box), systemImage: "shippingbox")
                            if index.unpacking.isPersonal(box: box.id) {
                                Text("Brought home separately").font(.footnote)
                            }
                            if let note = box.contentsSummary {
                                Text(verbatim: note).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                            }
                        }.frame(minHeight: 44).multilineTextAlignment(.leading)
                    }
                }
            }
        }
    }
}

private struct HomeRow: View {
    let item: ItemProjection
    let board: MoveBoard
    let personal: Bool

    var body: some View {
        let details = board.homeRecords[item.id]?.value
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(item.quantity) × \(item.label)").font(.headline)
                if personal { Text("Brought home separately").font(.footnote) }
                if board.isAfterMove(item) { Text("Added after move-in").font(.footnote) }
                if board.homeHistory[item.id]?.unsettled == true {
                    Label("Review edits", systemImage: "arrow.triangle.branch").font(.footnote).foregroundStyle(HomerTheme.warning)
                }
                if let model = details?.model {
                    Text(model).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
                if let day = details?.warrantyEndsOn { Text("Warranty · \(day.human)").font(.footnote) }
                if let day = details?.careOn { Text("Home care · \(day.human)").font(.footnote) }
                if details?.warrantyEndsOn == nil && [.appliance, .electronics].contains(item.category) {
                    Label("Check the model and warranty", systemImage: "doc.text")
                        .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.footnote).accessibilityHidden(true)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
}

struct OptionalDay: View {
    let label: String
    @Binding var day: CalendarDate?
    var body: some View {
        Toggle(label, isOn: .init(get: { day != nil }, set: { day = $0 ? .civil(Date()) : nil }))
        if let day {
            DatePicker(label, selection: .init(get: { day.noon() }, set: { self.day = .civil($0) }),
                       displayedComponents: .date)
        }
    }
}

struct MoveHistoryView: View {
    let work: MoveWorkspace
    @State private var editor: StickerReview?
    @State private var separate: SeparateReview?
    var body: some View {
        let tags = StickerIndex(work.board)
        let grouped = Dictionary(work.board.stickers.map { ($0.id, StickerSubject($0.value)) }, uniquingKeysWith: { a, _ in a })
        HomerSectionHeading(title: "Activity", detail: "Your records, newest first. Dates reflect device time. Cloud receipt times appear after sync.")
        if work.board.entries.isEmpty { Text("New move records will appear here.") }
        LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(work.board.activity) { row in
                VStack(alignment: .leading, spacing: 8) {
                    Text(row.time, format: .dateTime.month().day().year().hour().minute().second())
                        .font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                    Text(row.title).font(.headline)
                    if let detail = row.detail { Text(detail).textSelection(.enabled) }
                    if let photo = row.captureID { ProofThumbnail(work: work, id: photo) }
                    if let at = row.confirmed {
                        Text("Cloud receipt · \(at.formatted())").font(.caption)
                    } else { Text("No cloud receipt yet").font(.caption) }
                    if let check = row.householdCheck {
                        switch check {
                        case .waiting:
                            Text("Waiting for the original pickup to sync. The check stays with its item or carton.")
                                .font(.footnote)
                        case .pickup(let id, let line):
                            if let line {
                                Button("Review the current off-load choice") {
                                    separate = SeparateReview(line, on: work.board)
                                }.frame(minHeight: 44)
                            }
                            DeleteEntryButton(work: work, id: id, title: "Erase this pickup and its household checks")
                        }
                    } else if let target = work.board.deliveryHistoryTarget(row.id) {
                        MoveRowLink(work: work, destination: .issues, title: "Review or remove the delivery report",
                                    incident: target)
                            .accessibilityIdentifier("history.review-report")
                    } else if let company = work.board.prospectForEntry(row.id) {
                        NavigationLink("Review or erase company history") { ProspectDetail(work: work, id: company.id) }
                            .frame(minHeight: 44)
                    } else if let log = work.board.crewID(for: row.id) {
                        NavigationLink("Review or erase crew log") { CrewLogView(work: work, id: log) }
                            .frame(minHeight: 44)
                    } else if let option = work.board.costID(for: row.id) {
                        NavigationLink("Review or erase cost option") { CostDetail(work: work, id: option) }
                            .frame(minHeight: 44)
                    } else if let item = work.board.ownerOfPrivateEntry(row.id) {
                        NavigationLink("Review or erase home history") { HomeItemView(work: work, id: item.id) }
                            .frame(minHeight: 44)
                    } else if let key = grouped[row.id], let view = tags[key] {
                        Button("Review or erase stickers") { editor = StickerReview(view, index: tags) }
                            .frame(minHeight: 44)
                    } else { DeleteEntryButton(work: work, id: row.id) }
                }
                Divider()
            }
        }
        .openSheet(item: $editor) { StickerEditor(work: work, review: $0) }
        .openSheet(item: $separate) { SeparateArrivalSheet(work: work, review: $0) }
    }
}
