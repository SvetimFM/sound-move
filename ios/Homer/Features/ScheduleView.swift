import HomerContracts
import HomerDomain
import SwiftUI

struct ScheduleView: View {
    let work: MoveWorkspace
    let reader: ScrollViewProxy?
    @State private var chronological = false
    @AccessibilityFocusState private var spoken: String?
    @FocusState private var keyboard: String?
    @State private var adding: MoveBookingRecordedKind = .reminder
    @State private var editPlan = false
    @State private var editRoute = false
    @State private var editDate = false
    @State private var revising: Booking?
    @State private var exporting = false
    @State private var choice: BookingAlternatives?
    @State private var replaceMail: MoveTask?

    var body: some View {
        let board = work.board
        let today = CalendarDate.civil(Date())
        let agenda = board.agenda(today: today)
        VStack(alignment: .leading, spacing: 14) {
            if board.stage == .closed {
                HomerSectionHeading(title: "Your home timeline", detail: "Open an item to record work or update a warranty. Checking a reminder only marks it reviewed.")
                MoveRowLink(work: work, destination: .household, detail: board.summary(for: .household))
                DisclosureGroup("Move details and earlier dates") {
                    VStack(alignment: .leading, spacing: 14) { trip(board) }.padding(.vertical, 12)
                }
                MailButton(work: work)
                calendarActions(board)
            } else if agenda.active {
                HomerSectionHeading(title: agenda.caption ?? "Dates to check",
                                    detail: "\(agenda.completed.count) of \(agenda.completed.count + agenda.dated.count) done")
                if !board.conflicts.isEmpty { concerns(board) }
                DisclosureGroup("Trip, appointments and exports") {
                    VStack(alignment: .leading, spacing: 14) {
                        trip(board)
                        calendarActions(board, showConcerns: board.conflicts.isEmpty)
                    }.padding(.vertical, 12)
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("timeline.details")
                if !agenda.dated.isEmpty {
                    Button(chronological ? "Show priorities first" : "Show in date order") { chronological.toggle() }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("timeline.order")
                }
            } else {
                trip(board)
                calendarActions(board)
            }
            RentalWalkButton(work: work)
        }
        .homerSurface()
        .confirmationDialog("Replace the separate steps?", isPresented: Binding(
            get: { replaceMail != nil }, set: { if !$0 { replaceMail = nil } }
        ), titleVisibility: .visible, presenting: replaceMail) { task in
            Button(task.done ? "Clear all three steps" : "Mark the whole reminder done") {
                mark(task, agenda: agenda, today: today)
            }
            Button("Keep the steps", role: .cancel) {}
        } message: { _ in
            Text(MailWords()(.clearWarning))
        }
        .openSheet(isPresented: $exporting) { MoveCalendarSheet(work: work) }
        .openSheet(item: $choice) { ChooseBookingSheet(work: work, options: $0) }
        .openSheet(isPresented: $editPlan) { PlanSheet(work: work) }
        .openSheet(isPresented: $editDate) { BookingSheet(work: work, kind: board.stage == .closed ? .homeCare : adding) }
        .openSheet(item: $revising) { booking in
            let kind = booking.value.kind
            if kind == .pickup || kind == .delivery {
                DateChangeView(work: work, offer: nil, revising: kind)
            } else if let home = kind.utilityHome {
                UtilityDateEditor(work: work, source: UtilityStop(work.board, home: home), expected: booking.id)
            } else {
                BookingSheet(work: work, kind: kind, original: booking)
            }
        }

        if !agenda.active {
            HomerSectionHeading(title: "Your checklist")
        }
        Text(board.stage == .closed
             ? "Tap a checkmark to reopen a reminder."
             : "Suggested dates help you plan. Check deadlines directly. A checkmark doesn’t book a service or reserve space. Changes can reopen checks. Tap again to undo.")
            .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        checklist(board, agenda: agenda, today: today)
    }

    @ViewBuilder private func trip(_ board: MoveBoard) -> some View {
        HomerSectionHeading(title: board.plan?.method.label ?? "How will you move?", detail: board.planAdvice)
        if let size = board.transportSize {
            DetailPair(name: "Moving inventory", value: size)
            Text("Rough range from confirmed lines. Allow for gaps and padding. Check actual weight limits.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
        MoveRowLink(work: work, destination: .transport, title: "Do it yourself or use containers",
                    detail: board.summary(for: .transport))
        Button { editPlan = true } label: {
            Label(board.plan == nil ? "Compare ways to move" : "Compare or change your plan", systemImage: "arrow.triangle.branch")
                .frame(minHeight: 44)
        }.accessibilityIdentifier("methods.open")
        TripButton(work: work)
        if !board.streetStops.isEmpty { StreetButton(work: work) }
        UtilitiesButton(work: work)
        if board.needsPlacementReview {
            Label("The route changed. Check container space and permission again.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(HomerTheme.warning)
        }
        Divider()
        if let from = board.origin?.address, let to = board.destination?.address {
            DetailPair(name: "From", value: from.shortLabel)
            DetailPair(name: "To", value: to.shortLabel)
            Button { editRoute = true } label: {
                Label("Edit route", systemImage: "map").frame(minHeight: 44)
            }
            .openSheet(isPresented: $editRoute) { RouteSheet(work: work, from: from, to: to) }
        }
        AccessReviewButton(work: work)
        if let locations = board.requirements?.value.locations {
            ForEach(locations, id: \.self) { Text($0).font(.subheadline) }
        }
        DetailPair(name: "Pickup", value: board.pickup?.planningLabel ?? "Open")
        DetailPair(name: "Delivery", value: board.delivery?.planningLabel ?? "Open")
        if board.stage == .planning {
            Text("These dates guide your checklist. Confirm arrangements directly. You can change either day here.")
                .font(.footnote).foregroundStyle(HomerTheme.secondaryInk)
        }
    }

    @ViewBuilder private func concerns(_ board: MoveBoard) -> some View {
        ForEach(board.conflicts, id: \.self) { conflict in
            Label(conflict, systemImage: "calendar.badge.exclamationmark").foregroundStyle(HomerTheme.warning)
        }
        ForEach(board.competingDates) { group in
            Button("Choose between \(group.kind.label.lowercased()) dates") { choice = group }
                .frame(minHeight: 44)
        }
        if board.competingDates.isEmpty && board.stage != .closed { DateChangeButton(work: work) }
    }

    @ViewBuilder private func calendarActions(_ board: MoveBoard, showConcerns: Bool = true) -> some View {
        if showConcerns { concerns(board) }
        Button { adding = .reminder; editDate = true } label: {
            Label(board.stage == .closed ? "Add a reminder" : "Add an appointment or reminder", systemImage: "calendar.badge.plus")
        }.buttonStyle(HomerPrimaryButtonStyle())
        Button { exporting = true } label: {
            Label("Review calendar", systemImage: "calendar.badge.clock").frame(minHeight: 44)
        }
        PhoneReminderLink(work: work)
        OfflineFilesLink(work: work)
        if board.stage != .closed { PaperGuide() }
    }

    private func mark(_ task: MoveTask, agenda: MoveAgenda, today: CalendarDate) {
        let voice = spoken == task.id
        let keys = keyboard == task.id
        do { try work.save(.task(task.completionKey, done: !task.done)) }
        catch { work.problem = MoveWorkspace.message(error); return }
        guard voice || keys,
              case let updated = work.board.agenda(today: today),
              let id = updated.focus(after: task, previous: agenda, chronological: chronological)
        else { return }
        let place = updated.place(id, chronological: chronological)
        Task { @MainActor in
            await Task.yield()
            reader?.scrollTo(place, anchor: .center)
            await Task.yield()
            if keys { keyboard = id }
            if voice { spoken = id }
        }
    }

    @ViewBuilder private func checklist(_ board: MoveBoard, agenda: MoveAgenda, today: CalendarDate) -> some View {
        let byDate = agenda.active && chronological
        LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(agenda.groups(chronological: chronological)) { group in
                if group.id != .dated || byDate {
                    Text(group.id.rawValue)
                        .font(HomerTheme.heading)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 6)
                }
                ForEach(group.rows) { task in
                    row(board, task: task, agenda: agenda, today: today, byDate: byDate)
                        .id(group.place(task.id))
                    Divider()
                }
            }
        }
    }

    private func row(_ board: MoveBoard, task: MoveTask, agenda: MoveAgenda, today: CalendarDate,
                     byDate: Bool) -> some View {
        let timing = task.timelineTiming(today: today, reference: byDate)
        return HStack(alignment: .top, spacing: 12) {
            Button {
                if task.mail?.steps.isEmpty == false { replaceMail = task }
                else { mark(task, agenda: agenda, today: today) }
            } label: {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                    .font(.title2).frame(width: 44, height: 44)
            }
            .disabled(task.utility?.disputed == true || task.mail?.issue != nil)
            .focused($keyboard, equals: task.id)
            .accessibilityFocused($spoken, equals: task.id)
            .accessibilityIdentifier("timeline." + task.id)
            .accessibilityLabel(task.title)
            .accessibilityValue((task.done ? "Completed · " : "Incomplete · ") + timing)
            .accessibilityHint(task.done ? "Mark incomplete" : "Mark complete")
            VStack(alignment: .leading, spacing: 6) {
                Text(timing).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                Text(task.title).font(.headline).strikethrough(task.done)
                if let mail = task.mail {
                    if let issue = mail.issue {
                        Text(issue.message(spanish: false)).font(.caption).foregroundStyle(HomerTheme.warning)
                    }
                    MailButton(work: work)
                } else if task.bagKey != nil {
                    OvernightButton(work: work, step: .bag)
                } else if let utility = task.utility, task.bookingID == nil {
                    if utility.disputed {
                        Text(UtilityWords()[.conflict]).font(.caption).foregroundStyle(HomerTheme.warning)
                    }
                    UtilitiesButton(work: work, home: utility.home)
                } else if task.street != nil {
                    StreetButton(work: work, task: task)
                } else if let link = task.link {
                    Link(task.sourceTitle, destination: link)
                        .accessibilityHint("Opens the official site")
                        .frame(minHeight: 44)
                }
                if !task.done {
                    if let elevator = task.elevator {
                        AccessReviewButton(work: work)
                        Button("Add an elevator date") {
                            adding = elevator
                            editDate = true
                        }
                        .frame(minHeight: 44)
                    } else if task.opensDates && board.competingDates.isEmpty {
                        DateChangeButton(work: work)
                    } else if task.opensPlacement {
                        MoveRowLink(work: work, destination: .transport, detail: board.summary(for: .transport))
                    }
                }
                if let item = task.homeItemID {
                    NavigationLink("Review item") { HomeItemView(work: work, id: item) }
                        .frame(minHeight: 44)
                        .accessibilityHint("Open the service history and warranty for this item")
                } else if let target = task.destination, target != .schedule, !task.done {
                    NavigationLink(target.label) { MovePage(work: work, section: target) }.frame(minHeight: 44)
                }
                if let id = task.bookingID {
                    if let booking = board.bookings.first(where: { $0.id == id }) {
                        Button("Reschedule") { revising = booking }.frame(minHeight: 44)
                    }
                    DeleteEntryButton(work: work, id: id, title: "Remove this date")
                }
            }
        }
    }
}

struct BookingSheet: View {
    let work: MoveWorkspace
    @State private var kind: MoveBookingRecordedKind
    @State private var label = ""
    @State private var start: Date
    @State private var end: Date
    @State private var range = false

    let original: Booking?

    init(work: MoveWorkspace, kind: MoveBookingRecordedKind = .reminder, original: Booking? = nil, reminder: String? = nil) {
        self.original = original
        self.work = work
        _kind = State(initialValue: kind)
        let window = kind == .elevatorDestination ? work.board.delivery : work.board.pickup
        let date = kind == .homeCare || reminder != nil ? Date() : window?.earliestOn.noon() ?? Date()
        _start = State(initialValue: original?.value.startOn.noon() ?? date)
        _end = State(initialValue: original?.value.endOn.noon() ?? date)
        _range = State(initialValue: original?.value.startOn != original?.value.endOn)
        _label = State(initialValue: original?.value.label ?? reminder ?? "")
    }

    var body: some View {
        MoveEditor(title: original == nil ? "Add an appointment" : "Reschedule", save: {
            try work.save(.book(kind, label.trimmedValue ?? kind.label, .civil(start), .civil(range ? end : start), replaces: original?.id))
        }) {
            Picker("For", selection: $kind) {
                ForEach(MoveBookingRecordedKind.allKnown.filter { $0 != .pickup && $0 != .delivery && $0.utilityHome == nil }, id: \.self) { Text($0.label).tag($0) }
            }
            .disabled(original != nil)
            .onChange(of: kind) { _, new in
                if [.delivery, .elevatorDestination, .parkingDestination].contains(new),
                   let date = work.board.delivery?.earliestOn { start = date.noon() }
            }
            if kind != .pickup && kind != .delivery { TextField("Label (optional)", text: $label) }
            DatePicker("Starts", selection: $start, displayedComponents: .date)
                .onChange(of: start) { _, value in if end < value { end = value } }
            Toggle("Date window", isOn: $range)
            if range { DatePicker("Ends", selection: $end, in: start..., displayedComponents: .date) }
            if let original {
                Text("Previously \(original.window.human). Changing the date here keeps the old entry in Activity. Confirm the change with the other party.")
            } else {
                Text("This records your own reminder. Confirm the booking separately.")
            }
        }
    }
}

struct DeleteEntryButton: View {
    let work: MoveWorkspace
    let id: UUID
    var title = "Delete entry"
    @State private var confirming = false
    var body: some View {
        Button(title, role: .destructive) { confirming = true }.frame(minHeight: 44)
            .confirmationDialog("Delete this entry on all synced devices?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Delete entry", role: .destructive) { work.perform(.delete(id)) }
                Button("Cancel", role: .cancel) {}
            } message: {
                let hasTimes = work.board.crewLogs.contains { $0.versions.contains { $0.value.shift.offerId == id } }
                let logs = hasTimes ? " Crew logs will still contain their times and prices. The linked offer will be marked as removed." : ""
                if let offer = work.board.offers.first(where: { $0.id == id }) {
                    Text(work.board.reference(offer) + ". Its checks, measurements and direct links will be removed." + logs
                         + " Revisions, receipts and documents stay on file. This does not cancel any agreement.")
                } else if let source = work.board.entries.first(where: { $0.streamId == id }),
                          case .moveMeasurementRecorded(let figures) = source.event {
                    if figures.volumeCuFt == nil && figures.weightLb == nil {
                        Text("Deleting this withdrawal can make an earlier volume or weight appear again. The offer, request and receipts stay on file.")
                    } else {
                        Text("Deleting these reported figures can make earlier figures current again. The offer, request and receipts stay on file.")
                    }
                } else if work.board.separateRecords.contains(where: { $0.value.pickupId == id }) {
                    Text("This erases the pickup entry and all its household arrival checks and corrections. An earlier pickup may return. Separate photos, delivery reports and home details stay on file.")
                } else if let booking = work.board.bookings.first(where: { $0.id == id }),
                          let home = booking.value.kind.utilityHome {
                    Text("\(home.kind.label) · \(booking.window.completeDates). This reopens the check at this home. An earlier date may return. No service will change.")
                } else {
                    Text("This removes the entry and any checks, measurements or issue updates directly linked to it." + logs + " Related documents and photos are separate. Deleting a correction may reveal an earlier record.")
                }
            }
    }
}

private extension MoveTask {
    var sourceTitle: String {
        if link == MoveRoute.kingCountyReuse { return "King County disposal and reuse ↗" }
        if link == MoveRoute.seattleUtilities { return "Seattle City Light and utilities ↗" }
        if link == MoveRoute.mailForwarding { return "USPS mail forwarding ↗" }
        if link == MoveRoute.seattleParking { return "Seattle temporary parking rules ↗" }
        if link == MoveRoute.seattleContainer { return "Seattle container permits ↗" }
        return "Official mover lookup ↗"
    }
}
