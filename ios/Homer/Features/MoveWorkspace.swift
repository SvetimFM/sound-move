import Foundation
import HomerContracts
import HomerData
import HomerDomain
import SwiftUI

/// One observable session for this move's navigation stack. Decisions live in MoveBoard.
@MainActor @Observable
final class MoveWorkspace {
    let app: AppEnvironment
    private(set) var board: MoveBoard
    let selectMove: ((UUID) -> Void)?
    var problem: String?

    init(_ app: AppEnvironment, _ board: MoveBoard, selectMove: ((UUID) -> Void)? = nil) {
        self.selectMove = selectMove
        self.app = app
        self.board = board
    }

    func refresh() throws {
        guard let latest = try app.store.helperBoard(id: board.move.id, household: board.move.householdId) else {
            app.packingSession.inventoryChanged(nil, moveID: board.move.id)
            throw MoveInputError.reference
        }
        board = latest
        app.packingSession.inventoryChanged(latest, moveID: latest.move.id)
    }

    func observe() async {
        do {
            for try await updated in app.store.observeHelperBoard(id: board.move.id, household: board.move.householdId) {
                guard !Task.isCancelled else { return }
                guard let updated, updated.move.householdId == board.move.householdId else { throw MoveInputError.reference }
                board = updated
                app.packingSession.inventoryChanged(updated, moveID: updated.move.id)
            }
        } catch {
            if !Task.isCancelled {
                app.packingSession.inventoryChanged(nil, moveID: board.move.id)
                problem = "Couldn’t refresh your move. Reopen it before making changes."
            }
        }
    }

    // A failure here concerns the display only. Keep the submitted command
    // out of reach of the reload button, even after repeated failed reads.
    private(set) var saveStatus = MoveSaveStatus()

    #if HOMER_REHEARSAL && targetEnvironment(simulator)
    @ObservationIgnored private var interruptedReads =
        ProcessInfo.processInfo.arguments.contains("--homer-interrupt-display")
        && (try? Rehearsal.directory()) != nil ? 2 : 0
    #endif

    private func refreshSavedMove() throws {
        guard app.household?.id == board.move.householdId else { throw MoveInputError.reference }
        #if HOMER_REHEARSAL && targetEnvironment(simulator)
        if interruptedReads > 0 {
            interruptedReads -= 1
            throw MoveInputError.reference
        }
        #endif
        try refresh()
    }

    func reloadSavedMove() {
        saveStatus = saveStatus.reload(refreshSavedMove)
    }

    /// The app already handles sync for these async imports.
    func documentSaved() {
        guard app.household?.id == board.move.householdId, saveStatus.pending == nil else { return }
        saveStatus = .afterSaving(.document, refresh: refreshSavedMove)
    }

    /// Command validation and local storage can throw. Reading the result
    /// is a separate step. Never reopen the editor after a completed write.
    @discardableResult
    func record<Value>(_ change: MoveSaveStatus.Change, sync: Bool = true, write: () throws -> Value) throws -> Value {
        guard app.household?.id == board.move.householdId else { throw MoveInputError.reference }
        let outcome = try saveStatus.recording(change, write: {
            let result = try write()
            if sync { app.triggerSync() }
            return result
        }, refresh: refreshSavedMove)
        saveStatus = outcome.status
        return outcome.value
    }

    @discardableResult
    func save(_ action: MoveAction, measurement: ShipmentReading? = nil, prospect: LeadSnapshot? = nil,
              review: TermsReview? = nil) throws -> UUID {
        try record(.init(action)) {
            try app.store.saveMoveAction(action, moveID: board.move.id, householdID: board.move.householdId,
                                         context: app.context(), custody: app.context(), measurement: measurement,
                                         prospect: prospect, review: review)
        }
    }

    /// The return value distinguishes a saved change that still needs a fresh display.
    func saveStage(_ review: TruckStageReview) throws -> Bool {
        guard app.household?.id == review.householdID, board.move.id == review.moveID else {
            throw TruckStageError.changed
        }
        try app.store.saveTruckStage(review, context: app.context())
        app.triggerSync()
        do {
            try refresh()
            return true
        } catch { return false }
    }

    func saveTruckNote(_ note: TruckNote) throws -> UUID {
        guard app.household?.id == note.householdID, board.move.id == note.moveID else {
            throw MoveInputError.reference
        }
        return try record(.visit) { try app.store.saveTruckNote(note, context: app.context()) }
    }

    func saveRental(_ review: RentalReview) throws -> UUID {
        guard app.household?.id == review.homes.householdID, board.move.id == review.homes.moveID else {
            throw RentalIssue.stale
        }
        return try record(.rental) { try app.store.saveRental(review, context: app.context()) }
    }

    func checkFederalRecord(_ query: FederalQuery) async throws -> FederalResult {
        try refresh()
        guard query.snapshot.matches(board) else { throw ProspectError.stale }
        try Task.checkCancellation()
        let access = try app.store.authorizeOnline(.registration(query), householdID: board.move.householdId, moveID: board.move.id)
        let record: VendorRegistration
        do { record = try await app.service(access).lookupFmcsa(query.input) }
        catch let error as OnlineAccessError { throw error }
        catch { throw ProspectError.lookup }
        try access.check()
        try refresh()
        return try query.response(record, on: board, now: Date())
    }

    func addRooms(_ review: RoomListReview) async throws {
        guard app.household?.id == review.householdID, board.move.id == review.moveID else {
            throw RoomListError(.stale)
        }
        let db = app.store, context = app.context()
        try await Task.detached(priority: .userInitiated) {
            try db.saveRoomList(review, context: context)
        }.value
        listSaved(household: review.householdID, move: review.moveID)
        guard app.household?.id == review.householdID, board.move.id == review.moveID else { return }
        app.recomputeQuoteAnalyses(homeId: board.move.originHomeId)
    }

    func addQuickRoom(_ review: QuickRoomReview) async throws {
        guard app.household?.id == review.householdID, board.move.id == review.moveID else {
            throw RoomListError(.stale)
        }
        let db = app.store, context = app.context()
        try await Task.detached(priority: .userInitiated) {
            try db.saveQuickRoom(review, context: context)
        }.value
        listSaved(household: review.householdID, move: review.moveID)
        guard app.household?.id == review.householdID, board.move.id == review.moveID else { return }
        app.recomputeQuoteAnalyses(homeId: review.room.homeId)
    }

    func prepareSize(_ opening: HomeSizeEdit) async throws -> HomeSizeTicket {
        guard app.household?.id == opening.householdID, opening.current(board) else { throw HomeSizeIssue.changed }
        let db = app.store
        let ticket = try await Task.detached(priority: .userInitiated) {
            try db.homeSizeTicket(moveID: opening.moveID, householdID: opening.householdID, role: opening.role)
        }.value
        guard app.household?.id == opening.householdID, opening.current(board),
              ticket.opening == opening else { throw HomeSizeIssue.changed }
        return ticket
    }

    func saveSize(_ draft: HomeSizeEdit, from ticket: HomeSizeTicket) async throws {
        guard app.household?.id == draft.householdID, draft.current(board) else { throw HomeSizeIssue.changed }
        let db = app.store, context = app.context()
        try await Task.detached(priority: .userInitiated) {
            try db.recordHomeSize(draft, from: ticket, context: context)
        }.value
        guard app.household?.id == draft.householdID, board.move.id == draft.moveID else { return }
        app.triggerSync()
        do { try refresh() } catch {
            problem = "The size was saved. Reopen this move to see the new estimate."
        }
    }

    func prepareSpace() async throws -> SpaceTicket {
        let db = app.store, move = board.move
        guard app.household?.id == move.householdId else { throw SpaceReviewError.changed }
        let ticket = try await Task.detached(priority: .userInitiated) {
            try db.spaceTicket(moveID: move.id, householdID: move.householdId)
        }.value
        guard app.household?.id == move.householdId, board.move.id == move.id else { throw SpaceReviewError.changed }
        try refresh()
        guard ticket.review.current(board) else { throw SpaceReviewError.changed }
        return ticket
    }

    func saveSpace(_ draft: SpaceReview, ticket: SpaceTicket) async throws {
        guard app.household?.id == draft.householdID, draft.current(board) else { throw SpaceReviewError.changed }
        let db = app.store, context = app.context()
        try await Task.detached(priority: .userInitiated) {
            try db.saveSpaceReview(draft, from: ticket, context: context)
        }.value
        listSaved(household: draft.householdID, move: draft.moveID)
        guard app.household?.id == draft.householdID, board.move.id == draft.moveID else { return }
        app.recomputeQuoteAnalyses(homeId: draft.homeID)
    }

    func confirmList(_ review: MovingListReview) async throws -> MovingListReceipt {
        guard app.household?.id == review.householdID, board.move.id == review.moveID else {
            throw MovingListError.changed
        }
        let db = app.store, context = app.context()
        let receipt = try await Task.detached(priority: .userInitiated) {
            try db.confirmMovingList(review, context: context)
        }.value
        listSaved(household: review.householdID, move: review.moveID)
        return receipt
    }

    func undoList(_ receipt: MovingListReceipt) async throws {
        guard app.household?.id == receipt.householdID, board.move.id == receipt.moveID else {
            throw MovingListError.undo
        }
        let db = app.store, context = app.context()
        try await Task.detached(priority: .userInitiated) {
            try db.undoMovingList(receipt, context: context)
        }.value
        listSaved(household: receipt.householdID, move: receipt.moveID)
    }

    private func listSaved(household: UUID, move: UUID) {
        // .move and .undecided share an inventory basis. Cost reviews
        // derive their remaining questions from the current projection.
        guard app.household?.id == household, board.move.id == move else { return }
        app.triggerSync()
        do { try refresh() } catch {
            problem = "The decision was saved. Reopen this move to see the latest list."
        }
    }

    func saveHome(_ change: HomeChange) throws {
        guard change.moveID == board.move.id, app.household?.id == board.move.householdId else {
            throw HomeRecordError.stale
        }
        try record(.home) { try app.store.saveHomeChange(change, context: app.context()) }
    }

    static let observationRefreshMessage = "Check saved. Reopen the move to see the latest record."

    func saveInspection(_ review: BoxInspection, checked: Set<UUID>) throws -> Bool {
        guard app.household?.id == review.householdID, board.move.id == review.moveID else {
            throw InspectionError.stale
        }
        try app.store.saveInspection(review, checked: checked, context: app.context())
        return observationCommitted()
    }

    func saveSeparate(_ review: SeparateReview) throws -> Bool {
        guard app.household?.id == review.householdID, board.move.id == review.moveID else {
            throw SeparateError.changed
        }
        try app.store.saveSeparate(review, context: app.context())
        return observationCommitted()
    }

    func saveObservation(_ edit: ConditionEdit) throws -> Bool {
        try currentObservation(edit)
        try app.store.saveObservation(edit, context: app.context())
        return observationCommitted()
    }

    func saveObservation(_ edit: ConditionEdit, with photo: ConditionDraftPhoto) async throws -> Bool {
        try currentObservation(edit)
        try await app.store.confirmObservation(
            edit, photo: photo, files: app.captureBlobStore, context: app.context()
        )
        return observationCommitted()
    }

    private func currentObservation(_ edit: ConditionEdit) throws {
        guard app.household?.id == edit.review.householdID, board.move.id == edit.review.moveID else {
            throw CountError.stale
        }
    }

    private func observationCommitted() -> Bool {
        app.triggerSync()
        do {
            try refresh()
            return true
        } catch { return false }
    }

    func perform(_ action: MoveAction) {
        do { try save(action) } catch { problem = Self.message(error) }
    }

    static func message(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? "Couldn’t save that change. Check your entries and available storage."
    }
}

struct MoveEditor<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var button = "Save"
    var enabled = true
    let save: () throws -> Void
    @ViewBuilder var content: () -> Content
    @State private var problem: String?
    @State private var committing = false

    var body: some View {
        NavigationStack {
            Form { content() }
                .scrollDismissesKeyboard(.interactively)
                .scrollContentBackground(.hidden)
                .homerScreen()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .topBarLeading) { TruckGuideShortcut() }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(button) {
                            guard !committing else { return }
                            committing = true
                            do { try save(); dismiss() } catch {
                                committing = false
                                problem = MoveWorkspace.message(error)
                            }
                        }.barButton(off: !enabled || committing)
                        .accessibilityIdentifier("editor.save")
                    }
                }
                .alert("Check this entry", isPresented: .constant(problem != nil), presenting: problem) { _ in
                    Button("OK") { problem = nil }
                } message: { Text($0) }
        }
    }
}

struct MovePage: View {
    let work: MoveWorkspace
    let section: MoveDestination
    var incident: IncidentTarget? = nil

    var body: some View {
        if section == .schedule || section == .truck || section == .money || section == .issues {
            ScrollViewReader { proxy in content(proxy) }
        } else { content(nil) }
    }

    private func content(_ proxy: ScrollViewProxy?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomerTheme.Space.section) {
                switch section {
                case .schedule: ScheduleView(work: work, reader: proxy)
                case .movers: MoverDesk(work: work).id(work.board.move.id)
                case .transport: TransportView(work: work)
                case .rooms: BelongingsView(work: work)
                case .packing: PackingDesk(work: work)
                case .truck: TruckView(work: work, reader: proxy).id(work.board.move.id)
                case .money: PaymentsView(work: work, reader: proxy).id(work.board.move.id)
                case .issues: IncidentsView(work: work, reader: proxy, requested: incident).id(work.board.move.id)
                case .household: HouseholdView(work: work).id(work.board.move)
                case .history: MoveHistoryView(work: work)
                }
            }
            .homerContent()
        }
        .homerScreen()
        .navigationTitle(section.label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if section != .issues {
                ToolbarItem(placement: .topBarTrailing) { TruckGuideShortcut(work: work) }
            }
        }
        .task { await work.observe() }
        .moveAlert(work)
    }
}

extension View {
    func moveAlert(_ work: MoveWorkspace) -> some View {
        moveSaveNotice(work)
        .alert("Your move", isPresented: .constant(work.problem != nil && work.saveStatus.pending == nil), presenting: work.problem) { _ in
            Button("OK") { work.problem = nil }
        } message: { Text($0) }
    }
}

extension String {
    var trimmedValue: String? {
        let cleaned = trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}

struct MoveRowLink: View {
    struct Page: Hashable {
        let destination: MoveDestination
        var incident: IncidentTarget? = nil
    }

    let work: MoveWorkspace
    let destination: MoveDestination
    var title: String? = nil
    var detail: String? = nil
    var incident: IncidentTarget? = nil
    /// For a row that can go away while its page is open. The page then belongs to the screen, not the row.
    var open: ((Page) -> Void)? = nil

    var body: some View {
        if let open {
            Button { open(Page(destination: destination, incident: incident)) } label: { row }.buttonStyle(.plain)
        } else {
            NavigationLink { MovePage(work: work, section: destination, incident: incident) } label: { row }
                .buttonStyle(.plain)
        }
    }

    private var row: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: destination.symbol).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                if let label = incident?.label(on: work.board) {
                    Text(verbatim: label).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk)
                }
                Text(title ?? destination.label).font(.headline).foregroundStyle(HomerTheme.ink)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(HomerTheme.secondaryInk) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

struct DetailPair: View {
    let name: String
    let value: String
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).foregroundStyle(HomerTheme.secondaryInk)
                Spacer(minLength: 18)
                Text(value).fontWeight(.medium)
            }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.caption).foregroundStyle(HomerTheme.secondaryInk)
                Text(value).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
