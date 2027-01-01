import Foundation
import HomerContracts

/// An entry's stream is also its deletion unit. Display device time and server time separately.
public struct MoveRecord<Value: Sendable & Hashable>: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let occurredAt: Date
    public let recordedAt: Date?
    public let fromGuide: Bool
    public let value: Value

    init(_ event: EventEnvelope, _ value: Value) {
        id = event.streamId
        occurredAt = event.occurredAt
        recordedAt = event.recordedAt
        fromGuide = event.provenance.contains { $0.extractor.task == "seattle_import" }
        self.value = value
    }
}

public typealias Offer = MoveRecord<MoveOfferRecorded>
public typealias Condition = MoveRecord<MoveConditionRecorded>
public typealias Charge = MoveRecord<MoveMoneyRecorded>
public typealias Booking = MoveRecord<MoveBookingRecorded>
public typealias Reservation = MoveRecord<MoveReservationRecorded>
public typealias HomeItemRecord = MoveRecord<MoveHomeItemRecorded>

/// Project from total event order on cold start and after out-of-order sync.
public struct MoveBoard: Sendable {
    public let move: MoveProjection
    let routeRevision: RouteRevision
    public let origin: HomeProjection?
    public let destination: HomeProjection?
    public let rooms: [RoomProjection]
    public let items: [ItemProjection]
    public let additions: [ItemProjection]
    public let destinationRooms: [RoomProjection]
    public let homeHistory: [UUID: HomeHistory]
    public let boxes: [BoxProjection]
    public let captures: [CaptureProjection]
    /// Move-specific records at the new home stay out of the pickup inventory.
    public let destinationCaptures: [CaptureProjection]
    public let documents: [DocumentProjection]
    public private(set) var offers: [Offer] = []
    public private(set) var plan: MovePlanSelected?
    private(set) var offerChecks: [UUID: [MoveRecord<MoverCheckRecorded>]] = [:]
    public private(set) var checks: [UUID: MoveRecord<MoverCheckRecorded>] = [:]
    public private(set) var carrierChecks: [UUID: MoveRecord<MoverCheckRecorded>] = [:]
    public private(set) var phases: [MoveRecord<MoveStageChanged>] = []
    public private(set) var done: Set<String> = []
    public private(set) var bookings: [Booking] = []
    public private(set) var competingDates: [BookingAlternatives] = []
    public private(set) var charges: [Charge] = []
    public private(set) var stickers: [MoveRecord<MoveTagsRecorded>] = []
    public private(set) var observations: [Condition] = []
    public private(set) var separateRecords: [SeparateRecord] = []
    private(set) var heldAtPickup = Set<LoadLine.Key>()
    public private(set) var rentalRecords: [RentalRecord] = []
    public private(set) var journal: [MoveRecord<MoveJournalRecorded>] = []
    public private(set) var releases: [ReleaseEntry] = []
    public private(set) var releaseContacts: [ReleaseFollowup] = []
    public private(set) var issues: [UUID: MoveRecord<MoveIssueUpdated>] = [:]
    public private(set) var lossValues: [UUID: MoveRecord<MoveLossValueRecorded>] = [:]
    public private(set) var requirements: MoveRecord<MoveRequirementsSet>?
    public private(set) var scopes: [UUID: MoveRecord<MoveScopeRecorded>] = [:]
    public private(set) var measurements: [UUID: MoveRecord<MoveMeasurementRecorded>] = [:]
    public private(set) var homeRecords: [UUID: HomeItemRecord] = [:]
    public private(set) var reservations: [Reservation] = []
    public let entries: [EventEnvelope]
    public let shortlist: [Prospect]

    public var stage: MoveStageChangedStage { phases.last?.value.stage ?? .planning }
    public var selected: Offer? { offers.first { $0.id == plan?.offerId } }
    public var usesMover: Bool { plan?.method == nil || plan?.method == .professional }
    public var moving: [ItemProjection] { items.filter { $0.disposition == .move || $0.disposition == .undecided } }
    public var pickup: DateWindow? {
        bookings.last { $0.value.kind == .pickup }?.window ?? selected?.value.terms.pickup ?? move.dateWindow
    }
    public var delivery: DateWindow? {
        bookings.last { $0.value.kind == .delivery }?.window ?? selected?.value.terms.delivery
    }

    /// Use a freshly encrypted capture during command validation before committing the
    /// attachment and its report together. All of the normal reference filters still apply.
    public func withPendingCapture(_ pending: CaptureProjection) -> Self {
        .init(move: move, homes: [origin, destination].compactMap { $0 }, rooms: rooms + destinationRooms,
              items: items + additions, boxes: boxes,
              captures: captures + destinationCaptures + [pending], documents: documents, events: entries, routeRevision: routeRevision)
    }

    public init(
        move: MoveProjection, homes: [HomeProjection] = [], rooms: [RoomProjection] = [],
        items: [ItemProjection] = [], boxes: [BoxProjection] = [], captures: [CaptureProjection] = [],
        documents: [DocumentProjection] = [], events: [EventEnvelope] = [], routeRevision: RouteRevision = .init()
    ) {
        self.move = move
        self.routeRevision = routeRevision
        origin = homes.first { $0.id == move.originHomeId && $0.householdId == move.householdId }
        destination = homes.first { $0.id == move.destinationHomeId && $0.householdId == move.householdId }
        self.rooms = rooms.filter { $0.homeId == move.originHomeId && $0.householdId == move.householdId }
            .sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
        self.items = items.filter { $0.homeId == move.originHomeId && $0.householdId == move.householdId }
            .sorted { ($0.label, $0.id.uuidString) < ($1.label, $1.id.uuidString) }
        destinationRooms = rooms.filter { $0.homeId == move.destinationHomeId && $0.homeId != move.originHomeId &&
            $0.householdId == move.householdId }.sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) }
        additions = items.filter { $0.homeId == move.destinationHomeId && $0.homeId != move.originHomeId &&
            $0.householdId == move.householdId }.sorted { ($0.label, $0.id.uuidString) < ($1.label, $1.id.uuidString) }
        self.boxes = boxes.filter { $0.homeId == move.originHomeId && $0.householdId == move.householdId }
            .sorted { ($0.number, $0.id.uuidString) < ($1.number, $1.id.uuidString) }
        self.captures = captures.filter { $0.householdId == move.householdId && $0.homeId == move.originHomeId && ($0.moveId == nil || $0.moveId == move.id) }
            .sorted { ($0.takenAt, $0.id.uuidString) < ($1.takenAt, $1.id.uuidString) }
        destinationCaptures = captures.filter {
            $0.householdId == move.householdId && $0.homeId == move.destinationHomeId
                && $0.homeId != move.originHomeId && $0.moveId == move.id
        }.sorted { ($0.takenAt, $0.id.uuidString) < ($1.takenAt, $1.id.uuidString) }
        self.documents = documents.filter { $0.moveId == move.id && $0.householdId == move.householdId }
            .sorted { ($0.receivedAt, $0.id.uuidString) < ($1.receivedAt, $1.id.uuidString) }
        let streams = events.filter { $0.householdId == move.householdId && $0.streamType == .moveEntry }
        let deleted = Set(streams.compactMap { e -> UUID? in
            guard case .subjectDeleted(let d) = e.event, d.subjectType == .moveEntry, d.subjectId == e.streamId else { return nil }
            return d.subjectId
        })
        var seen = Set<UUID>()
        entries = EventOrder.sorted(streams).filter {
            if case .moveReleaseContactRecorded(let followup) = $0.event, deleted.contains(followup.reportId) { return false }
            if case .moveIssueUpdated(let update) = $0.event, deleted.contains(update.entryId) { return false }
            if case .moveSeparateRecorded(let value) = $0.event, deleted.contains(value.pickupId) { return false }
            return $0.event.boardMoveId == move.id && !deleted.contains($0.streamId) &&
                $0.leadKey.map(deleted.contains) != true && $0.costOwner.map(deleted.contains) != true &&
                $0.crewOwner.map(deleted.contains) != true && seen.insert($0.streamId).inserted
        }
        var dateDecisions: [MoveBookingChosen] = []
        var homeTasks = [MoveTaskChanged]()
        var hasMailReview = false
        var cards = [UUID: [HomeItemRecord]](), services = [UUID: [ServiceRecord]]()
        for event in entries {
            switch event.event {
            case .moveOfferRecorded(let value): offers.append(.init(event, value))
            case .movePlanSelected(let value): plan = value
            case .moverCheckRecorded(let value):
                offerChecks[value.offerId, default: []].append(.init(event, value))
                if value.subject == .carrier { carrierChecks[value.offerId] = .init(event, value) }
                else if value.subject == .company { checks[value.offerId] = .init(event, value) }
            case .moveStageChanged(let value): phases.append(.init(event, value))
            case .moveMailReviewed: hasMailReview = true
            case .moveTaskChanged(let value) where MailReminder.recognizes(value.key): hasMailReview = true
            case .moveTaskChanged(let value) where value.homeReminder: homeTasks.append(value)
            case .moveTaskChanged(let value):
                if value.done { done.insert(value.key) } else { done.remove(value.key) }
            case .moveBookingRecorded(let value): bookings.append(.init(event, value))
            case .moveBookingChosen(let value): dateDecisions.append(value)
            case .moveMoneyRecorded(let value):
                if MoveMoney.isValid(value.amount) { charges.append(.init(event, value)) }
            case .moveTagsRecorded(let value): stickers.append(.init(event, value))
            case .moveSeparateRecorded(let value): separateRecords.append(.init(event, value))
            case .moveConditionRecorded(let value):
                observations.append(.init(event, value))
                let key = LoadLine.Key(subject: value.subject, id: value.subjectId)
                if value.status == .withheld { heldAtPickup.insert(key) }
                if value.status == .loaded || value.status == .countedPickup { heldAtPickup.remove(key) }
            case .moveRentalRecorded(let value):
                if value.walk.issue == nil { rentalRecords.append(.init(event,value)) }
            case .moveJournalRecorded(let value): journal.append(.init(event, value))
            case .moveReleaseRecorded(let value):
                if (try? value.report.checkRelease()) != nil { releases.append(.init(event, value)) }
            case .moveReleaseContactRecorded(let value):
                if (try? value.contact.checkRelease()) != nil { releaseContacts.append(.init(event, value)) }
            case .moveIssueUpdated(let value): issues[value.entryId] = .init(event, value)
            case .moveRequirementsSet(let value):
                if (try? value.validate()) != nil { requirements = .init(event, value) }
            case .moveScopeRecorded(let value):
                if value.consistent { scopes[value.offerId] = .init(event, value) }
            case .moveLossValueRecorded(let value):
                let amounts = [value.declaredValue, value.replacementCost, value.repairEstimate].compactMap { $0 }
                if !amounts.isEmpty && amounts.allSatisfy(MoveMoney.isValid) {
                    lossValues[value.entryId] = .init(event, value)
                }
            case .moveMeasurementRecorded(let value): measurements[value.entryId] = .init(event, value)
            case .moveHomeItemRecorded(let value): cards[value.itemId, default: []].append(.init(event, value))
            case .moveHomeServiceRecorded(let value): services[value.itemId, default: []].append(.init(event, value))
            case .moveReservationRecorded(let value): reservations.append(.init(event, value))
            default: break
            }
        }
        let liveReports = Set(releases.map(\.id))
        releaseContacts.removeAll { !liveReports.contains($0.value.reportId) }
        let lossReports = Set(observations.filter { $0.value.reportedLoss }.map(\.id))
        lossValues = lossValues.filter { lossReports.contains($0.key) }
        let liveOffers = Set(offers.map(\.id))
        shortlist = Prospect.project(entries, offers: liveOffers)
        scopes = scopes.filter { liveOffers.contains($0.key) }
        let measured = Set(offers.map(\.id) + charges.filter { $0.value.kind == .extraRequested }.map(\.id))
        measurements = measurements.filter { measured.contains($0.key) && ShipmentReading($0.value.value) != nil }
        let liveItems = Set((self.items + additions).map(\.id))
        let privateKeys = Set(cards.keys).union(services.keys).intersection(liveItems)
        homeHistory = Dictionary(uniqueKeysWithValues: privateKeys.map {
            ($0, HomeHistory(cards: cards[$0] ?? [], jobs: services[$0] ?? []))
        })
        homeRecords = homeHistory.compactMapValues(\.current)
        // Older checklist keys used the item. Relate those marks only to
        // their original legacy series, never to a fresh card after erasure.
        for task in homeTasks {
            guard let owner = task.homeOwner else { continue }
            let key: String
            if owner.type == .item {
                guard let root = homeHistory[owner.id]?.cards.last(where: { $0.value.previousIds == nil }) else { continue }
                let kind = task.key.hasPrefix("care-") ? "care" : "warranty"
                key = "\(kind)-card-\(root.id.uuidString)-\(task.key.suffix(10))"
            } else { key = task.key }
            if task.done { done.insert(key) } else { done.remove(key) }
        }
        let superseded = Set(reservations.compactMap(\.value.supersedesId))
        reservations.removeAll { superseded.contains($0.id) }
        // Only the dates of a superseded booking become inactive. Its source remains in
        // Activity. Deleting a replacement restores the previous reservation.
        let dates = BookingProjection(history: bookings, decisions: dateDecisions)
        bookings = dates.active
        competingDates = dates.competing
        // Earlier whole checks are still in the ledger. Expose only the
        // decision that applies to the final homes and active dates.
        if hasMailReview && MailReminder(self).done { done.insert(MailReminder.task) }
    }
}

extension HomerEvent {
    public var boardMoveId: UUID? {
        switch self {
        case .moveOfferRecorded(let v): v.moveId
        case .movePlanSelected(let v): v.moveId
        case .moverCheckRecorded(let v): v.moveId
        case .moverLeadRecorded(let v): v.moveId
        case .moverLeadChecked(let v): v.moveId
        case .moverLeadUpdate(let v): v.moveId
        case .moverLeadLinked(let v): v.moveId
        case .moveStageChanged(let v): v.moveId
        case .moveTaskChanged(let v): v.moveId
        case .moveMailReviewed(let v): v.moveId
        case .moveBookingRecorded(let v): v.moveId
        case .moveBookingChosen(let v): v.moveId
        case .moveMoneyRecorded(let v): v.moveId
        case .moveTagsRecorded(let v): v.moveId
        case .moveConditionRecorded(let v): v.moveId
        case .moveSeparateRecorded(let v): v.moveId
        case .moveJournalRecorded(let v): v.moveId
        case .moveRentalRecorded(let v): v.moveId
        case .moveShiftRecorded(let v): v.moveId
        case .moveReleaseRecorded(let v): v.moveId
        case .moveReleaseContactRecorded(let v): v.moveId
        case .moveIssueUpdated(let v): v.moveId
        case .moveRequirementsSet(let v): v.moveId
        case .moveScopeRecorded(let v): v.moveId
        case .moveLossValueRecorded(let v): v.moveId
        case .moveMeasurementRecorded(let v): v.moveId
        case .moveHomeItemRecorded(let v): v.moveId
        case .moveHomeServiceRecorded(let v): v.moveId
        case .moveCostPlanRecorded(let v): v.moveId
        case .moveReservationRecorded(let v): v.moveId
        default: nil
        }
    }
}

extension Booking {
    public var window: DateWindow {
        .init(earliestOn: value.startOn, latestOn: value.endOn, flexibility: value.startOn == value.endOn ? .exact : .flexible)
    }
}

extension MoveBoard {
    /// Exercise the same effective dates and reservation checks the saved plan uses.
    func previewReference(_ offerID: UUID?) -> Self {
        var copy = self
        copy.plan = .init(
            type: "move.plan_selected", moveId: move.id, method: .professional,
            packing: plan?.packing ?? .household, priority: plan?.priority ?? .cost,
            offerId: offerID, preferences: plan?.preferences)
        return copy
    }
}
