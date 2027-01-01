import CoreGraphics
import Foundation
import HomerDomain
import Observation

/// The owner and destination are fixed at presentation. Losing the page,
/// the household or the foreground invalidates outstanding reads.
@MainActor @Observable public final class PrintedListSession: Identifiable {
    public enum Phase: Equatable { case empty, loading, preview, turning, reading, choosing, closed }
    public struct Draft: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let source: UUID
        public let previous: PrintedList.Entry?
        public let window: PrintedList.Window
    }

    /// The final alert displays counts only. No page, text or link to a
    /// document leaves its session before the user confirms the section.
    public struct OfferCheck: Identifiable, Sendable {
        public let id: UUID
        public let lines: Int
        public let pieces: Int
    }

    nonisolated public let id = UUID()
    private let household, move, home: UUID
    public private(set) var phase = Phase.empty
    public private(set) var notice: PrintedListIssue?
    public private(set) var page: PrintedPage?
    private let offer: OfferScopeDraft?
    private var offerCheck: UUID?
    public var isOffer: Bool { offer != nil }
    public private(set) var review: PrintedList? {
        didSet { offerCheck = nil }
    }
    public private(set) var draft: Draft?
    private var last = PrintedList.Window()
    private var strips: [Int: CGImage] = [:]
    private var positions: [Int: PrintedList.Window] = [:]
    private var operation = UUID()

    public init?(_ board: MoveBoard, owner: UUID?, offer: OfferScopeDraft? = nil) {
        guard board.stage != .closed, owner == board.move.householdId,
            offer?.isCurrent(board) != false else { return nil }
        self.offer = offer
        household = board.move.householdId
        move = board.move.id
        home = board.move.originHomeId
    }

    public func current(_ board: MoveBoard, owner: UUID?) -> Bool {
        phase != .closed && owner == household && board.move.householdId == household
            && board.move.id == move && board.move.originHomeId == home && board.stage != .closed
            && offer?.isCurrent(board) != false
    }

    public func begin() -> UUID? {
        guard phase == .empty else { return nil }
        operation = UUID()
        notice = nil
        phase = .loading
        return operation
    }

    public func receive(_ result: Result<PrintedPage, PrintedListIssue>, for token: UUID) {
        guard operation == token, phase == .loading else { return }
        switch result {
        case .success(let value):
            page = value
            phase = .preview
        case .failure(let issue):
            notice = issue
            phase = .empty
        }
    }

    /// A failed document scan cannot clear a newer photo selection.
    public func cancelLoading(_ token: UUID) -> Bool {
        guard phase == .loading, operation == token else { return false }
        reset()
        return true
    }

    public func reset() {
        guard phase != .closed else { return }
        operation = UUID()
        strips = [:]
        positions = [:]
        draft = nil
        last = PrintedList.Window()
        page = nil
        review = nil
        notice = nil
        phase = .empty
    }

    public func close() {
        reset()
        phase = .closed
    }

    /// A stop during rotation or recognition preserves the source page.
    /// Ignore the old worker even if it finishes after a new review starts.
    public func stopWorker() {
        guard phase == .reading || phase == .turning else { return }
        operation = UUID()
        phase = .preview
        notice = nil
    }

    public func turn(_ source: UUID) async {
        await turn(source, using: { try await $0.clockwise() })
    }

    func turn(_ source: UUID, using rotate: @MainActor (PrintedPage) async throws -> PrintedPage) async {
        guard let page, page.id == source, phase == .preview, draft == nil, !Task.isCancelled else { return }
        let job = UUID()
        operation = job
        phase = .turning
        notice = nil
        defer { if phase == .turning && operation == job { phase = .preview } }
        do {
            let result = try await rotate(page)
            guard !Task.isCancelled, phase == .turning, operation == job else { return }
            self.page = result
            last = PrintedList.Window()
        } catch {
            if phase == .turning, operation == job, !Task.isCancelled { notice = .image }
        }
    }

    public func beginWriting(_ source: UUID, replacing entry: PrintedList.Entry? = nil) -> Draft? {
        guard (phase == .preview || phase == .choosing), page?.id == source, draft == nil else { return nil }
        if let entry {
            guard review?.entries.contains(entry) == true else { return nil }
        } else if (review?.lineCount ?? 0) >= PrintedList.limit {
            notice = .checkedLimit
            return nil
        }
        let started = Draft(id: UUID(), source: source, previous: entry, window: entry?.window ?? last)
        offerCheck = nil
        draft = started
        return started
    }

    public func cancelWriting(_ id: UUID) {
        guard draft?.id == id else { return }
        draft = nil
    }

    public func write(_ input: Draft, name: String, count: String, window: PrintedList.Window) throws {
        guard draft == input, page?.id == input.source, phase == .preview || phase == .choosing
        else { throw PrintedListIssue.changed }
        var list = review ?? PrintedList()
        try list.write(name, count: count, window: window, replacing: input.previous)
        if isOffer { _ = try list.offerLines() }
        review = list
        last = window
        notice = nil
        draft = nil
        phase = .choosing
    }

    public func erase(_ entry: PrintedList.Entry, on token: UUID) {
        guard phase == .choosing, draft == nil, var list = review, list.page == token,
              list.entries.contains(entry) else { return }
        list.erase(entry)
        notice = nil
        if list.entries.isEmpty && list.rows.isEmpty {
            review = nil
            phase = .preview
        } else {
            review = list
        }
    }

    public func read() async { await read(using: PrintedPage.vision) }

    func read(using reader: @escaping PrintedPage.Reader) async {
        guard let page, phase == .preview, draft == nil, !Task.isCancelled else { return }
        let current = UUID()
        operation = current
        phase = .reading
        notice = nil
        do {
            let result = try await page.read(using: reader)
            guard operation == current, phase == .reading else { return }
            try Task.checkCancellation()
            review = result.list
            strips = result.strips
            positions = result.positions
            phase = .choosing
        } catch {
            guard operation == current, phase == .reading else { return }
            if Task.isCancelled { reset(); return }
            notice = (error as? PrintedListIssue) ?? .unavailable
            phase = .preview
        }
    }

    public func image(for id: Int) -> CGImage? { strips[id] }

    public func position(for row: PrintedList.Row, on token: UUID) -> PrintedList.Window? {
        guard phase == .choosing, let list = review, list.page == token, list.rows.contains(row)
        else { return nil }
        return positions[row.id]
    }

    public func keep(_ row: PrintedList.Row, on token: UUID) {
        guard phase == .choosing, draft == nil, review?.page == token else { return }
        guard !isOffer else { notice = .count; return }
        do {
            try review?.keep(row.id)
            notice = nil
        } catch { notice = (error as? PrintedListIssue) ?? .changed }
    }

    public func remove(_ row: PrintedList.Row, on token: UUID) {
        guard phase == .choosing, draft == nil, review?.page == token else { return }
        review?.remove(row.id)
        notice = nil
    }

    public func edit(_ row: PrintedList.Row, label: String, count: String, on token: UUID) throws {
        guard phase == .choosing, draft == nil, var list = review, list.page == token else {
            throw PrintedListIssue.changed
        }
        try list.check(row.id, label: label, count: count, on: token)
        if isOffer { _ = try list.offerLines() }
        review = list
        notice = nil
    }

    /// A recognized line number may be unrelated to an item's quantity.
    /// An offer always needs a count typed by the reviewer on the first edit.
    public func suggestedCount(_ row: PrintedList.Row) -> Int? {
        isOffer ? nil : row.suggestedCount
    }

    public func prepareOfferCheck() throws -> OfferCheck {
        guard isOffer, phase == .choosing, draft == nil, let review else { throw PrintedListIssue.changed }
        _ = try review.offerLines()
        let value = OfferCheck(id: UUID(), lines: review.lineCount, pieces: review.pieces)
        offerCheck = value.id
        return value
    }

    public func cancelOfferCheck(_ value: OfferCheck) {
        if offerCheck == value.id { offerCheck = nil }
    }

    public func finishOffer(
        _ board: MoveBoard, owner: UUID?, target: OfferScopeDraft?, confirming value: OfferCheck
    ) throws -> String {
        guard isOffer, phase == .choosing, draft == nil, let review, value.id == offerCheck else {
            throw PrintedListIssue.changed
        }
        guard current(board, owner: owner), let offer, let target,
            offer.sameCountForm(as: target), target.isCurrent(board)
        else {
            close()
            throw PrintedListIssue.changed
        }
        let text = try review.offerLines()
        close()
        return text
    }

    public func finish(_ board: MoveBoard, owner: UUID?) throws -> String {
        guard !isOffer else { throw PrintedListIssue.changed }
        guard current(board, owner: owner) else {
            close()
            throw PrintedListIssue.changed
        }
        guard phase == .choosing, draft == nil, let review else { throw PrintedListIssue.selection }
        let text = try review.plainList()
        close()
        return text
    }

    #if DEBUG && targetEnvironment(simulator)
    /// The UI rehearsal supplies a generated page and synthetic readings.
    /// Reuse the normal selection flow without using the camera or Vision.
    public func practice(_ rows: [(PrintedList.Reading, CGRect)]) async {
        await read { _ in rows.map { .init(reading: $0.0, bounds: $0.1) } }
    }
    #endif
}
