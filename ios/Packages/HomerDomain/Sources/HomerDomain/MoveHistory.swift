import Foundation
import HomerContracts

public struct ActivityLine: Identifiable, Sendable {
    public let id: UUID
    public let time: Date
    public let confirmed: Date?
    public let title: String
    public let detail: String?
    public let captureID: UUID?
    public enum HouseholdCheck: Sendable {
        case waiting
        case pickup(UUID, review: LoadLine?)
    }
    public let householdCheck: HouseholdCheck?
}

public struct SettledRoom: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let items: [ItemProjection]
    public let boxes: [BoxProjection]
    public var warrantyCandidates: [ItemProjection] {
        items.filter { [.appliance, .electronics].contains($0.category) }
    }
}

public extension MoveBoard {
    /// Preserve each inventory identity. Only confirmed arrivals have a settled
    /// room. Changing rooms affects this view, never an old cargo manifest.
    var settledRooms: [SettledRoom] {
        // A carton receipt and an item receipt are different evidence,
        // including when older imported records reused an identifier.
        settledRooms(in: Reconciliation(self))
    }

    internal func settledRooms(in cargo: Reconciliation) -> [SettledRoom] {
        let received = Set(cargo.lines.filter(\.confirmedAtHome).map(\.key))
        let roomNames = Dictionary(rooms.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        var grouped = [String: (name: String, items: [ItemProjection], boxes: [BoxProjection])]()
        for item in items + additions where received.contains(.init(subject: .item, id: item.id)) || isAfterMove(item) {
            let card = homeRecords[item.id]?.value
            let name = card?.roomLabel ?? roomNames[item.roomId] ?? "Unassigned"
            grouped[name.lowercased(), default: (name, [], [])].items.append(item)
        }
        for box in boxes where received.contains(.init(subject: .box, id: box.id)) {
            let name = roomNames[box.roomId] ?? "Unassigned"
            grouped[name.lowercased(), default: (name, [], [])].boxes.append(box)
        }
        return grouped.keys.sorted().compactMap { key in
            guard let group = grouped[key] else { return nil }
            return SettledRoom(id: key, name: group.name, items: group.items, boxes: group.boxes)
        }
    }

    func settledRooms(matching search: String) -> [SettledRoom] {
        HomeRoomIndex(self).matching(search)
    }

    /// Delete the entire history of a private home card in one transaction.
    /// The item and its delivery report remain. A stale sheet cannot delete
    /// someone else's newer edit without the resident seeing it first.
    func removeHomeDetails(item: UUID, expected: UUID, context: CommandContext) throws -> [EventEnvelope] {
        guard homeRecords[item]?.id == expected, let snapshot = homeSnapshot(item) else { throw MoveInputError.reference }
        return try eraseHomeHistory(snapshot, context: context)
    }

    var activity: [ActivityLine] {
        let cargo = Dictionary(Reconciliation(self).lines.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
        let lines = cargo.mapValues(\.label)
        let pickups = Dictionary(observations.filter { $0.value.status == .withheld }.map {
            ($0.id, LoadLine.Key(subject: $0.value.subject, id: $0.value.subjectId))
        }, uniquingKeysWith: { a, _ in a })
        let tasks = Dictionary(schedule(today: .civil(entries.first?.occurredAt ?? Date(timeIntervalSince1970: 0))).map { ($0.completionKey, $0.title) },
                               uniquingKeysWith: { first, _ in first })
        let packed = Dictionary(items.map { (Self.packedKey($0.id), $0.label) }, uniquingKeysWith: { first, _ in first })
        var closures = [UUID: Int]()
        let needingReview = Set(offerChecks.compactMap { id, calls in
            calls.contains(where: { $0.value.resolvedCheckIds != nil }) ? id : nil
        })
        for offer in offers where needingReview.contains(offer.id) {
            for party in [MoverCheckRecordedSubject.company, .carrier] {
                closures.merge(OfferChecks(self, offer, subject: party).closed, uniquingKeysWith: max)
            }
        }
        return entries.reversed().compactMap { envelope in
            func row(_ title: String, _ detail: String? = nil, photo: UUID? = nil,
                     check: ActivityLine.HouseholdCheck? = nil) -> ActivityLine {
                .init(id: envelope.streamId, time: envelope.occurredAt, confirmed: envelope.recordedAt,
                      title: title, detail: detail, captureID: photo, householdCheck: check)
            }
            switch envelope.event {
            case .moveRentalRecorded(let value):
                return row("Rental walkthrough", value.walk.home == .entering ? "Moving in" : "Moving out")
            case .moveShiftRecorded(let value):
                return row(value.seriesId == nil ? "Crew log started" : "Crew log updated", value.shift.part.label)
            case .moveCostPlanRecorded(let value):
                return row(value.seriesId == nil ? "Cost option saved" : "Cost option revised", value.sheet.title)
            case .moveOfferRecorded(let value):
                return row("\(value.kind.label) · \(value.terms.vendor)", MoveMoney.display(value.terms.total))
            case .movePlanSelected(let value): return row("Plan · " + value.method.label, value.priority.rawValue.capitalized)
            case .moverCheckRecorded(let value):
                let decision = closures[envelope.streamId].map { "Earlier checks you resolved · " + String($0) }
                    ?? (value.resolvedCheckIds == nil ? nil : "Review the earlier checks again")
                let result = value.result == .matched ? "reported match" : value.result.rawValue
                let details = [value.registeredName, value.registration, value.carrierComparison, value.inquiry?.summary,
                               decision].compactMap { $0 }.joined(separator: " · ")
                return row("\(value.subject == .carrier ? "Carrier" : "Company") check · \(result)", details)
            case .moverLeadRecorded(let value):
                return row("Shortlist · " + value.profile.name, [value.profile.origin.label, value.profile.role.label].joined(separator: " · "))
            case .moverLeadChecked(let value):
                return row("Prospect check · " + (prospect(value.leadId)?.name ?? "Review pending"), value.summary)
            case .moverLeadUpdate(let value):
                return row(value.kind.label, prospect(value.leadId)?.name)
            case .moverLeadLinked(let value):
                guard offers.contains(where: { $0.id == value.offerId }) else { return nil }
                return row("Offer linked", prospect(value.leadId)?.name)
            case .moveStageChanged(let value): return row(value.stage.label)
            case .moveMailReviewed(let value):
                if value.whole { return row("Mail reminder checked") }
                if value.steps.isEmpty { return row("Mail reminder reopened") }
                return row("Mail review", "\(value.steps.count) of 3 steps reviewed")
            case .moveTaskChanged(let value):
                if value.key == MailReminder.task {
                    return row(value.done ? "Mail reminder checked" : "Mail reminder reopened")
                }
                if let piece = packed[value.key] { return row(value.done ? "Packed separately" : "Returned to packing plan", piece) }
                if !value.done, let home = UtilityHome.allCases.first(where: { $0.taskID == value.key }) {
                    return row("Recheck after a date removal", home.action)
                }
                let title = tasks[value.key] ?? (OvernightReminder.recognizes(value.key) ? "Overnight bag" : nil)
                return row(value.done ? "Task completed" : "Task reopened", title)
            case .moveBookingChosen:
                return row("Competing dates reviewed")
            case .moveBookingRecorded(let value):
                let dates = HumanDateFormatting.humanDateRange(from: value.startOn, to: value.endOn)
                let source = envelope.provenance.compactMap { fact -> String? in
                    if fact.extractor.task == "date_message" { return fact.source.locator?.section }
                    if fact.extractor.task == "offer_dates" { return "Based on recorded terms" }
                    return nil
                }.first
                return row(value.label, [dates, source].compactMap { $0 }.joined(separator: " · "))
            case .moveMoneyRecorded(let value):
                return row("\(value.kind.label) · \(MoveMoney.display(value.amount))", value.reason)
            case .moveTagsRecorded(let value):
                let key = LoadLine.Key(subject: .init(rawValue: value.subject.rawValue), id: value.subjectId)
                return row("Mover stickers · " + (lines[key] ?? "Removed subject"),
                           value.codes.isEmpty ? "Cleared" : "\(value.codes.count) recorded")
            case .moveSeparateRecorded(let value):
                let source = cargo[value.lineKey]
                let linked = pickups[value.pickupId] == value.lineKey
                let current = source?.reviewSeparate == true && source?.pickupNote?.id == value.pickupId
                let parent: ActivityLine.HouseholdCheck =
                    linked ? .pickup(value.pickupId, review: current ? source : nil) : .waiting
                return row("\(source?.label ?? "Removed subject") · \(value.choice.title)",
                           "Household check · \(value.expected) · No new handoff", check: parent)
            case .moveConditionRecorded(let value):
                let key = LoadLine.Key(subject: value.subject, id: value.subjectId)
                return row("\(lines[key] ?? "Removed subject") · \(value.summary)", value.detail, photo: value.captureId)
            case .moveJournalRecorded(let value): return row(value.kind.label, value.detail, photo: value.captureId)
            case .moveRequirementsSet(let value):
                return row("Building access and services updated", value.topics.map(\.label).joined(separator: ", "))
            case .moveScopeRecorded(let value):
                return row("Items and services reviewed", offers.first { $0.id == value.offerId }?.value.terms.vendor)
            case .moveLossValueRecorded: return row("Values for loss or damage updated")
            case .moveMeasurementRecorded(let value):
                guard value.volumeCuFt != nil || value.weightLb != nil else {
                    return row("Stated figures withdrawn", "The original offer or request remains on file.")
                }
                let detail = [ShipmentReading(value)?.label, ShipmentReading.correctionNotice(value)]
                    .compactMap { $0 }.joined(separator: " · ")
                return row("Reported shipment size", detail)
            case .moveHomeItemRecorded(let value):
                return row("Home details updated", lines[.init(subject: .item, id: value.itemId)] ?? additions.first { $0.id == value.itemId }?.label)
            case .moveHomeServiceRecorded(let value):
                return row("Home service recorded", lines[.init(subject: .item, id: value.itemId)] ?? additions.first { $0.id == value.itemId }?.label)
            case .moveReservationRecorded(let value):
                return row("Reservation · " + value.terms.vendor, MoveMoney.display(value.terms.total))
            case .moveReleaseRecorded(let value):
                guard releases.contains(where: { $0.id == envelope.streamId }) else { return nil }
                return row("Original report · " + value.report.kind.label, value.report.history)
            case .moveReleaseContactRecorded(let value):
                guard releaseContacts.contains(where: { $0.id == envelope.streamId }) else { return nil }
                return row(value.contact.kind.label, value.contact.detail)
            case .moveIssueUpdated(let value):
                return row("Issue · " + value.state.rawValue.capitalized, value.remedy)
            default: return nil
            }
        }
    }
}
