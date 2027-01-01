import Foundation
import HomerDomain
import Observation

public enum CustodyFilter: CaseIterable, Identifiable, Sendable {
    case all, review, unlinked, files, pending
    public var id: Self { self }
    public var label: String {
        switch self {
        case .all: "All entries"
        case .review: "Needs review"
        case .unlinked: "No original link"
        case .files: "Saved files"
        case .pending: "Without server time"
        }
    }
}

/// Open only while a household member is looking at this move's checks.
/// An old completion, an old copy action and a file list from another
/// household must all become unusable as soon as the selection changes.
@MainActor @Observable public final class CustodySession {
    public let move: UUID
    public let household: UUID
    public private(set) var current: CustodyTrail?
    public private(set) var report: CustodyFileReport?
    public private(set) var change: String?
    public private(set) var unavailable = false
    public private(set) var request: UUID?
    public private(set) var progress = 0
    public private(set) var copied = false
    public private(set) var copying = false
    public var filter = CustodyFilter.all
    public var input = ""
    private var identity = UUID()

    public init(move: UUID, household: UUID) {
        self.move = move
        self.household = household
    }

    public var comparison: ReceiptComparison { current?.compare(input) ?? .unavailable }
    public var entries: [CustodyTrail.Entry] {
        guard let current else { return [] }
        switch filter {
        case .all: return current.entries
        case .review: return current.entries.filter { $0.status.concerns || needsFileReview($0) }
        case .files: return current.entries.filter { $0.file != nil }
        case .pending: return current.entries.filter { $0.recordedAt == nil }
        case .unlinked: return current.entries.filter { $0.status == .unlinked }
        }
    }
    public func result(_ entry: CustodyTrail.Entry) -> CustodyFileStatus? {
        guard let current else { return nil }
        return report?.result(entry, in: current)
    }
    private func needsFileReview(_ entry: CustodyTrail.Entry) -> Bool {
        if let status = result(entry) { return status != .matches }
        return false
    }

    public func observe(_ store: HouseholdStore) async {
        close()
        let token = identity
        do {
            for try await value in store.observeCustody(move: move, household: household) {
                guard !Task.isCancelled, token == identity else { return }
                receive(value)
            }
        } catch {
            guard !Task.isCancelled, token == identity else { return }
            close()
            unavailable = true
        }
    }

    func receive(_ value: CustodyTrail) {
        guard value.move == move, value.household == household else {
            close()
            unavailable = true
            return
        }
        if let current, current.reference != value.reference {
            stopChecking()
            report = nil
            change = "The record changed. Check the new reference and run any file checks again."
            copied = false
        }
        current = value
        unavailable = false
    }

    /// Validate at the point of disclosure too. Never read a pasteboard.
    /// The presenting app alone knows how to copy the single string.
    public func copyReference(in store: HouseholdStore, write: (String) -> Void) async {
        guard let current, let code = current.reference, !copying else { return }
        let token = identity
        copying = true
        copied = false
        let latest = try? await store.currentCustody(move: move, household: household)
        guard token == identity else { return }
        copying = false
        guard !Task.isCancelled else { return }
        guard let latest else {
            close()
            unavailable = true
            return
        }
        guard self.current?.reference == code, latest.reference == code else {
            if self.current?.reference == code { receive(latest) }
            change = "The record changed. Review it before copying a reference."
            return
        }
        write(code)
        copied = true
    }

    public func startChecking() {
        guard let current, !current.files.isEmpty, request == nil else { return }
        change = nil
        progress = 0
        report = nil
        request = UUID()
    }
    public func stopChecking() {
        request = nil
        progress = 0
    }

    public func check(_ id: UUID, store: HouseholdStore, captures: CaptureBlobStore, documents: DocumentBlobStore) async
    {
        guard id == request, let current else { return }
        do {
            let result = try await CustodyFileReport.check(
                current, store: store, captures: captures, documents: documents
            ) { [weak self] count, _ in
                await self?.advance(count, id: id)
            }
            guard id == request else { return }
            stopChecking()
            guard !Task.isCancelled, let latest = self.current, result.applies(to: latest) else { return }
            report = result
        } catch {
            guard id == request else { return }
            stopChecking()
            if !Task.isCancelled {
                change = "The check stopped. Reopen this record and make sure the move and files are still available."
            }
        }
    }
    private func advance(_ count: Int, id: UUID) { if id == request { progress = count } }

    public func close() {
        identity = UUID()
        stopChecking()
        current = nil
        report = nil
        input = ""
        copied = false
        copying = false
        unavailable = false
        change = nil
        filter = .all
    }
}

extension HouseholdStore {
    @concurrent func currentCustody(move: UUID, household: UUID) async throws -> CustodyTrail {
        try custodyTrail(move: move, household: household)
    }
}
