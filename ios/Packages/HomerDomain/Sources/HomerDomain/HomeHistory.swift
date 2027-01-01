import Foundation
import HomerContracts

public enum HomeRecordError: LocalizedError, Equatable {
    case stale, incomplete, competing, interval, invalidDate, future, pick, review, credential, hidden, job, reminder, duplicate, stage, purchase
    public var errorDescription: String? {
        switch self {
        case .stale: "This item or its delivery, service or home details changed. Reopen the current record."
        case .incomplete: "Some earlier records are missing. Check sync before editing."
        case .competing: "Review all current versions before choosing which details to keep."
        case .interval: "Choose a next service day and an interval of 1 to 120 whole months, or turn off repeating care."
        case .invalidDate: "Check the calendar dates and choose a valid day."
        case .future: "Record completed work only. Use the next service date for a future visit."
        case .pick: "Choose the possessions and details for this copy."
        case .review: "Review this choice before continuing."
        case .credential: "Remove access codes, passwords and payment details. Use a short reference to your paperwork."
        case .hidden: "This item is no longer confirmed at home. Check how it arrived first."
        case .job: "This service entry changed. Review its current versions."
        case .reminder: "Review the current reminder and choose a date after the completed work."
        case .duplicate: "A similar possession is already at home. Review the match before adding another."
        case .stage: "Add new possessions after closing the move. Check delivery first."
        case .purchase: "Check the purchase day. It should be on or before the completed work."
        }
    }
}

/// Source compatibility for the original private-card API. Legacy data on
/// disk decodes missing fields as nil. New commands always link their edits.
public extension MoveHomeItemRecorded {
    init(type: String, moveId: UUID, itemId: UUID, roomLabel: String?, manufacturer: String?, model: String?,
         serial: String?, purchasedOn: CalendarDate?, paid: Money?, receipt: String?, warrantyEndsOn: CalendarDate?,
         careOn: CalendarDate?, careNote: String?) {
        self.init(type: type, moveId: moveId, itemId: itemId, roomLabel: roomLabel, manufacturer: manufacturer,
                  model: model, serial: serial, purchasedOn: purchasedOn, paid: paid, receipt: receipt, warrantyEndsOn: warrantyEndsOn,
                  careOn: careOn, careNote: careNote, seriesId: nil, previousIds: nil, intervalMonths: nil)
    }
}

public typealias ServiceRecord = MoveRecord<MoveHomeServiceRecorded>

public struct HomeJob: Sendable, Identifiable, Equatable {
    public let id: UUID
    public let records: [ServiceRecord]
    public let versions: [ServiceRecord]
    public let incomplete: Bool
    public var current: ServiceRecord? { !incomplete && versions.count == 1 ? versions.first : nil }

    init(id: UUID, history: [ServiceRecord], cards: Set<UUID>) {
        self.id = id
        records = history
        let replaced = Set(history.flatMap(\.value.previousIds))
        let ids = Set(history.map(\.id))
        versions = history.filter { !replaced.contains($0.id) }
        incomplete = versions.isEmpty || !replaced.isSubset(of: ids) || history.contains {
            !cards.contains($0.value.cardId) || (try? $0.value.validate()) == nil ||
                $0.value.paid.map(MoveMoney.isValid) == false
        }
    }
}

/// The active card and the work log have separate version histories. Two
/// devices finishing the same planned task contribute two versions of one
/// job. The amount stays open until the household reviews those versions.
public struct HomeHistory: Sendable, Equatable {
    public let cards: [HomeItemRecord]
    public let versions: [HomeItemRecord]
    public let jobs: [HomeJob]
    public let incomplete: Bool
    public var current: HomeItemRecord? { !incomplete && versions.count == 1 ? versions.first : nil }
    public var conflict: Bool { versions.count > 1 }
    public var unsettled: Bool { incomplete || conflict || jobs.contains { $0.current == nil } }
    public var serviceCost: Int { jobs.compactMap { $0.current?.value.paid?.amountCents }.reduce(0, +) }
    public var costUnknown: Int { jobs.filter { $0.current?.value.paid == nil }.count }
    public var allIDs: Set<UUID> { Set(cards.map(\.id) + jobs.flatMap { $0.records.map(\.id) }) }
    public var empty: Bool { cards.isEmpty && jobs.isEmpty }
    var root: UUID? { cards.last { $0.value.previousIds == nil }?.id ?? cards.first?.id }

    init(cards: [HomeItemRecord] = [], jobs: [ServiceRecord] = []) {
        self.cards = cards
        let ids = Set(cards.map(\.id))
        // Cards without predecessors from the original build formed a
        // single total order. Preserve the legacy last-write behavior.
        var replaced = Set(cards.filter { $0.value.previousIds == nil }.dropLast().map(\.id))
        replaced.formUnion(cards.flatMap { $0.value.previousIds ?? [] })
        versions = cards.filter { !replaced.contains($0.id) }
        incomplete = (!cards.isEmpty && versions.isEmpty) || !replaced.isSubset(of: ids) ||
            jobs.contains { !ids.contains($0.value.cardId) } || cards.contains { row in
            let value = row.value
            return value.seriesId.map(ids.contains) == false || (try? value.validate()) == nil ||
                value.paid.map(MoveMoney.isValid) == false || (value.intervalMonths != nil && value.careOn == nil)
        }
        self.jobs = Dictionary(grouping: jobs, by: \.value.jobId).map { id, history in
            HomeJob(id: id, history: history, cards: ids)
        }.sorted {
            let a = $0.current?.value.performedOn.description ?? "z"
            let b = $1.current?.value.performedOn.description ?? "z"
            return (a, $0.id.uuidString) > (b, $1.id.uuidString)
        }
    }
}

/// Record the precise household state seen by a form, including a corrected
/// quantity or delivery event even when the item still has the same name.
public struct HomeSnapshot: Equatable, Sendable, Identifiable {
    public var id: UUID { item.id }
    public let householdID: UUID
    public let moveID: UUID
    public let item: ItemProjection
    public let afterMove: Bool
    public let atHome: Bool
    public let history: HomeHistory
    public let room: String
    public let careChecked: Bool
    public let warrantyChecked: Bool
    private let delivery: UUID?
    public let personal: Bool
    private let stage: MoveStageChangedStage

    public init(_ board: MoveBoard, item: ItemProjection) {
        householdID = board.move.householdId
        moveID = board.move.id
        stage = board.stage
        self.item = item
        history = board.homeHistory[item.id] ?? HomeHistory()
        if let current = history.current {
            careChecked = current.value.careOn.map { board.done.contains(current.taskKey("care", on: $0)) } ?? false
            warrantyChecked = current.value.warrantyEndsOn.map { board.done.contains(current.taskKey("warranty", on: $0)) } ?? false
        } else {
            careChecked = false
            warrantyChecked = false
        }
        afterMove = board.additions.contains(item)
        let received = Reconciliation(board).lines.first { $0.subject == .item && $0.id == item.id }
        delivery = received?.arrivalID
        personal = !afterMove && received?.personal == true
        atHome = afterMove || (board.items.contains(item) && received?.confirmedAtHome == true)
        room = history.current?.value.roomLabel ?? board.rooms.first { $0.id == item.roomId }?.name ?? "Unassigned"
    }

    public func matches(_ board: MoveBoard) -> Bool {
        guard householdID == board.move.householdId, moveID == board.move.id,
              (board.items + board.additions).contains(item) else { return false }
        let live = HomeSnapshot(board, item: item)
        return live.afterMove == afterMove && live.personal == personal && live.delivery == delivery && live.atHome == atHome &&
            live.stage == stage && live.room == room && live.history.allIDs == history.allIDs &&
            live.careChecked == careChecked && live.warrantyChecked == warrantyChecked
    }

    func validate(on board: MoveBoard, removing: Bool = false) throws {
        guard matches(board) else { throw HomeRecordError.stale }
        if !removing {
            guard atHome else { throw HomeRecordError.hidden }
            guard !history.incomplete else { throw HomeRecordError.incomplete }
        }
    }
}

extension MoveBoard {
    public func homeSnapshot(_ itemID: UUID) -> HomeSnapshot? {
        (items + additions).first { $0.id == itemID }.map { HomeSnapshot(self, item: $0) }
    }

    /// Homes are different ledgers. A later purchase never enters the old
    /// transport manifest, pricing, packing, evidence or loss projections.
    public func isAfterMove(_ item: ItemProjection) -> Bool {
        item.homeId == move.destinationHomeId && item.homeId != move.originHomeId && item.householdId == move.householdId
    }

    public func ownerOfPrivateEntry(_ id: UUID) -> ItemProjection? {
        guard let key = homeHistory.first(where: { $0.value.allIDs.contains(id) })?.key else { return nil }
        return (items + additions).first { $0.id == key }
    }
}

extension HomeItemRecord {
    var rootID: UUID { value.seriesId ?? id }

    /// Keep completion state when a price or model is corrected. Changing
    /// the day creates a new task. Legacy task IDs continue to work.
    func taskKey(_ kind: String, on date: CalendarDate) -> String {
        "\(kind)-card-\(rootID.uuidString)-\(date)"
    }
}

public extension MoveHomeServiceRecordedKind {
    var label: String {
        switch self {
        case .maintenance: "Maintenance"
        case .repair: "Repair"
        case .inspection: "Inspection"
        case .installation: "Installation"
        case .warranty: "Warranty work"
        default: "Service"
        }
    }
}
