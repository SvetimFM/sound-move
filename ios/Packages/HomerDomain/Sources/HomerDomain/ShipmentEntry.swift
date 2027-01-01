import Foundation
import HomerContracts

public enum ShipmentEditError: LocalizedError, Equatable {
    case stale, withdraw, verify

    public var errorDescription: String? {
        switch self {
        case .stale: "The entry or its figures changed. Close this sheet and reopen the record before saving."
        case .withdraw: "Clear both fields and confirm removal, or uncheck removal and enter a value."
        case .verify: "Check the figures against the original record before replacing an unsupported entry."
        }
    }
}

/// An edit remembers the precise source and surviving corrections it
/// started from. Acknowledging upload, editing an unrelated item or
/// switching today's preferred company cannot silently retarget the edit.
public struct ShipmentEntry: Equatable, Identifiable, Sendable {
    public let moveID: UUID
    public let householdID: UUID
    public let id: UUID
    private let parent: UUID
    private let reference: UUID?
    private let referenceEvent: UUID?
    private let time: Date
    private let price: Money?
    private let versions: [UUID]
    private let value: MoveMeasurementRecorded?
    public var reading: ShipmentReading? { value.flatMap(ShipmentReading.init) }
    public var correctionNotice: String? { value.flatMap(ShipmentReading.correctionNotice) }
    public var hasFigures: Bool { value?.volumeCuFt != nil || value?.weightLb != nil }

    public init?(_ board: MoveBoard, entry: UUID) {
        let owner = board.move.householdId
        guard let row = board.entries.first(where: { $0.streamId == entry && $0.householdId == owner }) else {
            return nil
        }
        switch row.event {
        case .moveOfferRecorded(let offer) where offer.moveId == board.move.id:
            guard board.offers.contains(where: { $0.id == entry && $0.value == offer }) else { return nil }
            price = offer.terms.total
            reference = nil
            referenceEvent = nil
        case .moveMoneyRecorded(let payment) where payment.moveId == board.move.id && payment.kind == .extraRequested:
            guard board.charges.contains(where: { $0.id == entry && $0.value == payment }) else { return nil }
            price = payment.amount
            reference = payment.offerId
            referenceEvent = payment.offerId.flatMap { id in board.entries.first(where: { $0.streamId == id })?.id }
        default: return nil
        }
        id = entry
        householdID = owner
        moveID = board.move.id
        parent = row.id
        time = row.occurredAt
        // Active measurements intentionally omit a withdrawal and a
        // wholly unsupported value. Keep the latest *event* for reviewing
        // either state without reviving an earlier usable measurement.
        var latest: MoveMeasurementRecorded?
        var keys = [UUID]()
        for envelope in board.entries {
            guard case .moveMeasurementRecorded(let size) = envelope.event,
                size.entryId == entry, size.moveId == board.move.id, envelope.householdId == owner
            else { continue }
            latest = size
            keys.append(envelope.id)
        }
        value = latest
        versions = keys
    }

    public func includesLatest(_ event: EventEnvelope) -> Bool {
        guard case .moveMeasurementRecorded(let size) = event.event else { return false }
        return versions.last == event.id && event.householdId == householdID && value == size
    }

    public func current(on board: MoveBoard) -> Bool { self == ShipmentEntry(board, entry: id) }

    public func edit(volume: String, weight: String, withdraw: Bool = false, verified: Bool = false) throws
        -> ShipmentEdit
    {
        let changed = try ShipmentReading.parse(volume: volume, weight: weight)
        if withdraw {
            guard hasFigures, changed == nil else { throw ShipmentEditError.withdraw }
        } else if changed == nil {
            throw MeasurementError.empty
        }
        if correctionNotice != nil && !verified { throw ShipmentEditError.verify }
        return ShipmentEdit(source: self, reading: changed)
    }
}

/// Only an explicit removal can create a correction with both quantities
/// absent. Earlier readings remain in Activity until deliberately deleted.
public struct ShipmentEdit: Sendable {
    public let source: ShipmentEntry
    fileprivate let reading: ShipmentReading?
    private let command: UUID

    fileprivate init(source: ShipmentEntry, reading: ShipmentReading?) {
        self.source = source
        self.reading = reading
        self.command = UUID()
    }

    public func event(on board: MoveBoard, context: CommandContext) throws -> EventEnvelope {
        guard source.current(on: board) else { throw ShipmentEditError.stale }
        return try board.record(.measurement(source.id, reading ?? .withdrawn), context: context.retrying(command))
    }
}

/// No address, business name, room label, item label or notes in this
/// comparison key. Prices and event identities are scoped to these terms.
struct ShipmentVersion: Sendable, Equatable {
    private struct Line: Sendable, Equatable {
        let count: Int
        let approximate: Bool
        let disposition: ItemDisposition
        let figures: ShipmentAmounts
        init(_ item: ItemProjection) {
            count = item.quantity
            approximate = item.quantityIsEstimate
            disposition = item.disposition
            figures = ShipmentAmounts(item)
        }
    }

    let request: ShipmentEntry
    let terms: ShipmentEntry?
    private let home: UUID
    private let inventory: [UUID: Line]

    init?(_ board: MoveBoard, charge: Charge) {
        guard charge.value.kind == .extraRequested,
            let request = ShipmentEntry(board, entry: charge.id),
            board.charges.contains(where: { $0.id == charge.id && $0.value == charge.value })
        else { return nil }
        self.request = request
        terms = charge.value.offerId.flatMap { ShipmentEntry(board, entry: $0) }
        home = board.move.originHomeId
        // View updates can repeatedly ask whether a comparison is current.
        // Item ordering is irrelevant and no names are needed for equality.
        var index = [UUID: Line](minimumCapacity: board.items.count)
        for item in board.items {
            guard item.householdId == request.householdID, item.homeId == home,
                index.updateValue(Line(item), forKey: item.id) == nil
            else { return nil }
        }
        inventory = index
    }
}
