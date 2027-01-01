import Foundation
import HomerContracts

public struct SeattleImport: Sendable {
    public let moveID: UUID
    public let events: [EventEnvelope]
}

public extension SeattleFile {
    /// A single application command after the user has reviewed the entire move. The caller
    /// appends this batch once. The same command yields the same IDs if it must be retried.
    func prepare(in household: UUID, context: CommandContext, packing: MovePlanSelectedPacking? = nil,
                 priority: MovePlanSelectedPriority? = nil) throws -> SeattleImport {
        let saved = choices?.answers ?? MethodAnswers()
        return try SeattleImportBuilder(file: self, household: household, context: context)
            .build(packing ?? saved.packing, priority ?? saved.priority)
    }
}

/// Local to one call. Never interprets a stream ID, household, event name, timestamp for
/// ordering, payment instruction, URL or media authorization from the input.
private final class SeattleImportBuilder {
    let file: SeattleFile
    let household: UUID
    let context: CommandContext
    let move: UUID
    let origin: UUID
    let destination: UUID
    var book: SeattleBook { file.book }
    var foreign: [UUID: UUID] = [:]
    var rooms: [String: UUID] = [:]
    var records: [EventEnvelope] = []
    private var originalPlan: (id: UUID, sites: String)?
    var slot = 3

    init(file: SeattleFile, household: UUID, context: CommandContext) {
        self.file = file
        self.household = household
        self.context = context
        move = DeterministicID.derive(from: context.commandId, index: 0)
        origin = DeterministicID.derive(from: context.commandId, index: 1)
        destination = DeterministicID.derive(from: context.commandId, index: 2)
    }

    func allocate(_ external: UUID? = nil) -> UUID {
        let id = DeterministicID.derive(from: context.commandId, index: slot)
        slot += 1
        if let external { foreign[external] = id }
        return id
    }

    func local(_ id: UUID) throws -> UUID {
        guard let target = foreign[id] else { throw SeattleFileError.reference }
        return target
    }

    func write(_ event: HomerEvent, stream: StreamType = .moveEntry, to target: UUID? = nil,
               at date: Date? = nil, heuristic: Bool = false) throws {
        let id = target ?? allocate()
        let ctx = date.map(context.reporting) ?? context
        let (actor, human) = EventEnvelopeBuilder.userActionProvenance(context: ctx)
        let source = SourceRef(kind: .userInput, id: context.commandId.uuidString, locator: .init(page: nil,
            section: "Homer Seattle · file copy", quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil))
        let input = Provenance(source: source, extractor: .init(kind: .rule, task: "seattle_import",
            taskVersion: file.version, model: nil, promptVersion: nil, runId: nil), confidence: nil)
        var provenance = human + [input]
        if heuristic {
            provenance.append(.init(source: .init(kind: .derived, id: context.commandId.uuidString, locator: nil),
                extractor: .init(kind: .rule, task: "packed_size_v1", taskVersion: "1", model: nil, promptVersion: nil, runId: nil),
                confidence: 0.3))
        }
        let entry = try EventEnvelopeBuilder.makeEnvelope(index: slot, householdId: household, streamType: stream,
            streamId: id, event: event, actor: actor, provenance: provenance, proposalId: nil, context: ctx)
        slot += 1
        records.append(entry)
    }

    func build(_ packing: MovePlanSelectedPacking, _ priority: MovePlanSelectedPriority) throws -> SeattleImport {
        try write(.homeAdded(.init(type: "home.added", homeId: origin, address: file.origin, kind: nil)),
                  stream: .household, to: household)
        try write(.homeAdded(.init(type: "home.added", homeId: destination, address: file.destination, kind: nil)),
                  stream: .household, to: household)
        let date = book.profile.pickupOn.map { DateWindow(earliestOn: $0, latestOn: $0, flexibility: .unknown) }
        try write(.moveCreated(.init(type: "move.created", moveId: move, originHomeId: origin,
            destinationHomeId: destination, dateWindow: date, captureIntent: .haveInventory)), stream: .move, to: move)
        try addOffers(packing, priority)
        try addSchedule()
        try addPieces()
        try addActivity()
        try addWorksheets()
        try addPlanning()
        return SeattleImport(moveID: move, events: records)
    }

    func addOffers(_ packing: MovePlanSelectedPacking, _ priority: MovePlanSelectedPriority) throws {
        for value in book.offers {
            let baseline = try value.baselineId.map(local)
            try write(.moveOfferRecorded(.init(type: "move.offer_recorded", moveId: move,
                kind: .init(rawValue: value.kind.rawValue), baselineId: baseline, documentId: nil, terms: value.terms)),
                to: allocate(value.id), at: value.occurredAt)
        }
        let planID = allocate()
        var preferences: MovePreferences?
        if let saved = file.choices {
            let sites = CostContext.siteKey(household: household, move: move,
                origin: .init(id: origin, householdId: household, address: file.origin, kind: nil),
                destination: .init(id: destination, householdId: household, address: file.destination, kind: nil))
            preferences = MovePreferences(canDrive: saved.canDrive, vehicle: saved.vehicle,
                placement: saved.placement, hiredLoading: saved.hiredLoading, firmDays: saved.firmDays,
                budget: saved.budget, sites: sites)
            if saved.answers.packing == packing && saved.answers.priority == priority {
                originalPlan = (planID, sites)
            }
        }
        try write(.movePlanSelected(.init(type: "move.plan_selected", moveId: move,
            method: .init(rawValue: book.profile.method.rawValue), packing: packing,
            priority: priority, offerId: try book.selected.map(local), preferences: preferences)), to: planID)
        let calls = Dictionary(uniqueKeysWithValues: (file.worksheets?.calls ?? []).map { ($0.checkId, $0.inquiry) })
        for row in book.checks {
            try write(.moverCheckRecorded(.init(type: "mover.check_recorded", moveId: move,
                offerId: try local(row.offerId), source: .init(rawValue: row.source.rawValue),
                result: .init(rawValue: row.result.rawValue), registeredName: row.registeredName,
                registration: row.registration, subject: .init(rawValue: row.subject.rawValue), inquiry: calls[row.id],
                resolvedCheckIds: nil, carrierNumberMatched: nil)),
                to: allocate(row.id), at: row.occurredAt)
        }
    }

    func addSchedule() throws {
        var previous = [MoveBookingRecordedKind: UUID]()
        for row in file.worksheets?.earlierDates ?? [] {
            let kind = MoveBookingRecordedKind(rawValue: row.kind.rawValue)
            let id = allocate(row.id)
            try write(.moveBookingRecorded(.init(type: "move.booking_recorded", moveId: move, kind: kind,
                label: "Earlier \(row.kind.rawValue)", startOn: row.previousOn, endOn: row.previousOn,
                supersedesId: previous[kind])), to: id, at: row.occurredAt)
            previous[kind] = id
        }
        for (kind, name, day): (MoveBookingRecordedKind, String, CalendarDate?) in [
            (.pickup, "Planned pickup", book.profile.pickupOn), (.delivery, "Planned delivery", book.profile.deliveryOn)
        ] {
            if let day {
                try write(.moveBookingRecorded(.init(type: "move.booking_recorded", moveId: move, kind: kind,
                    label: name, startOn: day, endOn: day, supersedesId: previous[kind])))
            }
        }
        for row in book.bookings {
            let previous = try row.supersedesId.map(local)
            try write(.moveBookingRecorded(.init(type: "move.booking_recorded", moveId: move,
                kind: .init(rawValue: row.kind.rawValue), label: row.label, startOn: row.startOn, endOn: row.endOn,
                supersedesId: previous)), to: allocate(row.id), at: row.occurredAt)
        }
        let planTaskSuffix = originalPlan.map {
            CostContext.methodKey(source: $0.id, sites: $0.sites, entries: records)
        }
        // Rebuild local reminder keys from the translated homes
        // and dates. Neither identifiers nor check keys come from the file.
        var reminderKeys = [String: String]()
        // A newer envelope can also include both utility stops.
        let hasMail = !file.mail.isEmpty || book.done.contains(MailReminder.task)
        if hasMail || book.hasUtilityPlan || book.done.contains(OvernightReminder.task) {
            let window = book.profile.pickupOn.map { DateWindow(earliestOn: $0, latestOn: $0, flexibility: .unknown) }
            let projection = MoveProjection(id: move, householdId: household, originHomeId: origin,
                                            destinationHomeId: destination, dateWindow: window, captureIntent: .haveInventory)
            let board = MoveBoard(move: projection, homes: [
                .init(id: origin, householdId: household, address: file.origin, kind: nil),
                .init(id: destination, householdId: household, address: file.destination, kind: nil)
            ], events: records)
            if hasMail {
                let mail = try MailReminder(board).record(whole: file.mail.isEmpty, steps: file.mail)
                try write(.moveMailReviewed(mail))
            }
            if book.done.contains(OvernightReminder.task) {
                reminderKeys[OvernightReminder.task] = OvernightReminder(board).completion
            }
            for home in UtilityHome.allCases {
                let stop = UtilityStop(board, home: home)
                reminderKeys[home.taskID] = stop.completion
                if let id = stop.bookingID { reminderKeys["booking-" + id.uuidString] = stop.dayCompletion }
            }
        }
        for key in book.done where key != MailReminder.task {
            var mapped = key
            if key.hasPrefix("plan-") {
                // A changed decision reopens its method-specific checks.
                guard let planTaskSuffix else { continue }
                mapped += "-" + planTaskSuffix
            }
            for prefix in ["check-", "agreement-", "cancel-", "booking-"] where key.hasPrefix(prefix) {
                if let id = UUID(uuidString: String(key.dropFirst(prefix.count))) {
                    mapped = prefix + (try local(id)).uuidString
                }
            }
            try write(.moveTaskChanged(.init(type: "move.task_changed", moveId: move, key: reminderKeys[mapped] ?? mapped, done: true)))
        }
    }

    func addPieces() throws {
        for name in file.rooms {
            let room = allocate()
            rooms[name] = room
            // Keep the resident's label without guessing a kind from a free-text room name.
            try write(.roomAdded(.init(type: "room.added", homeId: origin, roomId: room, name: name, kind: .other)),
                      stream: .household, to: household)
        }
        let sizes = Dictionary(uniqueKeysWithValues: (file.worksheets?.sizes ?? []).map { ($0.itemId, $0) })
        var items: [UUID] = [], boxes: [UUID] = []
        for piece in book.items {
            guard let room = rooms[piece.room] else { throw SeattleFileError.reference }
            let id = allocate(piece.id)
            if var line = piece.inventoryLine {
                line.quantity = file.quantity(piece.id)
                // An explicitly loose piece named "tool box" is still a
                // loose piece in the source bid, never another carton.
                let category: ItemCategory = piece.type == .item && line.size == .carton ? .other : line.size.bands.4
                let added = ItemAdded(type: "item.added", itemId: id, label: line.label, category: category,
                    quantity: line.quantity, quantityIsEstimate: false, volume: line.importedVolume, weight: line.importedWeight,
                    dimensionRange: nil, fragile: line.fragile, disassemblyNotes: nil, homeId: origin, roomId: room)
                try write(.itemAdded(added), stream: .item, to: id, at: piece.occurredAt, heuristic: true)
                if let size = sizes[piece.id] { try addSize(size, for: id, line: line) }
                let disposition = ItemDisposition(rawValue: piece.disposition.rawValue)
                try write(.itemDispositionSet(.init(type: "item.disposition_set", itemId: id, disposition: disposition)),
                          stream: .item, to: id, at: piece.occurredAt)
                if disposition == .move { items.append(id) }
                if piece.packed {
                    try write(.moveTaskChanged(.init(type: "move.task_changed", moveId: move,
                        key: MoveBoard.packedKey(id), done: true)))
                }
            } else {
                boxes.append(id)
                try write(.boxAdded(.init(type: "box.added", boxId: id, number: piece.number, homeId: origin, roomId: room,
                    contentsSummary: piece.label, fragile: piece.fragile, captureIds: [], itemIds: [])),
                    stream: .box, to: id, at: piece.occurredAt)
                if piece.packed {
                    // The file has a current packed marker, no reliable packing timestamp.
                    try write(.boxCustodyRecorded(.init(type: "box.custody_recorded", boxId: id,
                        custodyPoint: .packed, occurredAt: context.occurredAt, who: .me)), stream: .box, to: id)
                }
            }
        }
        let stage = MoveStageChangedStage(rawValue: book.stage.rawValue)
        try write(.moveStageChanged(.init(type: "move.stage_changed", moveId: move, stage: stage,
            itemIds: stage == .pickup ? items : [], boxIds: stage == .pickup ? boxes : [])))
    }

    /// A worksheet can correct either range independently. Keep the method
    /// and confidence on each axis, and the time of this separate report.
    func addSize(_ value: SeattleSize, for id: UUID, line: InventoryLine) throws {
        var volume = line.importedVolume
        var weight = line.importedWeight
        if let a = value.lowCuFt, let b = value.highCuFt {
            volume = .init(lowCuFt: a, highCuFt: b, confidence: nil, method: "household_review")
        }
        if let a = value.lowLb, let b = value.highLb {
            weight = .init(lowLb: a, highLb: b, confidence: nil, method: "household_review")
        }
        let dimension = value.longestIn.map {
            DimensionRange(lowIn: $0, highIn: $0, confidence: nil, method: "household_review")
        }
        let update = ItemPackingSet(type: "item.packing_set", itemId: id, quantity: line.quantity,
            quantityIsEstimate: false, volume: volume, weight: weight, dimensionRange: dimension,
            fragile: line.fragile, highValue: false)
        try write(.itemPackingSet(update), stream: .item, to: id, at: value.occurredAt,
                  heuristic: value.lowCuFt == nil || value.lowLb == nil)
    }

    func addWorksheets() throws {
        guard let sheets = file.worksheets else { return }
        for row in sheets.needs {
            try write(.moveRequirementsSet(.init(type: "move.requirements_set", moveId: move,
                origin: row.origin, destination: row.destination, services: row.services)),
                to: allocate(row.id), at: row.occurredAt)
        }
        for row in sheets.scopes {
            let counts = try row.counts.map { try OfferPieceCount(itemId: local($0.itemId), quantity: $0.quantity) }
            let scope = MoveScopeRecorded(type: "move.scope_recorded", moveId: move, offerId: try local(row.offerId),
                counts: counts, quotedBoxes: row.quotedBoxes, boxBasis: .init(rawValue: row.boxBasis.rawValue),
                plannedBoxes: row.plannedBoxes, terms: row.terms)
            guard scope.consistent else { throw SeattleFileError.value }
            try write(.moveScopeRecorded(scope), to: allocate(row.id), at: row.occurredAt)
        }
        for row in sheets.measurements {
            try write(.moveMeasurementRecorded(.init(type: "move.measurement_recorded", moveId: move,
                entryId: try local(row.entryId), volumeCuFt: row.volumeCuFt, weightLb: row.weightLb)),
                to: allocate(row.id), at: row.occurredAt)
        }
        for row in sheets.reservations {
            let old = try row.supersedesId.map(local)
            try write(.moveReservationRecorded(.init(type: "move.reservation_recorded", moveId: move,
                supersedesId: old, documentId: nil, terms: row.terms)), to: allocate(row.id), at: row.occurredAt)
        }
        for row in sheets.losses {
            try write(.moveLossValueRecorded(.init(type: "move.loss_value_recorded", moveId: move,
                entryId: try local(row.entryId), declaredValue: row.declaredValue, replacementCost: row.replacementCost,
                repairEstimate: row.repairEstimate)), to: allocate(row.id), at: row.occurredAt)
        }
        for row in sheets.placements {
            try write(.moveHomeItemRecorded(.init(type: "move.home_item_recorded", moveId: move,
                itemId: try local(row.itemId), roomLabel: row.room, manufacturer: nil, model: nil, serial: nil,
                purchasedOn: nil, paid: nil, receipt: nil, warrantyEndsOn: nil, careOn: row.careOn, careNote: nil)),
                to: allocate(row.id), at: row.occurredAt)
        }
    }

    func addPlanning() throws {
        guard let plan = file.planning else { return }
        let cartons = Set(book.items.filter(\.isMovingBox).map(\.id))
        for tag in plan.stickers {
            let event = MoveTagsRecorded(type: "move.tags_recorded", moveId: move,
                subjectId: try local(tag.subjectId), subject: cartons.contains(tag.subjectId) ? .box : .item,
                expected: file.quantity(tag.subjectId), previousIds: [], codes: tag.codes)
            try write(.moveTagsRecorded(event), to: allocate(tag.id), at: tag.occurredAt)
        }
        for row in plan.costs {
            let sheet = row.sheet
            let inputs = MoveCostSheet(title: sheet.title, method: sheet.method,
                offerId: try sheet.offerId.map(local), reservationIds: try sheet.reservationIds.map(local),
                lines: sheet.lines, checked: [], aligned: false)
            let event = MoveCostPlanRecorded(type: "move.cost_plan_recorded", moveId: move, seriesId: nil,
                previousIds: [], sheet: inputs, reviewed: .unreviewedCopy)
            try write(.moveCostPlanRecorded(event), to: allocate(row.id), at: row.occurredAt)
        }
        for lead in plan.leads {
            let leadID = allocate(lead.id)
            try write(.moverLeadRecorded(.init(type: "mover.lead_recorded", moveId: move,
                leadId: nil, previousIds: [], profile: lead.profile)), to: leadID, at: lead.occurredAt)
            for id in lead.offerIds {
                try write(.moverLeadLinked(.init(type: "mover.lead_linked", moveId: move, leadId: leadID,
                    profileId: leadID, offerId: try local(id))))
            }
        }
        var last = [UUID: UUID]()
        for note in plan.contacts {
            let id = allocate(note.id)
            let lead = try local(note.leadId)
            let event = MoverLeadUpdate(type: "mover.lead_update", moveId: move, leadId: lead,
                profileId: lead, previousIds: last[lead].map { [$0] } ?? [], route: .init(rawValue: note.route.rawValue),
                kind: .init(rawValue: note.kind.rawValue), surveyOn: note.surveyOn, followUpOn: note.followUpOn,
                scopeMark: nil, included: [])
            try write(.moverLeadUpdate(event), to: id, at: note.occurredAt)
            last[lead] = id
        }
    }

    func addActivity() throws {
        let containers = Set(book.items.filter(\.isMovingBox).map(\.id))
        for row in book.journal {
            try write(.moveJournalRecorded(.init(type: "move.journal_recorded", moveId: move,
                kind: .init(rawValue: row.kind.rawValue), detail: row.detail, captureId: nil)),
                to: allocate(row.id), at: row.occurredAt)
        }
        for row in book.entries {
            try write(.moveMoneyRecorded(.init(type: "move.money_recorded", moveId: move,
                kind: .init(rawValue: row.kind.rawValue), amount: row.amount, reason: row.reason,
                offerId: try row.offerId.map(local))), to: allocate(row.id), at: row.occurredAt)
        }
        // Mirror only the final state in the older box label view. Earlier corrections
        // remain in the move ledger. A superseded receipt must not undo a missing report.
        var lastPickup = [UUID: SeattleObservation]()
        var lastDelivery = [UUID: SeattleObservation]()
        let counts = Dictionary(uniqueKeysWithValues: (file.planning?.counts ?? []).map { ($0.conditionId, $0) })
        for row in book.conditions {
            let count = counts[row.id]
            let status = count.map { $0.point == .pickup ? MoveConditionRecordedStatus.countedPickup : .countedDelivery }
                ?? MoveConditionRecordedStatus(rawValue: row.status.rawValue)
            try write(.moveConditionRecorded(.init(type: "move.condition_recorded", moveId: move,
                subjectId: try local(row.subjectId), subject: containers.contains(row.subjectId) ? .box : .item,
                status: status, captureId: nil, detail: row.detail,
                offerId: try row.offerId.map(local), tally: count?.tally)), to: allocate(row.id), at: row.occurredAt)
            if containers.contains(row.subjectId) {
                if [.loaded,.withheld].contains(row.status) { lastPickup[row.subjectId] = row }
                else { lastDelivery[row.subjectId] = row }
            }
        }
        for item in book.items where item.isMovingBox {
            let box = try local(item.id)
            for row in [lastPickup[item.id],lastDelivery[item.id]].compactMap({ $0 })
                where [.loaded,.damaged,.received].contains(row.status) {
                try write(.boxCustodyRecorded(.init(type: "box.custody_recorded", boxId: box,
                    custodyPoint: row.status == .loaded ? .loaded : .delivered, occurredAt: row.occurredAt, who: .me)),
                    stream: .box, to: box, at: row.occurredAt)
            }
        }
        // Resolve external IDs inside this import only. Edits follow review order,
        // independently of occurrence times and without generating extra scans.
        var previous = [UUID: UUID]()
        for row in file.separate {
            let pickup = try local(row.pickupId)
            let id = allocate(row.id)
            let value = MoveSeparateRecorded(type: "move.separate_recorded", moveId: move,
                subject: containers.contains(row.subjectId) ? .box : .item, subjectId: try local(row.subjectId),
                pickupId: pickup, expected: row.expected, choice: row.choice,
                previousIds: previous[pickup].map { [$0] } ?? [])
            try write(.moveSeparateRecorded(value), to: id, at: row.occurredAt)
            previous[pickup] = id
        }
        for row in file.walks {
            try write(.moveRentalRecorded(.init(type: "move.rental_recorded", moveId: move, walk: row.walk)),
                      to: allocate(row.id), at: row.occurredAt)
        }
        for row in file.shifts {
            let s = row.shift
            let log = CrewShift(part: s.part, offerId: try s.offerId.map(local),
                                marks: s.marks, retired: s.retired, bill: s.bill)
            let root = MoveShiftRecorded(type: "move.shift_recorded", moveId: move,
                                         seriesId: nil, previousIds: [], shift: log)
            try write(.moveShiftRecorded(root), to: allocate(row.id), at: row.occurredAt)
        }
        if let delivery = file.deliveryReports {
            for row in delivery.reports {
                let offer = try row.offerId.map(local)
                let report = MoveReleaseRecorded(type: "move.release_recorded", moveId: move,
                                                 offerId: offer, report: row.report)
                try write(.moveReleaseRecorded(report), to: allocate(row.id), at: row.occurredAt)
            }
            for row in delivery.contacts {
                let update = MoveReleaseContactRecorded(type: "move.release_contact_recorded", moveId: move,
                                                        reportId: try local(row.reportId), contact: row.contact)
                try write(.moveReleaseContactRecorded(update), to: allocate(row.id), at: row.occurredAt)
            }
        }
        for row in book.updates + (file.deliveryReports?.outcomes ?? []) {
            try write(.moveIssueUpdated(.init(type: "move.issue_updated", moveId: move, entryId: try local(row.entryId),
                state: .init(rawValue: row.state.rawValue), remedy: row.remedy, amount: row.amount)),
                to: allocate(row.id), at: row.occurredAt)
        }
    }
}
