import Foundation
import HomerContracts

/// The exact choices that were visible when Save was tapped. The
/// writer builds the events after any associated image has been
/// prepared. A photo and its contents review cannot commit separately.
public struct BoxContentsEdit: Sendable {
    public let session: BoxPackingSession
    public let choices: BoxReviewSelection
    public let reviewedWarnings: Bool
    public let frameID: UUID?
    public var householdID: UUID { session.box.householdId }
    public var moveID: UUID { session.moveID }
    public var boxID: UUID { session.box.id }

    public init(_ session: BoxPackingSession, choices: BoxReviewSelection, reviewedWarnings: Bool, frameID: UUID? = nil)
    {
        self.session = session
        self.choices = choices
        self.reviewedWarnings = reviewedWarnings
        self.frameID = frameID
    }

    public func events(on board: MoveBoard, captureID: UUID? = nil, context: CommandContext) throws -> [EventEnvelope] {
        try session.confirm(
            choices, on: board, reviewedWarnings: reviewedWarnings, photoID: captureID,
            photoFrameID: frameID, context: context)
    }

    /// A retry with a different command ID must not produce a second
    /// report for the same contributing inference. The stable event ID
    /// is derived from the local run ID, never a field from the service.
    public func checkEvents(context: CommandContext) throws -> [EventEnvelope] {
        try session.contributingChecks(choices).map { check in
            try DocumentCommands.recordTaskRun(
                householdId: householdID, moveId: moveID, documentId: nil,
                task: "box_contents_step", runId: check.runID, attempts: check.attempts,
                context: context.retrying(check.runID))
        }
    }

    public func verify(_ box: BoxProjection, photoID: UUID?) throws {
        let items = session.selectedItems(choices)
        let prior = session.box
        let captures = prior.captureIds + (photoID.map { [$0] } ?? [])
        guard box.id == boxID, box.homeId == prior.homeId, box.householdId == householdID,
            box.roomId == prior.roomId, box.number == prior.number,
            box.itemIds == items.map(\.id), box.captureIds == captures,
            box.contentsSummary == session.label(choices),
            box.fragile == (choices.fragile || items.contains(where: \.fragile)),
            box.hasReached(.packed) == (prior.hasReached(.packed) || choices.sealed)
        else { throw BoxReviewError.stale }
    }
}
