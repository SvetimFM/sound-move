import Foundation
import HomerContracts

/// USD input is exact. Only allow commas in thousands groups; never round or infer cents.
public enum MoveMoney {
    public static let upperBound = 999_999_999
    public static func isValid(_ value: Money) -> Bool {
        value.currency == "USD" && (0...upperBound).contains(value.amountCents)
    }
    public static func parse(_ input: String) throws -> Money? {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if value.hasPrefix("$") { value.removeFirst() }
        guard value.range(of: #"^(?:[0-9]{1,7}|[0-9]{1,3}(?:,[0-9]{3}){1,2})(?:\.[0-9]{1,2})?$"#, options: .regularExpression) != nil else {
            throw MoveInputError.price
        }
        let digits = value.replacingOccurrences(of: ",", with: "").split(separator: ".")
        guard let dollars = Int(digits[0]) else { throw MoveInputError.price }
        let cents = digits.count == 2 ? (Int(digits[1]) ?? 0) * (digits[1].count == 1 ? 10 : 1) : 0
        let money = Money(amountCents: dollars * 100 + cents, currency: "USD")
        guard isValid(money) else { throw MoveInputError.price }
        return money
    }
    public static func input(_ money: Money?) -> String {
        guard let money, isValid(money) else { return "" }
        return "\(money.amountCents / 100)." + String(format: "%02d", money.amountCents % 100)
    }
    public static func display(_ value: Money?) -> String {
        guard let value else { return "Not stated" }
        return (Decimal(value.amountCents) / 100).formatted(.currency(code: value.currency).locale(Locale(identifier: "en_US")))
    }
    public static func usd(_ cents: Int) -> String { display(.init(amountCents: cents, currency: "USD")) }
}

public enum MoveInputError: LocalizedError, Equatable {
    case price, dates, required, access, reference, invalid, noAmount, registration, resolution, businessOnly
    public var errorDescription: String? {
        switch self {
        case .price: "Enter a USD amount up to $9,999,999.99 with at most two decimal places."
        case .dates: "Check the date order. A window must end on or after it starts, and delivery cannot end before pickup begins."
        case .required: "Fill in the required fields."
        case .access: "Remove door, alarm and access codes before saving."
        case .reference: "This record has changed or is no longer available. Close and reopen it."
        case .invalid: "Check the field lengths and values before saving."
        case .noAmount: "Enter an amount greater than zero."
        case .resolution: "To close earlier concerns, match the offer and official record, confirm authority and both phones, then confirm the offer and payee with the independent office. Otherwise save without closing them."
        case .businessOnly: "Keep only business names and registrations in those fields. Remove phone numbers, links, email and street addresses."
        case .registration: "Record the official name and number you checked. For a mismatch, choose Discrepancy."
        }
    }
}

public enum PaymentLink: Sendable {
    case current
    case specified(UUID?)
}

public enum MoveAction: Sendable {
    case plan(MovePlanSelectedMethod, MovePlanSelectedPacking, MovePlanSelectedPriority, offer: UUID?)
    case offer(MoveTerms, kind: MoveOfferRecordedKind, baseline: UUID?, document: UUID?, anchors: [OfferAnchor] = [])
    case check(UUID, MoverCheckRecordedResult, name: String?, number: String?, subject: MoverCheckRecordedSubject = .company,
               inquiry: CompanyInquiry? = nil, snapshot: InquirySnapshot? = nil, resolve: Bool = false,
               carrierPaper: String? = nil)
    case prospect(ProspectCommand)
    case chooseMethod(MethodChoice)
    case chooseReference(OfferChoice)
    case crew(CrewCommand)
    case saveCost(CostDraft)
    case eraseCost(CostOption)
    case requirements(RequirementsDraft)
    case scope(OfferScopeDraft)
    case stage(MoveStageChangedStage)
    case task(String, done: Bool)
    case bagReady(OvernightSave)
    case mailReview(MailSave)
    case book(MoveBookingRecordedKind, String, CalendarDate, CalendarDate, replaces: UUID? = nil,
              source: DateChangeSource? = nil)
    case utilityDay(UtilityStop, CalendarDate)
    case chooseBooking(BookingAlternatives, keeping: UUID)
    case money(MoveMoneyRecordedKind, Money, reason: String, link: PaymentLink = .current, message: ExtraDecision? = nil)
    case stickers(StickerReview)
    case separate(SeparateReview)
    case condition(UUID, MoveConditionRecordedSubject, MoveConditionRecordedStatus, detail: String?, capture: UUID?, tally: PieceTally? = nil)
    case journal(MoveJournalRecordedKind, String, capture: UUID?)
    case release(ReleaseReport, offerID: UUID? = nil)
    case releaseContact(ReleaseRevision, ReleaseContact)
    case removeRelease(ReleaseRevision, followupID: UUID? = nil)
    case issue(UUID, MoveIssueUpdatedState, remedy: String?, amount: Money?)
    case lossValues(UUID, declared: Money?, replacement: Money?, repair: Money?)
    case measurement(UUID, ShipmentReading, message: ExtraDecision? = nil)
    case homeItem(MoveHomeItemRecorded)
    case reservation(ReservationTerms, supersedes: UUID?, document: UUID?, anchors: [ReservationAnchor] = [])
    case delete(UUID)
}

extension MoveBoard {
    /// Commands start a fresh stream even for a correction, so deleting a note cannot destroy
    /// any of the rest of the move. Never put human prose in a tombstone.
    public func record(_ action: MoveAction, context: CommandContext) throws -> EventEnvelope {
        let moveId = move.id
        let event: HomerEvent
        var sources: [Provenance] = []
        var entryId = DeterministicID.derive(from: context.commandId, index: 0)
        func checkText(_ text: String?) throws {
            guard let text else { return }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw MoveInputError.required }
            let normalized = text.precomposedStringWithCompatibilityMapping
            guard ClassERedaction.redactClassE(normalized) == normalized,
                  !text.unicodeScalars.contains(where: { (0x202a...0x202e).contains($0.value) || (0x2066...0x2069).contains($0.value) })
            else { throw MoveInputError.access }
        }
        func checkAmount(_ value: Money?) throws {
            if let value, !MoveMoney.isValid(value) { throw MoveInputError.price }
        }
        func checkCapture(_ id: UUID?) throws {
            if let id, !captures.contains(where: { $0.id == id && $0.mediaType != .roomplanSummary }) { throw MoveInputError.reference }
        }
        switch action {
        case .chooseReference(let choice):
            event = .movePlanSelected(try choice.payload(on: self, now: context.occurredAt))
        case .chooseMethod(let choice):
            event = .movePlanSelected(try choice.payload(on: self, now: context.occurredAt))
        case let .plan(method, packing, priority, offer):
            guard MovePlanSelectedMethod.allKnown.contains(method), MovePlanSelectedPacking.allKnown.contains(packing),
                  MovePlanSelectedPriority.allKnown.contains(priority),
                  methodAnswers.limits(for: method).blocks.isEmpty else { throw MethodError.blocked }
            if let offer, !offers.contains(where: { $0.id == offer && $0.value.kind != .proposed }) { throw MoveInputError.reference }
            event = .movePlanSelected(.init(type: "move.plan_selected", moveId: moveId, method: method, packing: packing,
                                           priority: priority, offerId: method == .professional ? offer : nil,
                                           preferences: plan?.preferences))
        case let .offer(terms, kind, baseline, document, anchors):
            if let baseline, !offers.contains(where: { $0.id == baseline }) { throw MoveInputError.reference }
            if let document, !documents.contains(where: { $0.id == document }) { throw MoveInputError.reference }
            for text in [terms.vendor, terms.carrier, terms.identifier, terms.terms] { try checkText(text) }
            guard MoveTextPrivacy.publicField(terms.vendor), MoveTextPrivacy.publicField(terms.carrier),
                  MoveTextPrivacy.publicField(terms.identifier, registration: true) else { throw MoveInputError.businessOnly }
            guard anchors.count <= OfferField.allCases.count, Set(anchors.map(\.field)).count == anchors.count else {
                throw MoveInputError.invalid
            }
            guard kind != .agreed || !anchors.contains(where: { $0.message != nil }) else { throw MoveInputError.invalid }
            for anchor in anchors {
                if let document {
                    guard let page = anchor.page, let doc = documents.first(where: { $0.id == document }),
                          (1...max(doc.pageCount, 1)).contains(page) else { throw MoveInputError.reference }
                } else if anchor.page != nil { throw MoveInputError.reference }
                guard (1...800_001).contains(anchor.line), anchor.message == nil || (anchor.page == nil && anchor.line <= 500)
                else { throw MoveInputError.reference }
                let origin = anchor.message.map { $0.title + " · " } ?? ""
                let locator = SourceLocator(page: anchor.page, section: origin + "\(anchor.field.rawValue) · line \(anchor.line)",
                                            quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)
                let ref = SourceRef(kind: document == nil ? .userInput : .document,
                                    id: (document ?? context.commandId).uuidString, locator: locator)
                sources.append(.init(source: ref, extractor: .init(kind: .rule, task: "labeled_offer", taskVersion: document == nil ? "1" : "2",
                                                                  model: nil, promptVersion: nil, runId: nil),
                                     confidence: nil))
            }
            if let document, sources.isEmpty {
                // A human explicitly linked the source, with no verified line mapping.
                sources.append(.init(source: .init(kind: .document, id: document.uuidString, locator: nil),
                                     extractor: .init(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                                     confidence: nil))
            }
            try checkAmount(terms.total)
            try checkAmount(terms.deposit)
            for w in [terms.pickup, terms.delivery].compactMap({ $0 }) where CalendarDateMath.daysBetween(w.earliestOn, w.latestOn) < 0 {
                throw MoveInputError.dates
            }
            if let first = terms.pickup?.earliestOn, let last = terms.delivery?.latestOn, CalendarDateMath.daysBetween(first, last) < 0 {
                throw MoveInputError.dates
            }
            event = .moveOfferRecorded(.init(type: "move.offer_recorded", moveId: moveId, kind: kind, baselineId: baseline,
                                             documentId: document, terms: terms))
        case let .check(id, result, name, number, subject, inquiry, snapshot, resolve, carrierPaper):
            guard let offer = offers.first(where: { $0.id == id }) else { throw MoveInputError.reference }
            guard subject != .carrier || offer.value.terms.carrier != nil else { throw MoveInputError.reference }
            if let snapshot, snapshot != InquirySnapshot(board: self, id: id, subject: subject) {
                throw MoveInputError.reference
            }
            try checkText(name)
            try checkText(number)
            guard MoveTextPrivacy.publicField(name), MoveTextPrivacy.publicField(number, registration: true)
            else { throw MoveInputError.businessOnly }
            let terms = offer.value.terms
            let comparison = RegistrationComparison(terms, subject: subject, route: route, name: name,
                                                    number: number, carrierPaper: carrierPaper)
            let conflicts = inquiry?.concerns(role: terms.role(of: subject)).isEmpty == false ||
                comparison.carrierNumberMatched == false
            if conflicts && result != .discrepancy { throw MoveInputError.registration }
            if result == .matched && comparison.issue != nil { throw MoveInputError.registration }
            var resolved: [UUID]?
            if resolve {
                guard let ids = snapshot?.previous?.open, (1...3000).contains(ids.count),
                      OfferChecks.complete(offer.value.terms, subject: subject, route: route, inquiry: inquiry,
                                           result: result, name: name, number: number,
                                           carrierNumberMatched: comparison.carrierNumberMatched) else { throw MoveInputError.resolution }
                resolved = ids
            }
            event = .moverCheckRecorded(.init(type: "mover.check_recorded", moveId: moveId, offerId: id, source: route.source,
                                              result: result, registeredName: name, registration: number, subject: subject, inquiry: inquiry,
                                              resolvedCheckIds: resolved, carrierNumberMatched: comparison.carrierNumberMatched))
        case .prospect(let command):
            switch command {
            case .record(let review):
                event = .moverLeadRecorded(try review.reviewed(self, context: context, sources: &sources))
            case .check(let review):
                event = .moverLeadChecked(try review.reviewed(self, context: context, sources: &sources))
            case .update(let review):
                event = .moverLeadUpdate(try review.reviewed(self))
            case .link(let snapshot, let id):
                event = .moverLeadLinked(try association(snapshot, offerID: id))
            case .erase(let snapshot):
                guard snapshot.matches(self) else { throw ProspectError.erased }
                entryId = snapshot.id
                event = .subjectDeleted(.init(type: "subject.deleted", subjectType: .moveEntry, subjectId: entryId))
            }
        case .crew(let command):
            event = try command.record(in: self, id: &entryId)
        case .saveCost(let draft):
            event = .moveCostPlanRecorded(try draft.payload(self))
        case .eraseCost(let snapshot):
            try snapshot.requireCurrent(self)
            entryId = snapshot.id
            event = .subjectDeleted(.init(type: "subject.deleted", subjectType: .moveEntry, subjectId: entryId))
        case .requirements(let draft): event = .moveRequirementsSet(try draft.reviewed(self))
        case .scope(let draft): event = .moveScopeRecorded(try draft.reviewed(self))
        case .stage(let stage):
            event = .moveStageChanged(.init(type: "move.stage_changed", moveId: moveId, stage: stage,
                                            itemIds: stage == .pickup ? moving.map(\.id) : [],
                                            boxIds: stage == .pickup ? boxes.map(\.id) : []))
        case .mailReview(let review):
            event = .moveMailReviewed(try review.payload(in: self))
        case .task(let key, let done) where MailReminder.recognizes(key):
            event = .moveMailReviewed(try MailReminder(self).toggled(key, done: done, stage: stage))
        case .bagReady(let review):
            event = .moveTaskChanged(try review.payload(in: self))
        case let .task(key, done):
            try checkText(key)
            if OvernightReminder.recognizes(key) {
                let bag = OvernightReminder(self)
                guard stage != .closed, key == bag.completion, done != bag.done else { throw OvernightError.stale }
            }
            if key.hasPrefix("booking-"), let id = UUID(uuidString: String(key.dropFirst("booking-".count))),
               entries.contains(where: { entry in
                   guard entry.streamId == id, case .moveBookingRecorded(let value) = entry.event else { return false }
                   return value.kind.utilityHome != nil
               }) { throw MoveInputError.reference }
            if key.hasPrefix("services-") {
                guard schedule(today: .civil(context.occurredAt)).contains(where: {
                    $0.utility?.disputed == false && $0.completionKey == key
                }) else { throw MoveInputError.reference }
            }
            if key.hasPrefix("street-") || StreetStop.legacy(key) {
                guard schedule(today: .civil(context.occurredAt)).contains(where: {
                    $0.street != nil && $0.completionKey == key
                }) else { throw MoveInputError.reference }
            }
            if key.hasPrefix("plan-"), !schedule(today: .civil(context.occurredAt)).contains(where: { $0.id == key }) {
                throw MethodError.stale
            }
            if key.hasPrefix("care-") || key.hasPrefix("warranty-") {
                guard schedule(today: .civil(context.occurredAt)).contains(where: { $0.id == key }) else {
                    throw HomeRecordError.stale
                }
            }
            event = .moveTaskChanged(.init(type: "move.task_changed", moveId: moveId, key: key, done: done))
        case let .chooseBooking(group, keeping):
            event = .moveBookingChosen(try group.decision(on: self, keeping: keeping))
        case let .utilityDay(stop, day):
            event = .moveBookingRecorded(try stop.booking(on: self, day: day))
        case let .book(kind, label, start, end, requested, source):
            guard kind.utilityHome == nil else { throw MoveInputError.invalid }
            let main = kind == .pickup || kind == .delivery
            if competingDates.contains(where: { $0.kind == kind && (main || requested.map($0.ids.contains) == true) }) {
                throw DateChangeError.conflict
            }
            let replaces = requested ?? (main ? bookings.last(where: { $0.value.kind == kind })?.id : nil)
            if let source {
                sources.append(try source.provenance(on: self, kind: kind, start: start, end: end, context: context))
            }
            if let replaces, !bookings.contains(where: { $0.id == replaces && $0.value.kind == kind }) { throw MoveInputError.reference }
            try checkText(label)
            guard CalendarDateMath.daysBetween(start, end) >= 0 else { throw MoveInputError.dates }
            event = .moveBookingRecorded(.init(type: "move.booking_recorded", moveId: moveId, kind: kind,
                                               label: label, startOn: start, endOn: end, supersedesId: replaces))
        case let .money(kind, amount, reason, link, message):
            try checkText(reason)
            try checkAmount(amount)
            guard amount.amountCents > 0 else { throw MoveInputError.noAmount }
            let offerID: UUID?
            switch link {
            case .current: offerID = selected?.id
            case .specified(let id):
                if let id, !offers.contains(where: { $0.id == id && $0.value.kind != .proposed }) { throw MoveInputError.reference }
                offerID = id
            }
            if let message {
                guard kind == .extraRequested else { throw MoveInputError.invalid }
                try message.validate(self, amount: amount, offerID: offerID)
                sources.append(contentsOf: message.sources(forSize: false, context: context))
            }
            event = .moveMoneyRecorded(.init(type: "move.money_recorded", moveId: moveId, kind: kind,
                                              amount: amount, reason: reason, offerId: kind == .expense ? nil : offerID))
        case .stickers(let review):
            event = .moveTagsRecorded(try review.payload(in: self))
        case .separate(let review):
            event = .moveSeparateRecorded(try review.payload(in: self))
        case let .condition(subjectId, subject, status, detail, capture, tally):
            let item = subject == .item ? items.first { $0.id == subjectId } : nil
            let carton = subject == .box ? boxes.first { $0.id == subjectId } : nil
            guard item != nil || carton != nil else { throw MoveInputError.reference }
            guard MoveConditionRecordedStatus.allKnown.contains(status) else { throw MoveInputError.invalid }
            let key = LoadLine.Key(subject: subject, id: subjectId)
            if heldAtPickup.contains(key) || status == .withheld {
                guard let line = Reconciliation(self).lines.first(where: { $0.key == key }),
                      !line.reviewSeparate,
                      status != .withheld || (line.deliveryNote == nil && line.scanAt == nil && !line.unloadingAfterPickup)
                else { throw SeparateError.review }
            }
            try checkText(detail)
            try checkCapture(capture)
            if status == .beforeLoading {
                guard detail != nil || capture != nil else { throw CountError.note }
                guard let line = Reconciliation(self).lines.first(where: { $0.id == subjectId && $0.subject == subject }),
                      line.canRecordBefore, !stage.isArrival, stage != .transit else { throw CountError.stale }
            }
            if let capture {
                guard let moment = ConditionMoment(status), let room = item?.roomId ?? carton?.roomId,
                      ConditionPhotoIndex(self).matches(capture, moment: moment, id: subjectId, subject: subject, room: room)
                else { throw MoveInputError.reference }
            }
            var state = status
            var count = tally
            if let tally {
                guard status == .countedPickup || status == .countedDelivery,
                      let item, item.quantity == tally.expected else { throw CountError.subject }
                try tally.check(delivery: status == .countedDelivery)
            } else if let quantity = item?.quantity, quantity > 1,
                      [.loaded, .received, .missing, .damaged, .unchecked].contains(status) {
                // A full-line command, e.g. explicitly checking every piece when opening
                // a carton, records the exact size reviewed. Later edits force a recount.
                state = status == .loaded ? .countedPickup : .countedDelivery
                count = PieceTally(expected: quantity,
                                   present: [.loaded, .received, .damaged].contains(status) ? quantity : 0,
                                   damaged: status == .damaged ? quantity : 0, missing: status == .missing ? quantity : 0)
            }
            let observation = MoveConditionRecorded(type: "move.condition_recorded", moveId: moveId, subjectId: subjectId,
                                                     subject: subject, status: state, captureId: capture, detail: detail,
                                                     offerId: selected?.id, tally: count)
            guard observation.consistentCount else { throw CountError.subject }
            event = .moveConditionRecorded(observation)
        case let .journal(kind, detail, capture):
            try checkText(detail)
            try checkCapture(capture)
            event = .moveJournalRecorded(.init(type: "move.journal_recorded", moveId: moveId, kind: kind, detail: detail, captureId: capture))
        case .release(let report, let version):
            try report.checkRelease()
            if let version {
                guard offers.contains(where: { $0.id == version && [.estimate, .agreed].contains($0.value.kind) })
                else { throw MoveInputError.reference }
            }
            event = .moveReleaseRecorded(.init(type: "move.release_recorded", moveId: moveId, offerId: version, report: report))
        case .releaseContact(let revision, let contact):
            guard let root = releases.first(where: { $0.id == revision.reportID }),
                  revision == ReleaseRevision(root, in: self) else { throw ReleaseProblem.stale }
            try contact.checkRelease()
            event = .moveReleaseContactRecorded(.init(type: "move.release_contact_recorded", moveId: moveId,
                                                       reportId: root.id, contact: contact))
        case .removeRelease(let revision, let child):
            guard let root = releases.first(where: { $0.id == revision.reportID }),
                  revision == ReleaseRevision(root, in: self) else { throw ReleaseProblem.stale }
            if let child {
                guard followups(for: root.id).contains(where: { $0.id == child }) else { throw ReleaseProblem.stale }
            }
            // The store removes dependents transactionally, including late sync.
            return try record(.delete(child ?? root.id), context: context)
        case let .issue(id, state, remedy, amount):
            guard incidents.contains(where: { $0.id == id }) else { throw MoveInputError.reference }
            try checkText(remedy)
            try checkAmount(amount)
            event = .moveIssueUpdated(.init(type: "move.issue_updated", moveId: moveId, entryId: id, state: state, remedy: remedy, amount: amount))
        case let .lossValues(id, declared, replacement, repair):
            guard case .condition? = incidents.first(where: { $0.id == id }) else { throw MoveInputError.reference }
            let amounts = [declared, replacement, repair].compactMap { $0 }
            guard !amounts.isEmpty else { throw MoveInputError.required }
            for amount in amounts { try checkAmount(amount) }
            event = .moveLossValueRecorded(.init(type: "move.loss_value_recorded", moveId: moveId,
                entryId: id, declaredValue: declared, replacementCost: replacement, repairEstimate: repair))
        case .measurement(let id, let value, let message):
            if let message {
                guard message.moveID == move.id, message.householdID == move.householdId,
                      message.measurement == value, charges.contains(where: {
                        $0.id == id && $0.value.kind == .extraRequested && $0.value.amount == message.amount &&
                        $0.value.offerId == message.offerID
                      }) else { throw MoveInputError.reference }
                sources.append(contentsOf: message.sources(forSize: true, context: context))
            }
            guard offers.contains(where: { $0.id == id }) || charges.contains(where: { $0.id == id && $0.value.kind == .extraRequested })
            else { throw MoveInputError.reference }
            event = .moveMeasurementRecorded(.init(type: "move.measurement_recorded", moveId: moveId,
                                                    entryId: id, volumeCuFt: value.volume, weightLb: value.weight))
        case .homeItem(let value):
            event = .moveHomeItemRecorded(try reviewedCard(value))
        case .reservation(let t, let prior, let doc, let anchors):
            if let prior, !reservations.contains(where: { $0.id == prior }) { throw MoveInputError.reference }
            if let doc, !documents.contains(where: { $0.id == doc }) { throw MoveInputError.reference }
            for text in [t.vendor, t.equipment, t.coverage, t.fromCity, t.toCity] { try checkText(text) }
            guard MoveTextPrivacy.publicField(t.vendor) else { throw MoveInputError.businessOnly }
            for city in [t.fromCity, t.toCity].compactMap({ $0 }) {
                guard try ReservationInput.city(city) == city else { throw ReservationInputError.city }
            }
            guard anchors.count <= ReservationField.allCases.count, Set(anchors.map(\.field)).count == anchors.count,
                  t.hours?.isFinite != false else { throw MoveInputError.invalid }
            for anchor in anchors {
                if let doc {
                    guard let page = anchor.page, let pdf = documents.first(where: { $0.id == doc }),
                          (1...max(pdf.pageCount, 1)).contains(page) else { throw MoveInputError.reference }
                } else if anchor.page != nil { throw MoveInputError.reference }
                guard (1...800_001).contains(anchor.line), anchor.message == nil || (anchor.page == nil && anchor.line <= 500)
                else { throw MoveInputError.reference }
                let origin = anchor.message.map { $0.title + " · " } ?? ""
                let locator = SourceLocator(page: anchor.page, section: origin + "\(anchor.field.rawValue) · line \(anchor.line)",
                                            quote: nil, charStart: nil, charEnd: nil, frameMs: nil, boundingBox: nil)
                let source = SourceRef(kind: doc == nil ? .userInput : .document, id: (doc ?? context.commandId).uuidString, locator: locator)
                let extractor: Extractor
                if let model = anchor.model {
                    guard doc != nil else { throw MoveInputError.reference }
                    extractor = .init(kind: .model, task: "extract_rental_reservation", taskVersion: model.version,
                                      model: model.model, promptVersion: nil, runId: model.runID)
                } else {
                    extractor = .init(kind: .rule, task: "labeled_reservation", taskVersion: doc == nil ? "1" : "2",
                                      model: nil, promptVersion: nil, runId: nil)
                }
                sources.append(.init(source: source, extractor: extractor, confidence: nil))
            }
            if let doc, anchors.isEmpty {
                sources.append(.init(source: .init(kind: .document, id: doc.uuidString, locator: nil),
                    extractor: .init(kind: .human, task: nil, taskVersion: nil, model: nil, promptVersion: nil, runId: nil),
                    confidence: nil))
            }
            try checkAmount(t.total)
            for w in [t.startWindow, t.endWindow].compactMap({ $0 }) {
                guard CalendarDateMath.daysBetween(w.earliestOn, w.latestOn) >= 0 else { throw MoveInputError.dates }
            }
            if let a = t.startWindow?.earliestOn, let z = t.endWindow?.latestOn, CalendarDateMath.daysBetween(a, z) < 0 {
                throw MoveInputError.dates
            }
            event = .moveReservationRecorded(.init(type: "move.reservation_recorded", moveId: moveId,
                supersedesId: prior, documentId: doc, terms: t))
        case .delete(let id):
            guard let target = entries.first(where: { $0.streamId == id }) else { throw MoveInputError.reference }
            if case .moveSeparateRecorded = target.event { throw SeparateError.review }
            guard ownerOfPrivateEntry(id) == nil else { throw HomeRecordError.review }
            guard target.crewOwner == nil else { throw CrewError.stale }
            guard target.costOwner == nil else { throw CostError.current }
            if target.leadKey != nil {
                guard case .moverLeadLinked = target.event else { throw ProspectError.erased }
            }
            entryId = id
            event = .subjectDeleted(.init(type: "subject.deleted", subjectType: .moveEntry, subjectId: id))
        }
        let (actor, provenance) = EventEnvelopeBuilder.userActionProvenance(context: context)
        do {
            return try EventEnvelopeBuilder.makeEnvelope(index: 1, householdId: move.householdId, streamType: .moveEntry,
                streamId: entryId, event: event, actor: actor, provenance: provenance + sources, proposalId: nil, context: context)
        } catch { throw MoveInputError.invalid }
    }
}
