import Foundation
import HomerDomain

/// A dated local result. Only the original, unchanged selection can use
/// these statuses. A match makes no claim about a backup or PDF validity.
public struct OfflineReport: Sendable {
    public let checkedAt: Date
    fileprivate let files: [OriginalFile]
    fileprivate let indices: [OriginalFile.ID: Int]
    fileprivate let household: UUID
    fileprivate let move: UUID
    fileprivate let statuses: [OriginalFile.ID: CustodyFileStatus]
    fileprivate let stamps: [OriginalFile.ID: ProtectedBlob.Position]

    public var count: Int { files.count }
    public var available: Int { statuses.values.count { $0 == .matches } }
    public var summary: String {
        if files.isEmpty { return "No saved files for this move" }
        if files.count == 1 { return available == 1 ? "1 file matched" : "1 file needs attention" }
        return "\(available) of \(count) files matched"
    }
    public func applies(to list: OfflineList) -> Bool {
        household == list.household && move == list.move && files == list.files
    }
    public func result(for file: OriginalFile) -> CustodyFileStatus? {
        guard let index = indices[file.id], files[index] == file else { return nil }
        return statuses[file.id]
    }
}

extension FileRecovery {
    /// Recheck the live board on both sides of a bounded, sequential walk.
    /// Read the stamps as a group before *any* file is examined, so that
    /// changing a later entry during the check also invalidates that entry.
    @concurrent public func check(
        _ list: OfflineList,
        progress: @Sendable (Int, Int) async -> Void = { _, _ in }
    ) async throws -> OfflineReport {
        let files = list.files
        func validate() throws {
            try checkActive()
            guard try store.offlineList(move: list.move, household: list.household).files == files else {
                throw FileRecoveryError.changed
            }
        }
        try validate()
        var stamps = [OriginalFile.ID: ProtectedBlob.Position]()
        for file in files {
            try checkActive()
            guard stamps.updateValue(local(file).position, forKey: file.id) == nil else {
                throw FileRecoveryError.changed
            }
        }
        let initial = files.isEmpty ? nil : try? keys.loadKey(householdId: list.household)
        var statuses = [OriginalFile.ID: CustodyFileStatus]()
        for file in files {
            try checkActive()
            statuses[file.id] = autoreleasepool {
                file.supported ? BlobDescriptor(file).check(url: local(file).url, keys: keys) : .unreadable
            }
            await progress(statuses.count, files.count)
        }
        try validate()
        let final = files.isEmpty ? nil : try? keys.loadKey(householdId: list.household)
        for file in files {
            try checkActive()
            if local(file).position != stamps[file.id] {
                statuses[file.id] = .changed
            } else if statuses[file.id] == .matches, initial == nil || initial != final {
                statuses[file.id] = .locked
            }
        }
        try checkActive()
        return OfflineReport(
            checkedAt: Date(), files: files,
            indices: Dictionary(uniqueKeysWithValues: files.enumerated().map { ($0.element.id, $0.offset) }),
            household: list.household, move: list.move,
            statuses: statuses, stamps: stamps)
    }

    /// A quick foreground recheck for a changed receipt or local file.
    /// Full authentication belongs to the explicit Check action above.
    @concurrent public func unchanged(_ report: OfflineReport) async -> Bool {
        do {
            try checkActive()
            let list = try store.offlineList(move: report.move, household: report.household)
            guard report.applies(to: list) else { return false }
            for file in report.files {
                try checkActive()
                if local(file).position != report.stamps[file.id] { return false }
            }
            return true
        } catch { return false }
    }
}
