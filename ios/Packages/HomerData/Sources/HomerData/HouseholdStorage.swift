import Foundation

/// A real app session either opens all three durable stores or doesn't start.
/// A temporary store would lose some or all of a person's evidence on relaunch.
public struct HouseholdStorage: Sendable {
    public let store: HouseholdStore
    public let captures: CaptureBlobStore
    public let documents: DocumentBlobStore

    public enum Failure: Error, Equatable {
        case conflictingFiles
        case unreadableDirectory
        case finishingSwitch
    }

    public init(root: URL, keyStore: any HouseholdKeyStoring) throws {
        let files = FileManager.default
        let directory = root.appendingPathComponent("HouseholdDatabase", isDirectory: true)
        let photos = root.appendingPathComponent("CaptureBlobs", isDirectory: true)
        let papers = root.appendingPathComponent("DocumentBlobs", isDirectory: true)
        for var folder in [directory, photos, papers] {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            let attributes = try files.attributesOfItem(atPath: folder.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory else { throw Failure.unreadableDirectory }
            #if os(iOS)
            // Set this before opening or moving files, including SQLite sidecars.
            // Failure must be visible before any new household data is accepted.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try files.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: folder.path)
            #endif
        }
        let target = directory.appendingPathComponent("household.sqlite").path
        try HouseholdStore.migrateLegacyDatabaseIfNeeded(
            fromLegacyPath: root.appendingPathComponent("household.sqlite").path, toNewPath: target
        )
        captures = try CaptureBlobStore(directory: photos, keyStore: keyStore)
        documents = try DocumentBlobStore(directory: papers, keyStore: keyStore)
        store = try HouseholdStore(path: target)
        if let previous = try store.pendingSwitch() {
            do {
                try store.finishSwitch(from: previous, captures: captures, documents: documents, keys: keyStore)
            } catch {
                throw Failure.finishingSwitch
            }
        }
        try store.recoverGuidedFiles(captures)
        try store.recoverPreparedPDFs(documents)
    }
}

extension HouseholdStore {
    /// Move a closed legacy SQLite database, its WAL and any journal before
    /// opening the database. Only an explicit manifest permits resuming a split
    /// move. A pre-existing file at both paths is ambiguous and must be kept.
    public static func migrateLegacyDatabaseIfNeeded(fromLegacyPath source: String, toNewPath target: String) throws {
        let files = FileManager.default
        let old = URL(fileURLWithPath: source)
        let new = URL(fileURLWithPath: target)
        let directory = new.deletingLastPathComponent()
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        let order = ["-wal", "-shm", "-journal", ""]
        let marker = directory.appendingPathComponent("sqlite-move.json")
        let conflict = HouseholdStorage.Failure.conflictingFiles

        // A failed read of protected data is never interpreted as an empty directory.
        func contents(_ base: URL) throws -> Set<String> {
            Set(try files.contentsOfDirectory(atPath: base.deletingLastPathComponent().path))
        }
        func requireFile(_ path: String) throws {
            let attributes = try files.attributesOfItem(atPath: path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { throw conflict }
        }
        let before = try contents(old)
        let after = try contents(new)
        let remaining = Set(order.filter { before.contains(old.lastPathComponent + $0) })
        let present = Set(order.filter { after.contains(new.lastPathComponent + $0) })
        for suffix in remaining { try requireFile(source + suffix) }
        for suffix in present { try requireFile(target + suffix) }

        if after.contains(marker.lastPathComponent) {
            try requireFile(marker.path)
            let recorded = try JSONDecoder().decode([String].self, from: Data(contentsOf: marker))
            guard recorded.last == "", recorded == order.filter({ remaining.contains($0) || present.contains($0) }),
                  remaining.isDisjoint(with: present) else { throw conflict }
        } else {
            if remaining.isEmpty {
                guard present.isEmpty || present.contains("") else { throw conflict }
                return
            }
            guard present.isEmpty, remaining.contains("") else { throw conflict }
            let manifest = try JSONEncoder().encode(order.filter { remaining.contains($0) })
            try manifest.write(to: marker, options: .atomic)
        }
        for suffix in order where remaining.contains(suffix) {
            try files.moveItem(atPath: source + suffix, toPath: target + suffix)
        }
        try files.removeItem(at: marker)
    }
}
