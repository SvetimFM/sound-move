import Foundation
import HomerContracts

extension SeattleBook {
    /// A portable copy has one editor and an ordered list of decisions. An earlier
    /// confirmation can support historic private fields even after a correction.
    func checkSeparate(
        _ rows: [SeattleSeparate], planning: SeattlePlanning?,
        add: (UUID, Date) throws -> Void
    ) throws -> Set<UUID> {
        guard !rows.isEmpty else { return [] }
        let quantities = Dictionary(
            (planning?.groups ?? []).map { ($0.itemId, $0.quantity) }, uniquingKeysWith: { a, _ in a })
        var pickups = [UUID: (subject: UUID, order: Int)]()
        for (index, note) in conditions.enumerated() where note.status == .withheld {
            pickups[note.id] = (note.subjectId, index)
        }
        var previous = [UUID: (order: Int, choice: SeparateChoice)]()
        var confirmed = Set<UUID>()
        for row in rows {
            try add(row.id, row.occurredAt)
            guard let held = pickups[row.pickupId], held.subject == row.subjectId,
                row.expected == (quantities[row.subjectId] ?? 1)
            else { throw SeattleFileError.reference }
            let prior = previous[row.subjectId]
            if let prior, prior.order > held.order { throw SeattleFileError.reference }
            let choice = prior?.order == held.order ? prior?.choice : nil
            guard choice != .shipment, choice != row.choice, row.choice != .apart || choice == .here
            else { throw SeattleFileError.value }
            previous[row.subjectId] = (held.order, row.choice)
            if row.choice == .here { confirmed.insert(row.subjectId) }
        }
        return confirmed
    }
}

/// Show the effective facts and older checks separately before the user
/// decides to create a new household record. A note still counts as a
/// delivery observation when deciding if a pickup is in dispute.
struct SeattleArrivalPreview: Sendable {
    var current = Set<UUID>()
    var received = Set<UUID>()
    var personal = Set<UUID>()
    var disputed = Set<UUID>()
    init(_ file: SeattleFile, counts: [UUID: SeattleCount]) {
        var pickups: [UUID: SeattleObservation] = [:]
        var checks = Set<UUID>()
        var last: [UUID: SeattleSeparate] = [:]
        for row in file.separate { last[row.pickupId] = row }
        for report in file.book.conditions {
            let id = report.subjectId
            let count = counts[report.id]
            if count?.point == .pickup || [.loaded, .withheld].contains(report.status) {
                pickups[id] = report
                continue
            }
            checks.insert(id)
            let complete =
                count.map { $0.tally.present == $0.tally.expected } ?? [.received, .damaged].contains(report.status)
            if complete { received.insert(id) } else { received.remove(id) }
        }
        for (id, note) in pickups where note.status == .withheld {
            let decision = last[note.id]
            if let decision { current.insert(decision.id) }
            if decision?.choice == .shipment { continue }
            if checks.contains(id) {
                disputed.insert(id)
                received.remove(id)
            } else if decision?.choice == .here {
                personal.insert(id)
            }
        }
    }
}
