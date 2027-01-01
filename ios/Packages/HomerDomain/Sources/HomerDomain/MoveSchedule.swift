import Foundation
import HomerContracts

public enum MoveDestination: String, Sendable, Hashable, CaseIterable, Identifiable {
    case schedule, movers, transport, rooms, packing, truck, money, issues, household, history
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .schedule: "Timeline"
        case .movers: "Movers & agreements"
        case .transport: "Rentals & moving help"
        case .rooms: "Rooms & inventory"
        case .packing: "Packing & labels"
        case .truck: "Pickup & delivery"
        case .money: "Charges & payments"
        case .issues: "Issues & claim drafts"
        case .household: "Home record"
        case .history: "Activity"
        }
    }
    public var symbol: String {
        switch self {
        case .schedule: "calendar"
        case .movers: "doc.text.magnifyingglass"
        case .transport: "truck.pickup.side"
        case .rooms: "chair.lounge"
        case .packing: "shippingbox"
        case .truck: "truck.box"
        case .money: "receipt"
        case .issues: "doc.append"
        case .household: "house"
        case .history: "clock.arrow.circlepath"
        }
    }
}

public struct MoveTask: Identifiable, Sendable, Hashable {
    public let id: String
    public let title: String
    public let due: CalendarDate?
    public let done: Bool
    public let destination: MoveDestination?
    public let link: URL?
    public let bookingID: UUID?
    public let homeItemID: UUID?
    public var last: CalendarDate?
    public var street: StreetStop?
    public var utility: UtilityStop?
    public var bagKey: String?
    public var mail: MailReminder?
    public var completionKey: String {
        if let bagKey { return bagKey }
        if let mail { return mail.completion }
        if let utility { return bookingID == nil ? utility.completion : utility.dayCompletion }
        return street?.completion(id) ?? id
    }

    public func timing(today: CalendarDate) -> String {
        guard let due else { return "Date open" }
        if done { return due.human }
        switch CalendarDateMath.daysBetween(today, due) {
        case ..<0:
            if suggested {
                return id.hasPrefix("post-") ? "Check notice now" : UtilityWords()[.startNow]
            }
            return timelineTiming(today: today)
        case 0: return "Today"
        case 1: return "Tomorrow"
        default: return due.human
        }
    }
}

public struct MovePrompt: Identifiable, Sendable, Hashable {
    public let title: String
    public let detail: String
    public let destination: MoveDestination
    public let id: String

    /// A room intent can point at a specific editor only when the current
    /// inventory makes that unambiguous. Opening the editor asks for no access.
    public enum InventoryStart: Hashable, Sendable, Identifiable {
        case list, addRoom, picks(RoomProjection), photos(RoomProjection)
        public var id: Self { self }
    }
    public let inventory: InventoryStart?
    public let companyAlert: CompanyAlert?
    public let incident: IncidentTarget?

    public init(_ title: String, _ detail: String, _ destination: MoveDestination, id: String? = nil,
                inventory: InventoryStart? = nil, companyAlert: CompanyAlert? = nil,
                incident: IncidentTarget? = nil) {
        self.incident = incident
        self.companyAlert = companyAlert
        self.inventory = inventory
        self.id = id ?? title + detail
        self.title = title
        self.detail = detail
        self.destination = destination
    }
}

/// A change in date wording must not turn an existing question into a
/// new conflict. Identify a reservation by the active booking, even if
/// another vendor happens to have the same name.
struct ScheduleIssue {
    enum ID: Hashable {
        case order, overlap, access(UUID), initial, quote(MoveBookingRecordedKind)
        case competition(String), service(UUID, String), duplicateReservation
    }
    let id: ID
    let detail: String

    init(_ id: ID, _ detail: String) {
        self.id = id
        self.detail = detail
    }
    static func messages(_ issues: [Self]) -> [String] {
        var seen = Set<String>()
        return issues.map(\.detail).filter { seen.insert($0).inserted }
    }
}

extension MoveBoard {
    /// Compare the full service window, not just its first day. An elevator booked on
    /// Tuesday doesn't cover a Tuesday–Thursday window without a confirmed appointment.
    public func conflicts(pickup: DateWindow?, delivery: DateWindow?) -> [String] {
        ScheduleIssue.messages(accessIssues(pickup: pickup, delivery: delivery))
    }

    private func accessIssues(pickup: DateWindow?, delivery: DateWindow?) -> [ScheduleIssue] {
        var results: [ScheduleIssue] = []
        if let first = pickup?.earliestOn, let last = delivery?.latestOn,
           CalendarDateMath.daysBetween(first, last) < 0 {
            results.append(.init(.order, "Delivery ends before pickup starts. Confirm both dates."))
        } else if let first = pickup?.earliestOn, let opens = delivery?.earliestOn,
                  CalendarDateMath.daysBetween(first, opens) < 0 {
            results.append(.init(.overlap, "The delivery window opens before pickup. Confirm the actual days with the carrier."))
        }
        for booking in bookings {
            let window: DateWindow?
            switch booking.value.kind {
            case .elevatorOrigin, .parkingOrigin: window = pickup
            case .elevatorDestination, .parkingDestination: window = delivery
            default: continue
            }
            guard let window else { continue }
            let start = booking.value.startOn, end = booking.value.endOn
            if CalendarDateMath.daysBetween(start, window.earliestOn) < 0 ||
                CalendarDateMath.daysBetween(window.latestOn, end) < 0 {
                results.append(.init(.access(booking.id), "\(booking.value.label) covers \(booking.window.dates(showYear: true)). Confirm access for \(window.dates(showYear: true))."))
            }
        }
        return results
    }

    /// A new plan or a changed reservation does not silently amend an offer.
    /// Check both sets of windows, even after a related task is checked off.
    public var conflicts: [String] {
        ScheduleIssue.messages(currentIssues)
    }

    var currentIssues: [ScheduleIssue] {
        planningIssues(pickup: pickup, delivery: delivery, overridesPickup: false)
    }

    func planningIssues(pickup: DateWindow?, delivery: DateWindow?, overridesPickup: Bool) -> [ScheduleIssue] {
        let access = accessIssues(pickup: pickup, delivery: delivery)
        var messages = competingDates.map { ScheduleIssue(.competition($0.concern), $0.concern) } + access
        messages += reservationIssues(pickup: pickup, delivery: delivery)
        if !overridesPickup, !bookings.contains(where: { $0.value.kind == .pickup }), let initial = move.dateWindow,
           initial.flexibility == .exact, let proposed = selected?.value.terms.pickup,
           initial.earliestOn != proposed.earliestOn || initial.latestOn != proposed.latestOn {
            messages.append(.init(.initial, "You first set \(initial.human). The offer lists pickup \(proposed.human). Confirm the date and record it in the timeline."))
        }
        guard let terms = selected?.value.terms else { return messages }
        for (kind, planned, quoted) in [
            (MoveBookingRecordedKind.pickup, pickup, terms.pickup), (.delivery, delivery, terms.delivery)
        ] {
            guard let planned, let quoted else { continue }
            if CalendarDateMath.daysBetween(quoted.earliestOn, planned.earliestOn) < 0 ||
                CalendarDateMath.daysBetween(planned.latestOn, quoted.latestOn) < 0 {
                messages.append(.init(.quote(kind), "Planned \(kind.label.lowercased()) (\(planned.human)) falls outside the offer (\(quoted.human)). Confirm the change in writing."))
            }
        }
        let known = Set(access.map(\.detail))
        for issue in accessIssues(pickup: terms.pickup, delivery: terms.delivery) where !known.contains(issue.detail) {
            messages.append(.init(issue.id, "Check the offer too. " + issue.detail))
        }
        return messages
    }

    public func schedule(today: CalendarDate) -> [MoveTask] {
        let first = pickup?.earliestOn
        let last = delivery?.earliestOn
        var rows: [MoveTask] = []
        func add(_ key: String, _ title: String, _ day: CalendarDate?, _ target: MoveDestination? = nil, link: URL? = nil, booking: UUID? = nil,
                 homeItem: UUID? = nil, street: StreetStop? = nil, utility: UtilityStop? = nil, last: CalendarDate? = nil) {
            let serviceKey = booking == nil ? utility?.completion : utility?.dayCompletion
            let completion = serviceKey ?? street?.completion(key) ?? key
            let bag = key == OvernightReminder.task ? OvernightReminder(self) : nil
            let mail = key == MailReminder.task ? MailReminder(self) : nil
            let checked = mail?.done ?? bag?.done ?? done.contains(completion)
            rows.append(.init(id: key, title: mail?.title ?? title, due: day, done: checked,
                              destination: target, link: link, bookingID: booking, homeItemID: homeItem,
                              last: last, street: street, utility: utility, bagKey: bag?.completion, mail: mail))
        }
        if stage != .closed {
            if usesMover {
                let checkId = selected?.id.uuidString ?? "shortlist"
                add("check-\(checkId)", route.title, first?.shifted(-28), .movers, link: route.registry)
                add("compare", "Compare written estimates for the same inventory", first?.shifted(-21), .movers)
                add("agreement-\(checkId)", "Check the final terms against the estimate", first?.shifted(-14), .movers)
                if let cancel = selected?.value.terms.cancellationOn {
                    add("cancel-\(checkId)", "Review the cancellation deadline", cancel, .movers)
                }
            } else {
                add("transport", "Confirm transport, help and equipment", first?.shifted(-14), .transport)
            }
            if let plan, plan.preferences != nil, let source = methodTaskSource {
                let names = methodAnswers.taskNames(for: plan.method)
                let key = CostContext.methodKey(source: source, sites: CostContext.siteKey(self), entries: entries,
                                                window: routeRevision.window)
                let desk: MoveDestination = usesMover ? .movers : .transport
                if names.contains("plan-load") {
                    add("plan-load-" + key, usesMover
                        ? "Confirm loading and unloading with the crew in writing"
                        : "Reserve loading and unloading help at both homes", first?.shifted(-21), desk)
                }
                if names.contains("plan-pack") {
                    add("plan-pack-" + key, plan.packing == .mover
                        ? "Confirm the packing day, materials and crew"
                        : "Agree which pieces you pack and which the crew packs", first?.shifted(-21), desk)
                }
                if names.contains("plan-days") && daysStillOpen {
                    add("plan-days-" + key, "Set specific pickup and delivery days", first?.shifted(-28), .schedule)
                }
                if names.contains("plan-place") {
                    add("plan-place-" + key, "Confirm container space and permission at both homes",
                        first?.shifted(-28), .schedule)
                }
                if names.contains("plan-driver") {
                    add("plan-driver-" + key, "Confirm a driver who can handle the vehicle", first?.shifted(-21), .transport)
                }
                if names.contains("plan-vehicle") {
                    add("plan-vehicle-" + key, "Check vehicle access and the largest item", first?.shifted(-21), .transport)
                }
            }
            for lead in shortlist where !lead.paused {
                guard let latest = lead.latest else { continue }
                if let survey = latest.value.surveyOn {
                    add("lead-survey-" + latest.id.uuidString, "Survey · " + lead.name, survey, .movers)
                }
                if let date = latest.value.followUpOn {
                    add("lead-follow-" + latest.id.uuidString, "Follow up · " + lead.name, date, .movers)
                }
            }
            for booking in reservations {
                let t = booking.value.terms
                let key = booking.id.uuidString
                let firstDay = t.startWindow?.earliestOn
                add("reservation-start-" + key, "\(t.kind.startLabel) · \(t.vendor)", firstDay, .transport, last: t.startWindow?.latestOn)
                if let end = t.endWindow?.earliestOn {
                    add("reservation-end-" + key, "\(t.kind.endLabel) · \(t.vendor)", end, .transport, last: t.endWindow?.latestOn)
                }
                add("reservation-review-" + key, "Check charges and protection · " + t.vendor,
                    (firstDay ?? first)?.shifted(-7), .transport)
            }
            add("access", "Check building access and reserve elevators", first?.shifted(-15))
            if let needs = requirements {
                let key = needs.id.uuidString
                for (location, home, date, kind) in [
                    ("pickup", needs.value.origin, first, MoveBookingRecordedKind.elevatorOrigin),
                    ("delivery", needs.value.destination, last, MoveBookingRecordedKind.elevatorDestination)
                ] {
                    if home.elevator == true && !bookings.contains(where: { $0.value.kind == kind }) {
                        add("lift-" + location + "-" + key, "Reserve an elevator at " + location, date?.shifted(-15), .schedule)
                    }
                    if home.truck == .limited {
                        add("truck-" + location + "-" + key, "Confirm truck clearance and shuttle options at " + location,
                            date?.shifted(-21), usesMover ? .movers : .transport)
                    }
                }
            }
            let inSeattle = MoveRoute.isSeattle(origin?.address) || MoveRoute.isSeattle(destination?.address)
            if inSeattle {
                add("reuse", "Find drop-offs for things you’re leaving behind", first?.shifted(-14), .rooms, link: MoveRoute.kingCountyReuse)
            }
            if done.contains("utilities") {
                add("utilities", "Earlier joint utility reminder", first?.shifted(-10))
            }
            // Keep the source for schedule readers. The app opens the private review first.
            add(MailReminder.task, "Review mail and address changes", first?.shifted(-14),
                link: route == .unknown ? nil : MoveRoute.mailForwarding)
            for stop in streetStops {
                let location = stop.side.rawValue
                let url = stop.container ? MoveRoute.seattleContainer : MoveRoute.seattleParking
                if stop.container {
                    add("container-\(location)", "Check Seattle Street Use for the container at \(location)",
                        stop.day?.shifted(-21), link: url, street: stop)
                } else {
                    add("curb-\(location)", "Check Seattle curb space for \(location)",
                        stop.day?.shifted(-14), link: url, street: stop)
                }
                let note = stop.container ? "Confirm any reserved space and notice before container placement"
                    : "Check the 72-hour sign target if reserving an unpaid Seattle space"
                add("post-\(location)", note + " · " + location, stop.signDay, link: url, street: stop)
            }
            if plan?.packing != .mover {
                let packing = packingDates
                for entry in packing {
                    add(entry.taskKey, packingTask(entry.roomName), entry.startByOn, .packing)
                }
                let supplies = !moving.isEmpty && itemsForPacking.isEmpty
                    ? "Check restrictions before buying supplies"
                    : plan?.packing == .shared
                        ? "Agree who provides each packing supply"
                        : "Set aside boxes and packing supplies"
                add("supplies", supplies, first?.shifted(-21), .packing)
            }
            add("essentials", "Set aside keys, medicine, documents and an overnight bag", first?.shifted(-1))
            add("before", "Photograph valuables before loading", first?.shifted(-1), .truck)
            add("pickup", usesMover ? "Check the crew, paperwork and loaded items" : "Check what goes on the truck", first, .truck, last: pickup?.latestOn)
            add("delivery", "Check every line at delivery and record damage", last, .truck, last: delivery?.latestOn)
            add("receipts", "Reconcile payments and keep receipts", delivery?.latestOn, .money)
        }
        for home in UtilityHome.allCases {
            let stop = UtilityStop(self, home: home)
            if stage != .closed || stop.date != nil || stop.disputed {
                // A local resource is available for this stop. The worksheet
                // asks about the provider before offering a transaction link.
                let address = home == .old ? origin?.address : destination?.address
                let portal = MoveRoute.isSeattle(address) ? MoveRoute.seattleUtilities : nil
                add(home.taskID, home.taskTitle, stop.reminder, link: portal, utility: stop)
                if let id = stop.bookingID, let day = stop.date {
                    add("booking-" + id.uuidString, home.kind.label, day, booking: id, utility: stop)
                }
            }
        }
        if householdStarted {
            for item in settledRooms.flatMap(\.items) {
                guard let entry = homeRecords[item.id] else { continue }
                let card = entry.value
                if let when = card.warrantyEndsOn {
                    add(entry.taskKey("warranty", on: when), "Check warranty · \(item.label)", when, .household, homeItem: item.id)
                }
                if let when = card.careOn {
                    add(entry.taskKey("care", on: when), "Home care · \(item.label)", when, .household, homeItem: item.id)
                }
            }
        }
        if stage == .closed {
            add("unpack", "Check fragile items as you unpack", delivery?.latestOn.shifted(2), .household)
            add("warranties", "Save appliance models and warranty dates", delivery?.latestOn.shifted(7), .household)
        }
        for booking in bookings {
            if booking.value.kind.utilityHome != nil { continue }
            if [.pickup, .delivery].contains(booking.value.kind), bookings.last(where: { $0.value.kind == booking.value.kind })?.id != booking.id { continue }
            add(booking.taskKey, booking.value.label, booking.value.startOn, booking: booking.id, last: booking.value.endOn)
        }
        return rows.sorted {
            ($0.done ? 1 : 0, $0.due?.description ?? "z", $0.id) < ($1.done ? 1 : 0, $1.due?.description ?? "z", $1.id)
        }
    }

    public func prompts(now: Date, primary: MovePrompt? = nil) -> [MovePrompt] {
        var result: [MovePrompt] = []
        let urgent = firstRequest?.id
        let pending = pendingRelease
        if let pending {
            if stage == .closed { result.append(releasePrompt(pending)) }
            if stage == .pickup || stage == .delivery {
                let load = Reconciliation(self)
                result.append(.init(stage == .pickup ? "Check the load" : "Check what arrived",
                                    stage == .pickup ? load.pickupSummary : load.deliverySummary, .truck))
            }
        }
        let candidate = usesMover && stage != .closed ? selected ?? (stage == .planning ? offers.last : nil) : nil
        let alert = candidate.flatMap { HandoffCheck(board: self, offer: $0, now: now).alerts.first }
        if let alert {
            result.append(.init("Before handoff or payment", alert.summary, .movers,
                                id: "movers.concern", companyAlert: alert))
        }
        if let first = openIncidents.first(where: { $0.id != urgent && $0.id != pending?.id }) {
            if case .release(let entry) = first {
                result.append(releasePrompt(entry))
            } else {
                result.append(.init(first.title, "Review the record and prepare a request.", .issues,
                                    id: "incident-" + first.id.uuidString, incident: IncidentTarget(first.id, on: self)))
            }
        }
        if let first = conflicts.first, stage != .closed, primary?.id != "timeline.conflict" { result.append(.init("Check the dates", first, .schedule)) }
        if stage == .planning && usesMover {
            let flags = currentQuoteFlags(now: now)
            if let top = AttentionCardBuilder.attentionCards(from: flags).first, top.severity == .critical || top.severity == .high {
                result.append(.init(top.title, top.explanation, .movers))
            }
            if alert == nil, let candidate, let finding = OfferReview(board: self, offer: candidate, now: now).findings.first {
                result.append(.init("Before signing", candidate.value.terms.vendor + " · " + finding, .movers))
            }
        }
        if stage == .planning {
            let linked = alert == nil ? [] : candidate.map { prospects(for: $0).map(\.id) } ?? []
            for lead in shortlist where !lead.paused && !linked.contains(lead.id) {
                let review = LeadAssessment(lead, route: route, now: now)
                let questions = lead.contactQuestions(on: self, today: .civil(now))
                if let caution = (review.concerns + lead.activeQuestions + questions).first {
                    result.append(.init("Review " + lead.name, caution, .movers))
                    break
                }
            }
        }
        if let coveragePrompt { result.append(coveragePrompt) }
        if stage == .closed, Reconciliation(self).unchecked > 0 {
            result.append(.init("Some lines are still unchecked", "Review delivery while you unpack.", .truck))
        }
        if householdStarted {
            for choice in HomeOverview(self, today: .civil(now)).pending where choice.needsAttention {
                result.append(.init(choice.title, choice.detail, .household, id: choice.id))
                if result.count >= 3 { break }
            }
        }
        return Array(result.prefix(3))
    }

    public func nextStep(today: CalendarDate) -> MovePrompt {
        if stage != .closed, let pendingRelease { return releasePrompt(pendingRelease) }
        switch stage {
        case .closed:
            let home = HomeOverview(self, today: today)
            return .init("Welcome home", home.summary + ". Review your rooms and upcoming care.", .household)
        case .pickup: return .init("Check the load", Reconciliation(self).pickupSummary, .truck)
        case .transit: return .init("Get ready for delivery", delivery?.human ?? "Confirm the delivery window and keep the paperwork handy.", .truck)
        case .delivery: return .init("Check what arrived", Reconciliation(self).deliverySummary, .truck)
        default: break
        }
        if let request = firstRequest {
            return .init("Extra requested · \(MoveMoney.display(request.value.amount))",
                         "This entry records a request only. Check the charges and ask for an itemized explanation.", .money)
        }
        if let lead = shortlist.first(where: { !$0.paused }), offers.isEmpty, documents.isEmpty,
           pickup.map({ CalendarDateMath.daysBetween(today, $0.earliestOn) > 0 }) ?? true {
            return .init("Your shortlist · " + lead.name, lead.nextAction(on: self, now: today.noon()), .movers)
        }
        if items.isEmpty && boxes.isEmpty && documents.isEmpty && offers.isEmpty && plan == nil && move.captureIntent == nil {
            if charges.isEmpty {
                return .init("Check a mover or an offer", "Enter the terms or open a PDF. You can add belongings later.", .movers)
            }
        }
        if let first = pickup?.earliestOn, CalendarDateMath.daysBetween(today, first) <= 0 {
            return .init("Ready for pickup?", "Start a record of the crew, belongings and any changes.", .truck)
        }
        if items.isEmpty && boxes.isEmpty && documents.isEmpty && offers.isEmpty {
            switch move.captureIntent {
            case .haveInventory:
                return .init("Bring in your list", "Paste a note or choose a spreadsheet exported as CSV or TSV. Review rooms, counts and what’s going.", .rooms, inventory: .list)
            case .quickEstimate, .scanHome:
                let quick = move.captureIntent == .quickEstimate
                if rooms.isEmpty {
                    return quick
                        ? .init("Start with quick picks", "Add a room, then choose common belongings to estimate size and weight.", .rooms, inventory: .addRoom)
                        : .init("Start with one room", "Name your first room. Count from a photo or scan on a supported device.", .rooms, inventory: .addRoom)
                }
                if rooms.count == 1, let room = rooms.first {
                    return quick
                        ? .init("Quick picks for \(room.name)", "Choose pieces and check each quantity. Sizes are rough estimates.", .rooms, inventory: .picks(room))
                        : .init("Walk through \(room.name)", "Count by hand or in a photo. Measure furniture with LiDAR on supported devices.", .rooms, inventory: .photos(room))
                }
                return .init("Choose a room", quick ? "Use quick picks for one room at a time." : "Count the pieces or check the room photos.", .rooms)
            default: break
            }
        }
        if plan != nil || !offers.isEmpty || !bookings.isEmpty || !reservations.isEmpty {
            let list = agenda(today: today)
            if let action = list.firstAction { return action }
            if list.active, let issue = conflicts.first {
                return .init("Check access and dates", issue, .schedule, id: "timeline.conflict")
            }
        }
        if items.isEmpty && boxes.isEmpty && documents.isEmpty && offers.isEmpty {
            if plan != nil, move.captureIntent == nil, reservations.isEmpty, shortlist.isEmpty {
                let key = usesMover ? "check-shortlist" : "transport"
                if !done.contains(key), let task = schedule(today: today).first(where: { $0.id == key }),
                   let rule = AgendaRule.match(key) {
                    return .init(task.title, usesMover ? route.firstCheck : rule.tip, task.destination ?? .schedule)
                }
            }
            return .init("Start with one room", "Walk through it, use photos or type a short list. Review what will travel.", .rooms)
        }
        if plan == nil && offers.isEmpty && documents.isEmpty {
            return .init("How will you move?", "Choose a method to tailor your checklist, dates and packing plan.", .schedule)
        }
        if usesMover && selected == nil {
            return .init(offers.isEmpty && documents.isEmpty ? "Get comparable estimates" : "Check the offer",
                         "Compare the terms and confirm who will have your belongings.", .movers)
        }
        if items.isEmpty && boxes.isEmpty { return .init("Add your belongings", "Compare what you own with what the mover included.", .rooms) }
        if plan?.packing != .mover && boxes.isEmpty && !BoxPlanner(self).cartons.isEmpty && !done.contains("supplies") { return .init("Plan your boxes", "Use your room inventory to prepare labels and a packing list.", .packing) }
        let task = schedule(today: today).first { !$0.done }
        return .init(task?.title ?? "Review your plan", task?.timing(today: today) ?? "Check reservations and delivery dates.", task?.destination ?? .schedule)
    }
}

public extension Booking {
    var taskKey: String { "booking-\(id.uuidString)" }
}
