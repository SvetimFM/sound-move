import Foundation
import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// The checklist owns all durable decisions. A camera pass works on
/// a copy and returns its suggestions only on a deliberate transfer.
@MainActor @Observable final class CartonController: Identifiable {
    let id = UUID()
    let work: MoveWorkspace
    private(set) var session: BoxPackingSession
    var choice: BoxReviewSelection {
        didSet { if oldValue != choice { acknowledged = false } }
    }
    var evidence: CartonFrame? {
        didSet { if oldValue?.id != evidence?.id { acknowledged = false } }
    }
    var acknowledged = false
    private(set) var frames: [CartonFrame] = []
    private(set) var saving = false
    private(set) var saved = false
    let pace = CartonCameraClock()

    init(app: AppEnvironment, moveID: UUID, boxID: UUID) throws {
        guard let board = try app.store.moveBoard(id: moveID), board.move.householdId == app.household?.id
        else { throw MoveInputError.reference }
        work = MoveWorkspace(app, board)
        let opening = try BoxPackingSession(board: board, boxID: boxID)
        session = opening
        choice = opening.startReview()
    }

    var practice: Bool {
        #if DEBUG && HOMER_REHEARSAL
        let args = ProcessInfo.processInfo.arguments
        return args.contains("--homer-practice-carton") && args.contains("--homer-fake-gateway")
            && args.contains("--homer-fake-sync")
        #else
        return false
        #endif
    }
    var canSave: Bool {
        !saving && !saved && session.selectionIssue(choice) == nil && (session.collision == nil || choice.matchedCarton)
            && (session.reviewWarnings(choice).isEmpty || acknowledged)
    }

    func run(includingPlan: Bool) throws -> CartonRun {
        guard !saving, !saved else { throw BoxReviewError.stale }
        try work.refresh()
        try session.validate(work.board)
        guard session.reasons(for: choice).isEmpty else { throw BoxReviewError.separateCheck }
        let opening = try session.camera(includingPlan: includingPlan)
        let access = try work.app.store.authorizeOnline(
            .carton(opening), householdID: opening.box.householdId, moveID: opening.moveID)
        #if DEBUG && HOMER_REHEARSAL
        if practice {
            return try CartonRun(session: opening, frames: frames, access: access, pace: pace) { request in
                try await Task.sleep(for: .milliseconds(80))
                return request.sampleResponse()
            }
        }
        #endif
        let service = try work.app.service(access)
        return try CartonRun(session: opening, frames: frames, access: access, pace: pace) { request in
            try await service.boxContentsStep(request)
        }
    }

    func review(_ pass: CartonPass) throws {
        guard !saving, !saved, session.box == pass.session.box, session.moveID == pass.session.moveID,
            session.stepIndex == 0 || pass.session.id == session.id
        else { throw BoxReviewError.stale }
        try work.refresh()
        // A draft may still have two conflicting selections to resolve.
        // Only saving requires the final choice to be valid.
        try pass.session.validate(work.board)
        session = pass.session
        frames = pass.frames
        acknowledged = false
    }

    func startOver() throws {
        guard !saving, !saved else { throw BoxReviewError.stale }
        try work.refresh()
        try session.validate(work.board)
        let fresh = try BoxPackingSession(board: work.board, boxID: session.box.id)
        if evidence?.step != nil { evidence = nil }
        choice.looseIDs.removeAll()
        acknowledged = false
        frames = []
        session = fresh
    }

    func save() async throws {
        guard canSave else { throw BoxReviewError.review }
        saving = true
        defer { saving = false }
        try work.refresh()
        try session.validate(work.board, selection: choice)
        let edit = BoxContentsEdit(
            session, choices: choice, reviewedWarnings: acknowledged, frameID: evidence?.sourceFrameID)
        let app = work.app
        try await app.store.confirmCarton(edit, photo: evidence, files: app.captureBlobStore, context: app.context())
        saved = true
        app.triggerSync()
    }

    static func message(_ error: any Error) -> String {
        switch error {
        case CaptureBlobStore.Error.householdKeyUnavailable:
            return
                "This device doesn’t have your household key yet. Retry after sync or save the label without a photo."
        case is HouseholdKeyConflict:
            return
                "Your devices disagree about the household key. Check household sync or save the label without a photo."
        case GuidedIssue.frame:
            return "Couldn’t keep this photo. Try again or save the label without a photo."
        case let issue as CartonInterruption: return issue.localizedDescription
        case let issue as BoxReviewError: return issue.localizedDescription
        case let issue as OnlineAccessError: return issue.localizedDescription
        case let issue as GuidedIssue: return issue.localizedDescription
        default: return MoveWorkspace.message(error)
        }
    }
}
