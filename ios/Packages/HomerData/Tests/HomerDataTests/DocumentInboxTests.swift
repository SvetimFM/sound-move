import Foundation
import Testing

@testable import HomerData

private func makeTempInbox() -> URL {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}


@Test func sharedFilesWaitForAReviewedChoiceAcrossMoves() {
    let files = ["a.pdf", "b.pdf"].map { URL(fileURLWithPath: "/example/" + $0) }
    let digest = String(repeating: "f", count: 64)
    func eligible(_ n: Int, _ file: URL? = nil, _ hash: String? = nil) -> [URL] {
        DocumentInbox.candidates(files, moveCount: n, file: file, sha256: hash)
    }
    #expect(eligible(0).isEmpty)
    #expect(eligible(1).isEmpty)
    #expect(eligible(1, files[0], digest) == [files[0]])
    #expect(eligible(2).isEmpty)
    #expect(eligible(2, files[1]).isEmpty)
    #expect(eligible(2, files[1], digest) == [files[1]])
    #expect(eligible(2, files[1], "wrong").isEmpty)
    #expect(eligible(2, URL(fileURLWithPath: "/elsewhere/b.pdf"), digest).isEmpty)
    #expect(eligible(2, nil, digest).isEmpty)
}

@Test func pendingFilesListsOnlyPdfsOldestFirst() throws {
    let inbox = makeTempInbox()
    let older = inbox.appendingPathComponent("older.pdf")
    let newer = inbox.appendingPathComponent("newer.pdf")
    let ignored = inbox.appendingPathComponent("not-a-pdf.txt")
    try Data("older".utf8).write(to: older)
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1000)], ofItemAtPath: older.path)
    try Data("newer".utf8).write(to: newer)
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 2000)], ofItemAtPath: newer.path)
    try Data("ignored".utf8).write(to: ignored)

    let pending = DocumentInbox.pendingFiles(in: inbox)
    #expect(pending.map(\.lastPathComponent) == ["older.pdf", "newer.pdf"])
}

@Test func pendingFilesIsEmptyForAFreshOrMissingDirectory() {
    let neverCreated = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    #expect(DocumentInbox.pendingFiles(in: neverCreated).isEmpty)
}

@Test func consumeRemovesTheFile() throws {
    let inbox = makeTempInbox()
    let file = inbox.appendingPathComponent("quote.pdf")
    try Data("quote".utf8).write(to: file)

    try DocumentInbox.consume(file)
    #expect(!FileManager.default.fileExists(atPath: file.path))
}

// MARK: - Fix round 1 item B7: skip non-regular files and symlinks

@Test func pendingFilesSkipsASymlinkEvenWhenItPointsAtARealPdf() throws {
    let inbox = makeTempInbox()
    let real = inbox.appendingPathComponent("real.pdf")
    try Data("real pdf bytes".utf8).write(to: real)
    let symlink = inbox.appendingPathComponent("symlink.pdf")
    try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: real)

    let pending = DocumentInbox.pendingFiles(in: inbox)
    #expect(pending.map(\.lastPathComponent) == ["real.pdf"])
}

// MARK: - Fix round 1 item B8: a 50 MB file cap before import

@Test func pendingFilesExcludesAFileOverTheSizeCapButLeavesItInPlace() throws {
    let inbox = makeTempInbox()
    let oversized = inbox.appendingPathComponent("huge.pdf")
    try Data(count: DocumentInbox.maxFileSizeBytes + 1).write(to: oversized)
    let normal = inbox.appendingPathComponent("normal.pdf")
    try Data("normal pdf bytes".utf8).write(to: normal)

    let pending = DocumentInbox.pendingFiles(in: inbox)
    #expect(pending.map(\.lastPathComponent) == ["normal.pdf"])
    // Never deleted or consumed just for being oversized - item 8: "keep it".
    #expect(FileManager.default.fileExists(atPath: oversized.path))
}

@Test func exceedsMaxFileSizeIsExclusiveAtTheBoundary() {
    #expect(!DocumentInbox.exceedsMaxFileSize(byteCount: DocumentInbox.maxFileSizeBytes))
    #expect(DocumentInbox.exceedsMaxFileSize(byteCount: DocumentInbox.maxFileSizeBytes + 1))
}

// MARK: - Fix round 1 item B7: atomic write into the inbox (the share extension's own spec)

@Test func writeIntoInboxLeavesOnlyTheFinalFileNeverATempOne() throws {
    let inbox = makeTempInbox()
    let destination = try DocumentInbox.writeIntoInbox(Data("pdf bytes".utf8), directory: inbox)

    #expect(FileManager.default.fileExists(atPath: destination.path))
    #expect(try Data(contentsOf: destination) == Data("pdf bytes".utf8))

    let allFiles = try FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)
    // Only the final file - no ".tmp-..." name left behind.
    #expect(allFiles.count == 1)
    #expect(!allFiles[0].lastPathComponent.hasPrefix(".tmp-"))
}

@Test func writeIntoInboxProducesAFileThatPendingFilesLists() throws {
    let inbox = makeTempInbox()
    _ = try DocumentInbox.writeIntoInbox(Data("pdf bytes".utf8), directory: inbox)
    #expect(DocumentInbox.pendingFiles(in: inbox).count == 1)
}

@Test func writeIntoInboxGivesEachCallItsOwnFreshName() throws {
    let inbox = makeTempInbox()
    let first = try DocumentInbox.writeIntoInbox(Data("one".utf8), directory: inbox)
    let second = try DocumentInbox.writeIntoInbox(Data("two".utf8), directory: inbox)
    #expect(first != second)
    #expect(DocumentInbox.pendingFiles(in: inbox).count == 2)
}

// MARK: - Fix round 2 item 4: inbox hygiene

/// `pendingFiles` ignores a `.tmp-*` file outright (it is hidden, by construction, and also
/// explicitly name-filtered) - never treats a write still in progress (or one that crashed
/// partway through) as a legitimate pending import.
@Test func pendingFilesNeverListsATmpFileEvenIfItHasAPdfExtension() throws {
    let inbox = makeTempInbox()
    let stray = inbox.appendingPathComponent(".tmp-abc123.pdf")
    try Data("partial write".utf8).write(to: stray)
    let real = inbox.appendingPathComponent("real.pdf")
    try Data("real pdf bytes".utf8).write(to: real)

    #expect(DocumentInbox.pendingFiles(in: inbox).map(\.lastPathComponent) == ["real.pdf"])
}

/// A `.tmp-*` file older than `staleTempFileAge` is a stray left by a write that never completed
/// its atomic rename (a crash or termination between the write and the rename) - swept away on
/// the next scan rather than left to accumulate forever.
@Test func sweepStaleTempFilesRemovesATmpFileOlderThanTheThreshold() throws {
    let inbox = makeTempInbox()
    let stale = inbox.appendingPathComponent(".tmp-stale.pdf")
    try Data("partial write".utf8).write(to: stale)
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: stale.path)

    DocumentInbox.sweepStaleTempFiles(in: inbox, olderThan: DocumentInbox.staleTempFileAge)
    #expect(!FileManager.default.fileExists(atPath: stale.path))
}

/// A `.tmp-*` file younger than the threshold is still mid-write (or was just renamed into place
/// moments ago) - never swept just for being hidden/temp-named.
@Test func sweepStaleTempFilesLeavesARecentTmpFileAlone() throws {
    let inbox = makeTempInbox()
    let recent = inbox.appendingPathComponent(".tmp-recent.pdf")
    try Data("in progress".utf8).write(to: recent)

    DocumentInbox.sweepStaleTempFiles(in: inbox, olderThan: DocumentInbox.staleTempFileAge)
    #expect(FileManager.default.fileExists(atPath: recent.path))
}

/// `pendingFiles` itself triggers the sweep as part of every scan - a stale temp file is gone
/// after calling it, with no separate sweep call needed.
@Test func pendingFilesSweepsAStaleTempFileAsASideEffect() throws {
    let inbox = makeTempInbox()
    let stale = inbox.appendingPathComponent(".tmp-stale.pdf")
    try Data("partial write".utf8).write(to: stale)
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: stale.path)

    _ = DocumentInbox.pendingFiles(in: inbox)
    #expect(!FileManager.default.fileExists(atPath: stale.path))
}

/// Fix round 2 item 4: the Inbox directory is marked `isExcludedFromBackup` - nothing in it is
/// durable (a successful import re-encrypts and persists its own copy elsewhere; a pending one is
/// retried from the original share, not from a backup).
@Test func writeIntoInboxExcludesTheDirectoryFromBackup() throws {
    let inbox = makeTempInbox()
    _ = try DocumentInbox.writeIntoInbox(Data("pdf bytes".utf8), directory: inbox)

    let resourceValues = try inbox.resourceValues(forKeys: [.isExcludedFromBackupKey])
    #expect(resourceValues.isExcludedFromBackup == true)
}
