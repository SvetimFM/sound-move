import Foundation
import HomerContracts

public extension ReservationTermsKind {
    var label: String {
        switch self {
        case .truck: "Truck"
        case .trailer: "Trailer"
        case .container: "Portable container"
        case .labor: "Moving help"
        case .storage: "Storage"
        default: "Other service"
        }
    }
    var startLabel: String {
        switch self {
        case .truck, .trailer: "Collect equipment"
        case .container: "Receive empty container"
        case .labor: "Meet helpers"
        case .storage: "Start storage"
        default: "Service starts"
        }
    }
    var endLabel: String {
        switch self {
        case .truck, .trailer: "Return equipment"
        case .container: "Confirm container collection"
        case .labor: "Finish work"
        case .storage: "End storage"
        default: "Service ends"
        }
    }
}

public extension ReservationTerms {
    var details: [(String, String)] { details(showYear: false) }

    func details(showYear: Bool) -> [(String, String)] {
        [
            ("Company", vendor), ("Service", kind.label), ("Equipment", equipment ?? "Not stated"),
            ("From", fromCity ?? "Not stated"), ("To", toCity ?? "Not stated"),
            (kind.startLabel, startWindow?.dates(showYear: showYear) ?? "Not stated"),
            (kind.endLabel, endWindow?.dates(showYear: showYear) ?? "Not stated"),
            ("Protection", coverage ?? "Not stated"),
            ("Booked hours", hours.map(ShipmentReading.number) ?? "Not stated"),
            ("Crew size", workers.map(String.init) ?? "Not stated"),
            ("Total", MoveMoney.display(total))
        ]
    }

    func changes(from previous: Self) -> [TermChange] {
        func fullDate(_ w: DateWindow?) -> String {
            guard let w else { return "Not stated" }
            return "\(w.earliestOn) – \(w.latestOn) · \(w.flexibility.rawValue)"
        }
        return zip(previous.details, details).enumerated().compactMap { index, values in
            let (a, b) = values
            if a.1 != b.1 { return TermChange(field: b.0, before: a.1, after: b.1) }
            if index == 5 && startWindow != previous.startWindow {
                return TermChange(field: "Start", before: fullDate(previous.startWindow), after: fullDate(startWindow))
            }
            if index == 6 && endWindow != previous.endWindow {
                return TermChange(field: "End", before: fullDate(previous.endWindow), after: fullDate(endWindow))
            }
            return nil
        }
    }

    /// Warnings use civil windows. Empty-container placement and moving help can occur
    /// on different days from pickup. Neither silently changes the user's move dates.
    func questions(pickup: DateWindow?, delivery: DateWindow?) -> [String] {
        var flags: [String] = []
        if startWindow == nil { flags.append("Check the service date and arrival time.") }
        if endWindow == nil && [.truck,.trailer,.container,.storage].contains(kind) {
            flags.append("Confirm when the equipment or storage period ends.")
        }
        if let first = startWindow?.latestOn, let last = endWindow?.earliestOn,
           CalendarDateMath.daysBetween(first, last) < 0 {
            flags.append("The start and end windows overlap. Confirm the actual times.")
        }
        if [.truck,.trailer,.container].contains(kind), let pickup {
            if let start = startWindow?.latestOn, CalendarDateMath.daysBetween(pickup.earliestOn, start) > 0 {
                flags.append("Equipment may arrive after loading begins. Confirm the pickup window.")
            }
            if let end = endWindow?.earliestOn, CalendarDateMath.daysBetween(end, pickup.latestOn) > 0 {
                flags.append("The rental or collection date may fall before loading ends.")
            }
        }
        if [.truck,.trailer].contains(kind), let end = endWindow?.earliestOn, let delivery,
           CalendarDateMath.daysBetween(end, delivery.latestOn) > 0 {
            flags.append("Equipment may be due back before delivery is complete.")
        }
        if kind == .labor, let start = startWindow, let pickup, let delivery {
            if CalendarDateMath.daysBetween(start.latestOn, pickup.earliestOn) > 0 ||
                CalendarDateMath.daysBetween(delivery.latestOn, start.earliestOn) > 0 {
                flags.append("Helpers are booked outside the move dates. Check whether the work is for packing, loading or unloading.")
            }
        }
        return flags
    }

    var costQuestions: [String] {
        var result = total == nil ? ["Ask for the total, taxes and any required deposit."] : []
        switch kind {
        case .truck, .trailer:
            result.append("Confirm included days and miles, rates for extra time or distance, fuel and return fees.")
        case .container, .storage:
            result.append("Check each drop-off, collection, storage month, access fee and cancellation term.")
        case .labor:
            if hours == nil || workers == nil { result.append("Confirm the number of helpers and hours included.") }
            result.append("Check the minimum, travel time, stairs and overtime rates.")
        default: result.append("Ask which services and extra charges are included.")
        }
        return result
    }
}

public extension MoveBoard {
    func earlierReservations(_ row: Reservation) -> [Reservation] {
        var lookup: [UUID: Reservation] = [:]
        for event in entries {
            if case .moveReservationRecorded(let r) = event.event {
                lookup[event.streamId] = Reservation(event, r)
            }
        }
        var preceding: [Reservation] = []
        var seen = Set([row.id]), next = row.value.supersedesId
        while let key = next, seen.insert(key).inserted, let previous = lookup[key] {
            preceding.append(previous)
            next = previous.value.supersedesId
        }
        return preceding
    }

    var reservationConflicts: [String] { reservationConflicts(pickup: pickup, delivery: delivery) }

    func reservationConflicts(pickup: DateWindow?, delivery: DateWindow?) -> [String] {
        ScheduleIssue.messages(reservationIssues(pickup: pickup, delivery: delivery))
    }

    internal func reservationIssues(pickup: DateWindow?, delivery: DateWindow?) -> [ScheduleIssue] {
        var messages: [ScheduleIssue] = []
        var revisions = Set<UUID>()
        var collision = false
        for record in reservations {
            let t = record.value.terms
            if let previous = record.value.supersedesId, !revisions.insert(previous).inserted { collision = true }
            for question in t.questions(pickup: pickup, delivery: delivery) {
                messages.append(.init(.service(record.id, question), t.vendor + " · " + question))
            }
        }
        if collision {
            messages.insert(.init(.duplicateReservation, "Two updates refer to the same booking. Confirm the current one before counting costs."), at: 0)
        }
        return messages
    }

    /// Only the leading question appears on move home. Explicitly marked valuables and
    /// matching exclusion examples come before generic questions. Details remain inside.
    var coveragePrompt: MovePrompt? {
        guard stage == .planning || stage == .pickup else { return nil }
        let records = reservations.filter { [.truck, .container, .trailer, .labor, .storage].contains($0.value.terms.kind) }
        let questions = records.compactMap { record -> (Int, MovePrompt)? in
            guard !done.contains("reservation-review-" + record.id.uuidString) else { return nil }
            let product = CoverageProduct.identify(record.value.terms)
            let review = CoverageReview(product, board: self)
            guard let first = review.questions.first else { return nil }
            let priority = ["excluded", "container", "valuable", "fragile", "unknown"].firstIndex(of: first.id) ?? 10
            return (priority, .init(first.title, record.value.terms.vendor + " · " + first.reason, .transport))
        }
        return questions.min(by: { $0.0 < $1.0 })?.1
    }
}
