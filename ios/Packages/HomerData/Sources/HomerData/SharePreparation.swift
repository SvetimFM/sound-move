import Foundation
import HomerDomain
import Synchronization
import UniformTypeIdentifiers

public enum ShareError: LocalizedError, Equatable {
    case unsupported, limit, count, pdf, unavailable, interrupted

    public var errorDescription: String? {
        switch self {
        case .unsupported: "Select PDF files, plain text or email with a plain text body."
        case .limit: "Share smaller selections. Each PDF can be up to 50 MB, each email 1 MB and each text 40 KB. The whole selection can be up to 60 MB."
        case .count: "Select one to ten items at a time."
        case .pdf: "This file doesn’t start with a PDF header. Try a fresh copy from the source."
        case .unavailable: "Couldn’t read or protect these copies. Check available space and try again."
        case .interrupted: "These copies are no longer available. Share them again."
        }
    }
}

/// One provider can vend several representations of the same item.
/// Prefer its original PDF, then email, then a plain text selection.
public enum ShareFormat: CaseIterable, Sendable {
    case pdf, email, text

    public static func choose(_ registered: [String]) -> (format: Self, identifier: String)? {
        let accepted = registered.prefix(64).filter { $0.utf8.count <= 255 }
        let groups: [(Self, UTType, [String])] = [
            (.pdf, .pdf, []), (.email, .emailMessage, ["com.apple.mail.email"]),
            (.text, .utf8PlainText, []),
            (.text, .plainText, ["public.utf16-plain-text", "public.utf16-external-plain-text"])
        ]
        for (format, type, aliases) in groups {
            if let value = accepted.first(where: { $0 == type.identifier || aliases.contains($0) ||
                UTType($0)?.conforms(to: type) == true }) { return (format, value) }
        }
        return nil
    }

    public static var fileTypes: [UTType] {
        [.plainText, .emailMessage] + [UTType(filenameExtension: "eml"), UTType(filenameExtension: "txt")].compactMap { $0 }
    }

    public static func readSelectedFile(_ file: URL) throws -> IncomingMessage {
        let kind = try file.resourceValues(forKeys: [.contentTypeKey]).contentType
        let ext = file.pathExtension.lowercased()
        if ext == "eml" { return try ShareFormat.email.readSelection(at: file) }
        guard let format = kind.flatMap({ choose([$0.identifier])?.format }) ?? (ext == "txt" ? .text : nil)
        else { throw ShareError.unsupported }
        return try format.readSelection(at: file, identifier: kind?.identifier)
    }

    public func readSelection(at url: URL, identifier: String? = nil) throws -> IncomingMessage {
        guard self != .pdf else { throw ShareError.unsupported }
        let file = try SharedQueue.CheckedFile(url, cap: byteLimit, provider: true)
        let bytes = try file.contents()
        return try selection(bytes, identifier: identifier)
    }

    func selection(_ input: Data, identifier: String?) throws -> IncomingMessage {
        if self == .email { return try IncomingMessage(email: input) }
        guard self == .text else { throw ShareError.unsupported }
        // A provider may omit the byte-order mark on an explicitly typed
        // UTF-16 representation. Never guess from untyped binary data.
        if !input.starts(with: [255, 254]) && !input.starts(with: [254, 255]) {
            if identifier == "public.utf16-external-plain-text" {
                return try IncomingMessage(sharedText: Data([254, 255]) + input)
            }
            if identifier == "public.utf16-plain-text" {
                #if _endian(little)
                return try IncomingMessage(sharedText: Data([255, 254]) + input)
                #else
                return try IncomingMessage(sharedText: Data([254, 255]) + input)
                #endif
            }
        }
        return try IncomingMessage(sharedText: input)
    }

    var byteLimit: Int {
        switch self {
        case .pdf: SharedQueue.maxPDFBytes
        case .email: MessageBody.emailLimit
        case .text: MessageBody.sourceTextLimit
        }
    }
}

/// Stages an all-or-none batch outside the visible queue. No original
/// filename or raw selection is written by this code. The OS owns each
/// provider URL and reclaims it after the load callback returns.
public final class SharePreparation: Sendable {
    public enum Summary: Sendable, Equatable {
        case pdf(byteCount: Int)
        case message(IncomingMessage)
    }

    public static let maximumItems = 10
    public static let maximumBytes = 60 * 1024 * 1024
    private let directory: URL
    private let final: URL
    private let expected: Int
    private struct Batch {
        var published = false
        var cancelled = false
        var count = 0
        var used = 0
        var files = [URL: SharedQueue.Stamp]()
    }
    private let state = Mutex(Batch())

    public init(root: URL, count: Int) throws {
        guard (1...Self.maximumItems).contains(count) else { throw ShareError.count }
        let manager = FileManager.default
        let name = UUID().uuidString
        expected = count
        final = root.appendingPathComponent(name + ".share", isDirectory: true)
        directory = root.appendingPathComponent(".tmp-" + name, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        guard SharedQueue.isDirectory(root) else { throw ShareError.unavailable }
        #if os(iOS)
        var target = root
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try target.setResourceValues(flags)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false,
                                    attributes: [.protectionKey: FileProtectionType.complete])
        #else
        try manager.createDirectory(at: directory, withIntermediateDirectories: false,
                                    attributes: [.posixPermissions: 0o700])
        #endif
    }

    deinit { cancel() }

    public func cancel() {
        state.withLock { batch in
            guard !batch.published else { return }
            batch.cancelled = true
            try? FileManager.default.removeItem(at: directory)
        }
    }

    public func publish() throws {
        try state.withLock { batch in
            guard !batch.cancelled, !batch.published, batch.count == expected,
                  batch.files.count == expected, SharedQueue.isDirectory(directory) else { throw ShareError.interrupted }
            let members = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            guard members.count == expected else { throw ShareError.interrupted }
            for (path, stamp) in batch.files {
                guard try SharedQueue.Stamp.regular(at: path) == stamp else { throw ShareError.interrupted }
            }
            try FileManager.default.moveItem(at: directory, to: final)
            batch.published = true
        }
    }

    public func add(file: URL, format: ShareFormat, identifier: String? = nil) throws -> Summary {
        try add { available, url in
            let input = try SharedQueue.CheckedFile(file, cap: min(available, format.byteLimit), provider: true)
            if format == .pdf {
                let destination = url.appendingPathExtension("pdf")
                #if os(iOS)
                let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
                #else
                let attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
                #endif
                guard FileManager.default.createFile(atPath: destination.path, contents: nil, attributes: attributes)
                else { throw ShareError.unavailable }
                try input.copyPDF(to: destination)
                return (destination, input.stamp.size, .pdf(byteCount: input.stamp.size))
            }
            let bytes = try input.contents()
            let selection = try format.selection(bytes, identifier: identifier)
            let messageURL = try Self.write(selection, at: url)
            return (messageURL, input.stamp.size, .message(selection))
        }
    }

    public func add(text: String) throws -> Summary {
        try add { available, url in
            guard text.utf8.prefix(MessageBody.textLimit + 1).count <= min(available, MessageBody.textLimit)
            else { throw ShareError.limit }
            let selection = try IncomingMessage(sharedText: Data(text.utf8))
            return (try Self.write(selection, at: url), text.utf8.count, .message(selection))
        }
    }

    private static func write(_ message: IncomingMessage, at url: URL) throws -> URL {
        let data = try message.temporaryCopy()
        let destination = url.appendingPathExtension("hmsg")
        try data.write(to: destination, options: [.completeFileProtection, .withoutOverwriting])
        return destination
    }

    private func add(_ prepare: (Int, URL) throws -> (URL, Int, Summary)) throws -> Summary {
        try state.withLock { batch in
            guard !batch.cancelled, !batch.published else { throw ShareError.interrupted }
            do {
                guard batch.count < expected else { throw ShareError.count }
                guard SharedQueue.isDirectory(directory) else { throw ShareError.interrupted }
                let name = String(format: "%02d", batch.count) + "-" + UUID().uuidString
                let (path, bytes, summary) = try prepare(Self.maximumBytes - batch.used,
                                                         directory.appendingPathComponent(name))
                batch.files[path] = try SharedQueue.Stamp.regular(at: path)
                batch.used += bytes
                batch.count += 1
                return summary
            } catch {
                batch.cancelled = true
                try? FileManager.default.removeItem(at: directory)
                throw error
            }
        }
    }
}
