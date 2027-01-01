import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import Observation

/// One unsaved document for the move that opened the editor. Receipts may
/// still be needed after delivery. The copy has no inventory or network grant.
@MainActor @Observable public final class PaperworkSession: Identifiable {
    public enum Source: Sendable { case camera, photos, scanner }
    public struct Request: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let source: Source
        public let remaining: Int
    }
    public struct PageCheck: Identifiable, Hashable, Sendable {
        public let id: UUID
        public let number: Int
        public let total: Int
    }
    /// Keep only the identities. A different route might share a move ID
    /// in a stale projection. A change to the dates alone is harmless.
    struct Destination: Sendable {
        let move, household, origin, arrival: UUID
        init(_ route: MoveProjection) {
            move = route.id
            household = route.householdId
            origin = route.originHomeId
            arrival = route.destinationHomeId
        }

        func matches(_ route: MoveProjection) -> Bool {
            household == route.householdId && move == route.id
                && origin == route.originHomeId && arrival == route.destinationHomeId
        }
    }
    public struct Copy: Sendable {
        public let ticket: UUID
        public let bytes: Data
        public let kind: DocumentKind
        let target: Destination
        public var move: UUID { target.move }
        public var owner: UUID { target.household }
    }
    public enum Phase: Hashable, Sendable {
        case pages, loading(Request), preparing(UUID), checking(PageCheck)
        case ready(UUID), saving(UUID), paused, closed
    }
    public enum Edit { case rotate, earlier, remove }

    nonisolated public let id = UUID()
    private let destination: Destination
    public private(set) var kind: DocumentKind
    public private(set) var phase = Phase.pages
    public private(set) var scan = PaperScan()
    public private(set) var notice: String?
    private var copy: Data?
    public private(set) var picture: CGImage?
    private var suspendedSave = false

    public init?(_ board: MoveBoard, owner: UUID?, kind: DocumentKind) {
        guard board.move.householdId == owner, DocumentKind.allKnown.contains(kind) else { return nil }
        destination = Destination(board.move)
        self.kind = kind
    }

    public func current(_ board: MoveBoard, owner: UUID?) -> Bool {
        phase != .closed && destination.household == owner && destination.matches(board.move)
    }
    public var remaining: Int { PaperScan.maximum - scan.pages.count }
    public var saving: Bool { if case .saving = phase { true } else { false } }

    public func select(_ value: DocumentKind) {
        guard phase == .pages, DocumentKind.allKnown.contains(value) else { return }
        kind = value
    }

    public func start(_ source: Source) -> Request? {
        guard phase == .pages, remaining > 0 else { return nil }
        let request = Request(id: UUID(), source: source, remaining: remaining)
        notice = nil
        phase = .loading(request)
        return request
    }

    public func receive(_ pages: [PaperScan.Page], for request: Request) {
        guard phase == .loading(request) else { return }
        do {
            guard request.source == .scanner || pages.count == 1 else { throw PaperScan.Failure.unreadable }
            try scan.appendBatch(pages)
            phase = .pages
            notice = nil
        } catch { fail(request, error: error) }
    }

    public func fail(_ request: Request, error: Error? = nil) {
        guard phase == .loading(request) else { return }
        phase = .pages
        guard let error, !(error is CancellationError) else { notice = nil; return }
        notice = (error as? PaperScan.Failure)?.errorDescription
            ?? (error as? DocumentCameraIssue)?.errorDescription
            ?? PaperScan.Failure.unreadable.errorDescription
    }

    public func edit(_ change: Edit, page: UUID) {
        guard phase == .pages, scan.pages.contains(where: { $0.id == page }) else { return }
        notice = nil
        switch change {
        case .rotate: scan.rotate(page)
        case .earlier: scan.moveEarlier(page)
        case .remove: scan.remove(page)
        }
    }

    public func prepare() async {
        guard phase == .pages, !scan.pages.isEmpty else { return }
        let job = UUID()
        notice = nil
        phase = .preparing(job)
        do {
            let bytes = try await scan.pdf()
            try Task.checkCancellation()
            guard phase == .preparing(job) else { return }
            copy = bytes
            check(1)
        } catch {
            guard phase == .preparing(job) else { return }
            phase = .pages
            notice = (error as? PaperScan.Failure)?.errorDescription ?? PaperScan.Failure.unreadable.errorDescription
        }
    }

    private func check(_ number: Int) {
        picture = nil
        phase = .checking(PageCheck(id: UUID(), number: number, total: scan.pages.count))
        notice = nil
    }

    public func preview(_ page: PageCheck) -> Data? {
        phase == .checking(page) ? copy : nil
    }

    public func display(_ page: PageCheck) async {
        guard let bytes = preview(page), picture == nil else { return }
        do {
            let rendered = try await PaperScan.preview(bytes, number: page.number, total: page.total)
            try Task.checkCancellation()
            guard phase == .checking(page) else { return }
            picture = rendered
            notice = nil
        } catch {
            guard !Task.isCancelled, phase == .checking(page) else { return }
            notice = PaperScan.Failure.unreadable.errorDescription
        }
    }

    public func confirm(_ page: PageCheck) {
        guard phase == .checking(page), copy != nil, picture != nil else { return }
        picture = nil
        if page.number == page.total { phase = .ready(UUID()) }
        else { check(page.number + 1) }
    }

    public func earlier(_ page: PageCheck) {
        guard phase == .checking(page), page.number > 1 else { return }
        check(page.number - 1)
    }

    public func recheck(_ decision: UUID) {
        guard phase == .ready(decision) else { return }
        check(1)
    }

    public func returnToPages(from screen: Phase) {
        guard phase == screen else { return }
        switch phase {
        case .checking, .ready, .paused, .preparing, .loading:
            copy = nil
            picture = nil
            notice = nil
            phase = .pages
        case .closed, .pages, .saving: return
        }
    }

    /// Called synchronously before the asynchronous write starts. Nothing in
    /// the review can be changed or approved again while this ticket is out.
    public func requestSave(_ decision: UUID, board: MoveBoard, owner: UUID?) throws -> Copy {
        guard phase == .ready(decision), let copy else { throw DocumentImportIssue.changed }
        guard current(board, owner: owner) else {
            close()
            throw DocumentImportIssue.changed
        }
        let ticket = UUID()
        notice = nil
        suspendedSave = false
        phase = .saving(ticket)
        return Copy(ticket: ticket, bytes: copy, kind: kind, target: destination)
    }

    public func saveFailed(_ ticket: UUID, error: Error) {
        guard phase == .saving(ticket) else { return }
        phase = suspendedSave ? .paused : .ready(UUID())
        notice = (error as? DocumentImportIssue ?? .storage).errorDescription
    }

    @discardableResult
    public func saved(_ ticket: UUID) -> Bool {
        guard phase == .saving(ticket) else { return false }
        clear()
        return true
    }

    /// No preview or old authorization survives suspension. Until the user
    /// returns explicitly the page editor is hidden, even on foregrounding.
    /// Leave a submitted write alone so a later success cannot be replayed.
    public func pause() {
        guard phase != .closed, phase != .paused else { return }
        if saving { suspendedSave = true; return }
        copy = nil
        picture = nil
        notice = nil
        phase = scan.pages.isEmpty ? .pages : .paused
    }

    public func resume() {
        guard phase == .paused else { return }
        // A failure while suspended retains the identical bytes for retry.
        if copy != nil { check(1) }
        else { returnToPages(from: .paused) }
    }

    public func close() {
        guard !saving else { return }
        clear()
    }

    private func clear() {
        phase = .closed
        scan = PaperScan()
        copy = nil
        picture = nil
        notice = nil
    }
}
