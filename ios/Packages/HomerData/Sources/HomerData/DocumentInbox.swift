import Foundation

/// Legacy flat-PDF inbox compatibility and the common document size limit.
/// App Group handoffs and removals use SharedQueue.Entry and Preview so
/// neither a URL alone nor a content digest alone can authorize an import.
public enum DocumentInbox {
    public static let maxFileSizeBytes = SharedQueue.maxPDFBytes

    public static func exceedsMaxFileSize(byteCount: Int) -> Bool {
        byteCount > maxFileSizeBytes
    }

    /// Read a user-selected file on a background executor. Providers can
    /// change a file between the metadata check and the last byte. Enforce
    /// the size cap during the read, even for unknown or stale file sizes.
    public static func readSelection(_ url: URL) async throws -> Data {
        try Task.checkCancellation()
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let metadata = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard metadata.isRegularFile == true else { throw CocoaError(.fileReadInvalidFileName) }
        guard !exceedsMaxFileSize(byteCount: metadata.fileSize ?? 0) else {
            throw DocumentTextExtractor.ExtractionError.tooLong
        }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var bytes = Data()
        while let data = try input.read(upToCount: min(65_536, maxFileSizeBytes + 1 - bytes.count)),
              !data.isEmpty {
            try Task.checkCancellation()
            guard !exceedsMaxFileSize(byteCount: bytes.count + data.count) else {
                throw DocumentTextExtractor.ExtractionError.tooLong
            }
            bytes.append(data)
        }
        guard !bytes.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return bytes
    }

    public static let staleTempFileAge = SharedQueue.partialLifetime

    /// Even a single-move household has to review one exact copy.
    public static func candidates(_ pending: [URL], moveCount: Int, file: URL?, sha256: String?) -> [URL] {
        guard moveCount > 0, let file, pending.contains(file), let sha256,
              sha256.utf8.count == 64, sha256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { return [] }
        return [file]
    }

    public static func pendingFiles(in directory: URL) -> [URL] {
        SharedQueue.pending(in: directory).filter { $0.kind == .pdf }.map(\.id)
    }

    /// Fix round 2 item 4: deletes every `.tmp-*` file in `directory` whose modification date is
    /// older than `staleTempFileAge` - a stray left by a write that never completed its atomic
    /// rename (a crash or termination between the write and the rename in `writeIntoInbox`/
    /// `ShareViewController.copyIntoInbox`). Scans with hidden files *included* (unlike
    /// `pendingFiles`'s own listing) since a `.tmp-*` name is itself hidden by convention.
    static func sweepStaleTempFiles(in directory: URL, olderThan maxAge: TimeInterval = staleTempFileAge) {
        guard
            let files = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.contentModificationDateKey],
            )
        else {
            return
        }
        let cutoff = Date().addingTimeInterval(-maxAge)
        for file in files where file.lastPathComponent.hasPrefix(".tmp-") {
            guard modificationDate(of: file) < cutoff else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    /// Fix round 2 item 4 ("mark the Inbox isExcludedFromBackup"): the inbox only ever holds a
    /// transient copy of whatever the share extension dropped - `AppEnvironment` re-encrypts and
    /// persists its own durable copy (`DocumentBlobStore`) the moment an import succeeds, and a
    /// failed/pending one is retried from the original share, not from an iCloud/iTunes backup -
    /// so there is nothing in this directory a backup should ever need to preserve. Idempotent
    /// and safe to call on every write; `var` (not `let`) is required for `setResourceValue` to
    /// mutate the URL's own cached resource values.
    private static func markExcludedFromBackup(_ directory: URL) {
        var directory = directory
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? directory.setResourceValues(resourceValues)
    }

    /// Compatibility writer for the older, flat inbox layout. New shares
    /// use SharePreparation and never publish part of a selection.
    @discardableResult
    public static func writeIntoInbox(_ data: Data, directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        markExcludedFromBackup(directory)
        let finalName = UUID().uuidString
        let tempURL = directory.appendingPathComponent(".tmp-\(finalName)").appendingPathExtension("pdf")
        let destinationURL = directory.appendingPathComponent(finalName).appendingPathExtension("pdf")
        do {
            try data.write(to: tempURL, options: [.completeFileProtection])
            try FileManager.default.moveItem(at: tempURL, to: destinationURL)
            return destinationURL
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            throw error
        }
    }

    /// Removes a file from the inbox. Callers must only call this *after* the import it
    /// represents (copying the bytes into `DocumentBlobStore`, committing `document.received`)
    /// has fully succeeded - a crash or termination mid-import leaves the file in place, so the
    /// next launch's scan retries it rather than losing it.
    public static func consume(_ url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }

    private static func modificationDate(of url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
    }
}
