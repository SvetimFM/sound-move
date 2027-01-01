import Foundation
import HomerContracts

enum HomeText {
    static func cleaned(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    static func check(_ values: [String?]) throws {
        for text in values.compactMap({ $0 }) {
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.utf8.count <= 3_000 else {
                throw MoveInputError.invalid
            }
            let normalized = text.precomposedStringWithCompatibilityMapping
            guard ClassERedaction.redactClassE(normalized) == normalized else { throw MoveInputError.access }
            guard !normalized.unicodeScalars.contains(where: {
                $0.properties.isBidiControl || $0.properties.isDefaultIgnorableCodePoint ||
                (CharacterSet.controlCharacters.contains($0) && $0 != "\n")
            }), normalized.range(of: #"\b(?:pin|password|passcode|cvv|cvc|account\s*(?:number|no\.?)|routing\s*(?:number|no\.?)|one[ -]time\s+code)\b|(?<![0-9])(?:[0-9][ -]?){13,19}(?![0-9])"#,
                                options: [.regularExpression, .caseInsensitive]) == nil else { throw HomeRecordError.credential }
        }
    }
}

public struct HomeCardFields: Sendable, Equatable {
    public var room = ""
    public var manufacturer = ""
    public var model = ""
    public var serial = ""
    public var purchased: CalendarDate?
    public var price = ""
    public var receipt = ""
    public var warranty: CalendarDate?
    public var care: CalendarDate?
    public var note = ""
    public var intervalMonths: Int?

    public init(_ card: MoveHomeItemRecorded? = nil) {
        room = card?.roomLabel ?? ""
        manufacturer = card?.manufacturer ?? ""
        model = card?.model ?? ""
        serial = card?.serial ?? ""
        purchased = card?.purchasedOn
        price = MoveMoney.input(card?.paid)
        receipt = card?.receipt ?? ""
        warranty = card?.warrantyEndsOn
        care = card?.careOn
        note = card?.careNote ?? ""
        intervalMonths = card?.intervalMonths
    }

    var hasDetails: Bool {
        [room, manufacturer, model, serial, price, receipt, note].contains { HomeText.cleaned($0) != nil } ||
            purchased != nil || warranty != nil || care != nil || intervalMonths != nil
    }

    func proposed(move: UUID, item: UUID) throws -> MoveHomeItemRecorded {
        try .init(type: "move.home_item_recorded", moveId: move, itemId: item,
            roomLabel: HomeText.cleaned(room), manufacturer: HomeText.cleaned(manufacturer), model: HomeText.cleaned(model),
            serial: HomeText.cleaned(serial), purchasedOn: purchased, paid: MoveMoney.parse(price), receipt: HomeText.cleaned(receipt),
            warrantyEndsOn: warranty, careOn: care, careNote: HomeText.cleaned(note), seriesId: nil, previousIds: nil,
            intervalMonths: intervalMonths)
    }
}

public struct HomeCardEdit: Sendable, Identifiable {
    public var id: UUID { snapshot.id }
    public let snapshot: HomeSnapshot
    public var fields: HomeCardFields
    public private(set) var basedOn: UUID?
    public var reviewedConflicts = false

    public init(_ snapshot: HomeSnapshot) {
        self.snapshot = snapshot
        fields = .init(snapshot.history.current?.value)
        basedOn = snapshot.history.current?.id
    }

    public mutating func useVersion(_ id: UUID) {
        guard let version = snapshot.history.versions.first(where: { $0.id == id }) else { return }
        basedOn = id
        fields = .init(version.value)
        reviewedConflicts = false
    }

    func entry(on board: MoveBoard, context: CommandContext) throws -> EventEnvelope {
        try snapshot.validate(on: board)
        if snapshot.history.conflict && (basedOn == nil || !reviewedConflicts) { throw HomeRecordError.competing }
        let record = try fields.proposed(move: snapshot.moveID, item: snapshot.id)
        let card = try board.reviewedCard(record, resolving: reviewedConflicts)
        return try board.privateEntry(.moveHomeItemRecorded(card), context: context)
    }
}

extension MoveBoard {
    func reviewedCard(_ v: MoveHomeItemRecorded, resolving: Bool = false,
                      service: Bool = false) throws -> MoveHomeItemRecorded {
        guard v.moveId == move.id, v.type == "move.home_item_recorded",
              let snapshot = homeSnapshot(v.itemId), snapshot.atHome else { throw MoveInputError.reference }
        guard !snapshot.history.incomplete else { throw HomeRecordError.incomplete }
        guard resolving || !snapshot.history.conflict else { throw HomeRecordError.competing }
        let texts = [v.roomLabel, v.manufacturer, v.model, v.serial, v.receipt, v.careNote]
        guard service || texts.contains(where: { $0 != nil }) || v.purchasedOn != nil || v.paid != nil ||
            v.warrantyEndsOn != nil || v.careOn != nil else { throw MoveInputError.required }
        try HomeText.check(texts)
        if let price = v.paid, !MoveMoney.isValid(price) { throw MoveInputError.price }
        if let period = v.intervalMonths {
            guard v.careOn != nil && (1...120).contains(period) else { throw HomeRecordError.interval }
        }
        for day in [v.purchasedOn, v.warrantyEndsOn, v.careOn].compactMap({ $0 }) {
            guard CalendarDateMath.isReal(day) else { throw HomeRecordError.invalidDate }
        }
        if let purchase = v.purchasedOn {
            if let end = v.warrantyEndsOn, CalendarDateMath.daysBetween(purchase, end) < 0 { throw MoveInputError.dates }
            if let first = v.careOn, CalendarDateMath.daysBetween(purchase, first) < 0 { throw MoveInputError.dates }
            if snapshot.history.jobs.compactMap(\.current?.value.performedOn).contains(where: {
                CalendarDateMath.daysBetween(purchase, $0) < 0
            }) { throw HomeRecordError.purchase }
        }
        let row = MoveHomeItemRecorded(type: v.type, moveId: move.id, itemId: v.itemId, roomLabel: v.roomLabel,
            manufacturer: v.manufacturer, model: v.model, serial: v.serial, purchasedOn: v.purchasedOn,
            paid: v.paid, receipt: v.receipt, warrantyEndsOn: v.warrantyEndsOn, careOn: v.careOn, careNote: v.careNote,
            seriesId: snapshot.history.root, previousIds: snapshot.history.versions.map(\.id), intervalMonths: v.intervalMonths)
        guard (try? row.validate()) != nil else { throw MoveInputError.invalid }
        return row
    }

    func privateEntry(_ event: HomerEvent, id: UUID? = nil, context: CommandContext) throws -> EventEnvelope {
        let (actor, sources) = EventEnvelopeBuilder.userActionProvenance(context: context)
        return try EventEnvelopeBuilder.makeEnvelope(index: 1, householdId: move.householdId, streamType: .moveEntry,
            streamId: id ?? DeterministicID.derive(from: context.commandId, index: 0), event: event,
            actor: actor, provenance: sources, proposalId: nil, context: context)
    }

    func eraseHomeHistory(_ snapshot: HomeSnapshot, jobID: UUID? = nil, context: CommandContext) throws -> [EventEnvelope] {
        try snapshot.validate(on: self, removing: true)
        var targets = snapshot.history.allIDs
        if let jobID {
            guard let job = snapshot.history.jobs.first(where: { $0.id == jobID }) else { throw HomeRecordError.job }
            targets = Set(job.records.map(\.id))
        } else {
            for row in entries {
                guard case .moveTaskChanged(let v) = row.event, v.homeReminder,
                      let parent = row.privacyParent else { continue }
                if parent.id == snapshot.item.id || targets.contains(parent.id) { targets.insert(row.streamId) }
            }
        }
        guard !targets.isEmpty else { throw MoveInputError.reference }
        // Process revisions first to avoid issuing two tombstones for an
        // already observed child. Late arrivals still hit the parent rule.
        return try entries.reversed().filter { targets.contains($0.streamId) }.enumerated().map { i, event in
            try privateEntry(.subjectDeleted(.init(type: "subject.deleted", subjectType: .moveEntry,
                subjectId: event.streamId)), id: event.streamId, context: context.part(i + 1))
        }
    }
}

extension MoveTaskChanged {
    var homeReminder: Bool { key.hasPrefix("care-") || key.hasPrefix("warranty-") }

    var homeOwner: (type: StreamType, id: UUID)? {
        guard homeReminder else { return nil }
        let suffix = key.dropFirst(key.hasPrefix("care-") ? 5 : 9)
        let card = suffix.hasPrefix("card-")
        let tail = suffix.dropFirst(card ? 5 : 0)
        guard tail.count == 47, tail.dropFirst(36).first == "-", let id = UUID(uuidString: String(tail.prefix(36))) else { return nil }
        return (card ? .moveEntry : .item, id)
    }
}
