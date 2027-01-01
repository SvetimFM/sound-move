import Foundation
import HomerContracts

public enum CareUpdate: Sendable, Equatable {
    case unchanged
    case complete
    case repeatInterval
    case newPlan(day: CalendarDate, months: Int?)
}

public struct ServiceFields: Sendable, Equatable {
    public var kind: MoveHomeServiceRecordedKind
    public var performed: CalendarDate
    public var provider: String
    public var paid: String
    public var receipt: String
    public var note: String

    init(_ job: ServiceRecord?, today: CalendarDate) {
        kind = job?.value.kind ?? .maintenance
        performed = job?.value.performedOn ?? today
        provider = job?.value.provider ?? ""
        paid = MoveMoney.input(job?.value.paid)
        receipt = job?.value.receipt ?? ""
        note = job?.value.note ?? ""
    }
}

/// Work already done and the next planned visit are two separate facts.
/// A late repair can be recorded without moving a different reminder.
public struct HomeWork: Sendable, Identifiable {
    public let id = UUID()
    public let snapshot: HomeSnapshot
    public let job: HomeJob?
    public var fields: ServiceFields
    public var care: CareUpdate = .unchanged
    public var confirmed = false
    public private(set) var basedOn: UUID?

    public init(_ snapshot: HomeSnapshot, correcting: HomeJob? = nil, today: CalendarDate) {
        self.snapshot = snapshot
        job = correcting
        basedOn = correcting?.current?.id
        fields = .init(correcting?.current, today: today)
    }

    public mutating func keep(_ id: UUID) {
        guard let source = job?.versions.first(where: { $0.id == id }) else { return }
        basedOn = source.id
        fields = .init(source, today: source.value.performedOn)
        confirmed = false
    }

    public var reminder: CalendarDate? { snapshot.history.current?.value.careOn }
    public var interval: Int? { snapshot.history.current?.value.intervalMonths }
    public var suggested: CalendarDate? {
        guard let interval else { return nil }
        return try? CalendarDateMath.addingMonths(interval, to: fields.performed)
    }

    public func nextVisit() throws -> (CalendarDate?, Int?) {
        guard job == nil || care == .unchanged else { throw HomeRecordError.job }
        switch care {
        case .unchanged: return (reminder, interval)
        case .complete:
            guard reminder != nil else { throw HomeRecordError.reminder }
            return (nil, nil)
        case .repeatInterval:
            guard let interval, reminder != nil, let next = suggested else { throw HomeRecordError.interval }
            return (next, interval)
        case .newPlan(let day, let months):
            guard CalendarDateMath.isReal(day), CalendarDateMath.daysBetween(fields.performed, day) > 0 else {
                throw HomeRecordError.reminder
            }
            if let months, !(1...120).contains(months) { throw HomeRecordError.interval }
            return (day, months)
        }
    }

    func entries(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        try snapshot.validate(on: board)
        guard confirmed else { throw HomeRecordError.review }
        let history = snapshot.history
        guard !history.conflict else { throw HomeRecordError.competing }
        if let job {
            guard history.jobs.contains(job), !job.incomplete, let basedOn,
                  job.versions.contains(where: { $0.id == basedOn }) else { throw HomeRecordError.job }
        }
        let performed = fields.performed
        guard CalendarDateMath.isReal(performed) else { throw HomeRecordError.invalidDate }
        guard CalendarDateMath.daysBetween(performed, .civil(context.occurredAt)) >= 0 else { throw HomeRecordError.future }
        if let start = history.current?.value.purchasedOn, CalendarDateMath.daysBetween(start, performed) < 0 {
            throw HomeRecordError.purchase
        }
        let (next, period) = try nextVisit()
        let money = try MoveMoney.parse(fields.paid)
        let provider = HomeText.cleaned(fields.provider)
        let receipt = HomeText.cleaned(fields.receipt)
        let note = HomeText.cleaned(fields.note)
        try HomeText.check([provider, receipt, note])
        if let provider {
            var business = BusinessFields()
            business.name = provider
            _ = try business.profile()
        }

        var results: [EventEnvelope] = []
        var cardID = history.current?.id
        if cardID == nil || care != .unchanged {
            var card = HomeCardFields(history.current?.value)
            card.care = next
            card.intervalMonths = period
            let draft = try card.proposed(move: board.move.id, item: snapshot.id)
            let record = try board.reviewedCard(draft, service: true)
            let saved = try board.privateEntry(.moveHomeItemRecorded(record), context: context.part(1))
            results.append(saved)
            cardID = saved.streamId
        }

        let group: UUID
        if let job { group = job.id }
        else if let reminder, care != .unchanged, let root = history.current?.rootID {
            // Stable across an edit to an unrelated field on the same card.
            // Two devices completing this visit cannot double its cost.
            group = DeterministicID.derive(from: root, index: reminder.year * 10000 + reminder.month * 100 + reminder.day)
            guard !history.jobs.contains(where: { $0.id == group }) else { throw HomeRecordError.job }
        } else {
            group = DeterministicID.derive(from: context.commandId, index: 3)
        }
        guard let cardID else { throw HomeRecordError.incomplete }
        let work = MoveHomeServiceRecorded(type: "move.home_service_recorded", moveId: board.move.id,
            itemId: snapshot.id, cardId: cardID, jobId: group, previousIds: job?.versions.map(\.id) ?? [],
            kind: fields.kind, performedOn: performed, provider: provider, paid: money, receipt: receipt, note: note)
        guard (try? work.validate()) != nil else { throw MoveInputError.invalid }
        results.append(try board.privateEntry(.moveHomeServiceRecorded(work), context: context.part(2)))
        return results
    }
}

/// One point for the data store to validate a reviewed command and append
/// its complete event batch against the current household transaction.
public enum HomeChange: Sendable {
    case edit(HomeCardEdit)
    case service(HomeWork)
    case erase(HomeSnapshot)
    case eraseService(HomeSnapshot, job: UUID)
    case acquire(HomeAcquisition)

    public var moveID: UUID {
        switch self {
        case .edit(let edit): edit.snapshot.moveID
        case .service(let job): job.snapshot.moveID
        case .erase(let snapshot), .eraseService(let snapshot, _): snapshot.moveID
        case .acquire(let add): add.moveID
        }
    }

    public func entries(on board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        switch self {
        case .edit(let edit): [try edit.entry(on: board, context: context)]
        case .service(let job): try job.entries(on: board, context: context)
        case .erase(let snapshot): try board.eraseHomeHistory(snapshot, context: context)
        case .eraseService(let snapshot, let job): try board.eraseHomeHistory(snapshot, jobID: job, context: context)
        case .acquire(let add): try add.entries(on: board, context: context)
        }
    }
}
