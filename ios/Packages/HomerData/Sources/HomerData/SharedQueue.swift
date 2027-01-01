import CryptoKit
import Darwin
import Foundation
import HomerDomain

/// One immutable group of provider copies is published by a directory
/// rename. The extension compiles this file and SharePreparation directly,
/// so it shares neither the household store nor any networking client.
public enum SharedQueue {
    public static let appGroupIdentifier = "group.fm.svetim.homer"
    public static let directoryName = "Inbox"
    public static let maxPDFBytes = DocumentSizeLimit.maximumPDFBytes
    public static let messageLifetime: TimeInterval = 7 * 24 * 60 * 60
    static let partialLifetime: TimeInterval = 10 * 60
    private static var manager: FileManager { FileManager.default }

    public struct Entry: Identifiable, Sendable, Hashable {
        public enum Kind: String, Sendable { case pdf, message }
        public let id: URL
        public let kind: Kind
        public var received: Date { stamp.received }
        public var expires: Date? { kind == .message ? received.addingTimeInterval(messageLifetime) : nil }
        public var byteCount: Int { stamp.size }
        fileprivate let batch: URL?
        fileprivate let root: URL
        fileprivate let stamp: Stamp

        fileprivate func current(now: Date) throws -> CheckedFile {
            guard SharedQueue.isDirectory(root), batch.map(SharedQueue.isDirectory) ?? true,
                  expires.map({ now < $0 }) ?? true else { throw MessageInputError.stale }
            let file = try CheckedFile(id, cap: kind == .pdf ? maxPDFBytes : IncomingMessage.stagedLimit)
            guard file.stamp == stamp else { throw MessageInputError.stale }
            return file
        }

        public func open(now: Date = Date()) throws -> Preview {
            let file = try current(now: now)
            let bytes = try file.contents()
            let content: Content
            switch kind {
            case .pdf: content = .pdf(bytes)
            case .message:
                if let message = try? IncomingMessage(temporaryCopy: bytes) { content = .message(message) }
                else { content = .unreadable }
            }
            return .init(entry: self, content: content, digest: fingerprint(bytes))
        }
    }

    public enum Content: Sendable {
        case pdf(Data)
        case message(IncomingMessage)
        case unreadable
    }

    public struct Preview: Sendable {
        public let entry: Entry
        public let content: Content
        public let digest: String

        public func recheck(now: Date = Date()) throws {
            let file = try entry.current(now: now)
            guard try file.digest() == digest else { throw MessageInputError.stale }
        }

        /// The containing app is the only consumer. An extension writes
        /// new UUIDs and cannot append to or replace a published directory.
        public func remove(now: Date = Date()) throws {
            try recheck(now: now)
            try manager.removeItem(at: entry.id)
            if let batch = entry.batch { removeIfEmpty(batch) }
        }
    }

    public static func pending(in root: URL, now: Date = Date()) -> [Entry] {
        guard isDirectory(root) else { return [] }
        var found: [Entry] = []
        func inspect(_ url: URL, batch: URL?) {
            let ext = url.pathExtension.lowercased()
            guard ext == "pdf" || (batch != nil && ext == "hmsg") else { return }
            let kind: Entry.Kind = ext == "pdf" ? .pdf : .message
            guard let stamp = try? Stamp.regular(at: url), stamp.size >= 0,
                  stamp.size <= (kind == .pdf ? maxPDFBytes : IncomingMessage.stagedLimit) else { return }
            let entry = Entry(id: url, kind: kind, batch: batch, root: root, stamp: stamp)
            if let expires = entry.expires, now >= expires {
                try? manager.removeItem(at: url)
            } else { found.append(entry) }
        }

        for item in directoryContents(root) {
            let name = item.lastPathComponent
            if name.hasPrefix(".tmp-") {
                if let modified = try? item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                   modified.addingTimeInterval(partialLifetime) <= now {
                    try? manager.removeItem(at: item)
                }
                continue
            }
            guard !name.hasPrefix(".") else { continue }
            if item.pathExtension == "share", UUID(uuidString: item.deletingPathExtension().lastPathComponent) != nil,
               isDirectory(item) {
                for member in directoryContents(item) where !member.lastPathComponent.hasPrefix(".") {
                    inspect(member, batch: item)
                }
                removeIfEmpty(item)
            } else { inspect(item, batch: nil) } // upgrades with an older PDF waiting
        }
        return found.sorted { ($0.received, $0.id.path) < ($1.received, $1.id.path) }
    }

    private static func fingerprint(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func directoryContents(_ url: URL) -> [URL] {
        (try? manager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
    }

    static func isDirectory(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        var info = stat()
        var path = url.path
        while path.count > 1 && path.last == "/" { path.removeLast() }
        return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFDIR
    }

    // rmdir never recursively removes a sibling from an unexpected batch.
    private static func removeIfEmpty(_ url: URL) { _ = rmdir(url.path) }

    struct Stamp: Sendable, Hashable {
        let device: dev_t
        let inode: ino_t
        let size: Int
        let seconds: Int
        let nanos: Int
        let received: Date

        static func regular(at url: URL) throws -> Self {
            guard url.isFileURL else { throw ShareError.unsupported }
            var metadata = stat()
            guard lstat(url.path, &metadata) == 0 else { throw MessageInputError.stale }
            return try Self(metadata)
        }

        init(_ info: stat, allowLinks: Bool = false) throws {
            guard (info.st_mode & S_IFMT) == S_IFREG, info.st_size >= 0, allowLinks || info.st_nlink == 1
            else { throw ShareError.unsupported }
            device = info.st_dev
            inode = info.st_ino
            size = Int(info.st_size)
            seconds = info.st_mtimespec.tv_sec
            nanos = info.st_mtimespec.tv_nsec
            received = Date(timeIntervalSince1970: Double(seconds) + Double(nanos) / 1_000_000_000)
        }
    }

    /// Only use a regular descriptor for all size checks and IO. Bound
    /// streamed reads independently of metadata, including growing files.
    final class CheckedFile {
        let stamp: Stamp
        private let input: FileHandle
        private let allowLinks: Bool
        private let cap: Int

        init(_ source: URL, cap: Int, provider: Bool = false) throws {
            guard source.isFileURL else { throw ShareError.unsupported }
            let fd = Darwin.open(source.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard fd >= 0 else { throw ShareError.unavailable }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            var info = stat()
            guard fstat(fd, &info) == 0 else { throw ShareError.unavailable }
            let stamp = try Stamp(info, allowLinks: provider)
            guard stamp.size <= cap else { throw ShareError.limit }
            input = handle
            self.stamp = stamp
            self.cap = cap
            allowLinks = provider
        }

        private func eachChunk(_ handle: (Data) throws -> Void) throws {
            var total = 0
            while let data = try input.read(upToCount: 64 * 1024), !data.isEmpty {
                total += data.count
                guard total <= cap, total <= stamp.size else { throw ShareError.limit }
                try handle(data)
            }
            var info = stat()
            guard total == stamp.size, fstat(input.fileDescriptor, &info) == 0,
                  try Stamp(info, allowLinks: allowLinks) == stamp else { throw MessageInputError.stale }
        }

        func contents() throws -> Data {
            var data = Data()
            data.reserveCapacity(stamp.size)
            try eachChunk { data.append($0) }
            return data
        }

        func copyPDF(to url: URL) throws {
            let output = try FileHandle(forWritingTo: url)
            defer { try? output.close() }
            var header = Data()
            try eachChunk { chunk in
                if header.count < 5 { header.append(chunk.prefix(5 - header.count)) }
                try output.write(contentsOf: chunk)
            }
            guard header == Data("%PDF-".utf8) else { throw ShareError.pdf }
            try output.synchronize()
        }

        func digest() throws -> String {
            var hash = SHA256()
            try eachChunk { hash.update(data: $0) }
            return hash.finalize().map { String(format: "%02x", $0) }.joined()
        }
    }
}
