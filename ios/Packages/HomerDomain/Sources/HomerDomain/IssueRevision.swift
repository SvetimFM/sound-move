import Foundation
import HomerContracts

public enum IssueEditError: Error, Equatable, LocalizedError {
    case stale, eraseConfirmation

    public var errorDescription: String? {
        switch self {
        case .stale: "The report changed. Close this form and open the latest version."
        case .eraseConfirmation: "Confirm removal of the earlier values or keep an amount."
        }
    }
}

/// One reviewed edit for one active loss or extra request. The amount requested
/// from a mover is always a separate fact from an item's reported value.
public struct IssueRevision: Sendable {
    public let moveID: UUID
    public let entryID: UUID
    public let title: String
    public let deliveryRecord: String?
    public let isLoss: Bool
    public var state: MoveIssueUpdatedState
    public var remedy: String
    public var amount: String
    public var declared: String
    public var replacement: String
    public var repair: String
    public var erasePreviousValues = false
    private let latestReport: UUID?
    private let updateID: UUID?
    private let loss: MoveRecord<MoveLossValueRecorded>?
    private let history: Set<UUID>
    private let release: ReleaseRevision?

    public var clearing: Bool {
        loss != nil && [declared, replacement, repair].allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    public init(_ incident: MoveIncident, in board: MoveBoard) {
        moveID = board.move.id
        entryID = incident.id
        title = board.reviewTitle(for: incident)
        deliveryRecord = board.deliveryReportLabel(incident.id).map {
            $0 + " · Recorded " + incident.at.formatted(date: .abbreviated, time: .shortened)
        }
        if case .condition(let line, _) = incident {
            isLoss = true
            latestReport = line.deliveryNote?.id
        } else {
            isLoss = false
            latestReport = nil
        }
        let prior = board.issues[incident.id]
        updateID = prior?.id
        state = prior?.value.state ?? .open
        remedy = prior?.value.remedy ?? ""
        amount = MoveMoney.input(prior?.value.amount)
        let values = board.lossValues[incident.id]
        loss = values
        history = Self.history(incident.id, board)
        if case .release(let entry) = incident { release = .init(entry, in: board) } else { release = nil }
        declared = MoveMoney.input(values?.value.declaredValue)
        replacement = MoveMoney.input(values?.value.replacementCost)
        repair = MoveMoney.input(values?.value.repairEstimate)
    }

    private static func history(_ id: UUID, _ board: MoveBoard) -> Set<UUID> {
        Set(board.entries.compactMap { envelope -> UUID? in
            guard case .moveLossValueRecorded(let value) = envelope.event, value.entryId == id else { return nil }
            return envelope.streamId
        })
    }

    public func changes(in board: MoveBoard, context: CommandContext) throws -> [EventEnvelope] {
        guard board.move.id == moveID, let incident = board.incidents.first(where: { $0.id == entryID }),
              updateID == board.issues[entryID]?.id, loss?.id == board.lossValues[entryID]?.id,
              history == Self.history(entryID, board), board.reviewTitle(for: incident) == title else { throw IssueEditError.stale }
        if case .release(let row) = incident, release != ReleaseRevision(row, in: board) { throw IssueEditError.stale }
        if case .condition(let line, _) = incident, line.deliveryNote?.id != latestReport { throw IssueEditError.stale }
        let text = remedy.trimmingCharacters(in: .whitespacesAndNewlines)
        var changes = [try board.record(.issue(entryID, state, remedy: text.isEmpty ? nil : text, amount: MoveMoney.parse(amount)),
                                        context: context)]
        if clearing {
            guard erasePreviousValues else { throw IssueEditError.eraseConfirmation }
            // Delete the earlier values too, otherwise a later rebuild would revive them.
            for (index, id) in history.sorted(by: { $0.uuidString < $1.uuidString }).enumerated() {
                changes.append(try board.record(.delete(id), context: context.part(index + 1)))
            }
        } else {
            let a = try MoveMoney.parse(declared)
            let b = try MoveMoney.parse(replacement)
            let c = try MoveMoney.parse(repair)
            if loss?.value.declaredValue != a || loss?.value.replacementCost != b || loss?.value.repairEstimate != c {
                guard isLoss else { throw MoveInputError.reference }
                changes.append(try board.record(.lossValues(entryID, declared: a, replacement: b, repair: c), context: context.part(1)))
            }
        }
        return changes
    }
}

public extension MoveLossValueRecorded {
    var reportedValues: [String] {
        var output: [String] = []
        if let declaredValue { output.append("Declared value · " + MoveMoney.display(declaredValue)) }
        if let replacementCost { output.append("Replacement estimate · " + MoveMoney.display(replacementCost)) }
        if let repairEstimate { output.append("Repair estimate · " + MoveMoney.display(repairEstimate)) }
        return output
    }
}
