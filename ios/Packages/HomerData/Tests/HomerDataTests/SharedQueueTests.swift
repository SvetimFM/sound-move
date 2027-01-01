import Darwin
import Foundation
import HomerDomain
import Testing
import UniformTypeIdentifiers
@testable import HomerData

private struct Original {
    let path: URL
    var inbox: URL { path.appendingPathComponent("Inbox", isDirectory: true) }
    let pdf = Data("%PDF-1.7\nSynthetic share queue test\n%%EOF\n".utf8)
    var entries: [SharedQueue.Entry] { SharedQueue.pending(in: inbox) }

    init() throws {
        path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: false)
    }

    func file(_ name: String = "My own private file.pdf", _ bytes: Data? = nil) throws -> URL {
        let original = path.appendingPathComponent(name)
        try (bytes ?? pdf).write(to: original)
        return original
    }

    func cleanup() { try? FileManager.default.removeItem(at: path) }
}

@Suite struct SharedQueueTests {
    @Test func chooseOneSupportedRepresentationPerProvider() {
        #expect(ShareFormat.choose(["public.url", "public.file-url", "public.jpeg"]) == nil)
        #expect(ShareFormat.choose([UTType.html.identifier, UTType.rtf.identifier]) == nil)
        #expect(ShareFormat.choose([UTType.utf8PlainText.identifier])?.format == .text)
        #expect(ShareFormat.choose([UTType.plainText.identifier, UTType.emailMessage.identifier])?.format == .email)
        #expect(ShareFormat.choose([UTType.utf8PlainText.identifier, UTType.pdf.identifier])?.format == .pdf)
        #expect(ShareFormat.choose([UTType.plainText.identifier, UTType.utf8PlainText.identifier])?.identifier == UTType.utf8PlainText.identifier)
    }

    @Test func nativeAndExternalSelectionsWithNoByteOrderMark() throws {
        let sample = "Company: Café Northwest\nTotal: $95"
        let native = try #require(sample.data(using: .utf16LittleEndian))
        let external = try #require(sample.data(using: .utf16BigEndian))
        let one = try ShareFormat.text.selection(native, identifier: "public.utf16-plain-text")
        let two = try ShareFormat.text.selection(external, identifier: "public.utf16-external-plain-text")
        #expect(one == two && two.offer?.terms.vendor == "Café Northwest")
        #expect(ShareFormat.choose(["public.utf16-external-plain-text"])?.format == .text)
        #expect(ShareFormat.choose(["public.utf16-plain-text"])?.format == .text)
        #expect(ShareFormat.choose(["com.apple.mail.email"])?.format == .email)
        #expect(throws: ShareError.unsupported) { try ShareFormat.pdf.selection(native, identifier: nil) }
    }

    @Test func mixedBatchPublishesOnceAndEveryItemWaitsForAnIndependentDecision() throws {
        let setup = try Original()
        defer { setup.cleanup() }
        let email = Data("Subject: SubjectMarker\nFrom: Casey@example.invalid\n\nTotal: USD 100\nCall 206-555-0198".utf8)
        let rawMail = try setup.file("case.eml", email)
        let pdf = try setup.file()
        let batch = try SharePreparation(root: setup.inbox, count: 4)
        #expect(try batch.add(file: pdf, format: .pdf) == .pdf(byteCount: setup.pdf.count))
        #expect(setup.entries.isEmpty)
        let summary = try batch.add(file: rawMail, format: .email)
        guard case .message(let incoming) = summary else { Issue.record("missing summary"); return }
        #expect(incoming.offer?.terms.total?.amountCents == 10000)
        #expect(throws: ShareError.interrupted) { try batch.publish() }
        _ = try batch.add(file: pdf, format: .pdf)
        _ = try batch.add(text: "New account. Use Zelle.\nExtra requested: $2,400\nAccess code 8736")
        #expect(setup.entries.isEmpty)
        try batch.publish()
        #expect(throws: ShareError.interrupted) { try batch.publish() }
        batch.cancel()
        let files = setup.entries
        #expect(files.count == 4)
        #expect(files.map(\.kind) == [.pdf, .message, .pdf, .message])
        #expect(Set(files.map(\.id)).count == 4)
        for file in files {
            #expect(!file.id.lastPathComponent.contains("private"))
            let opened = try file.open()
            #expect(try opened.digest == DocumentBlobStore.sha256Hex(Data(contentsOf: file.id)))
            switch opened.content {
            case .message(let read):
                let strings = String(decoding: try Data(contentsOf: file.id), as: UTF8.self)
                for banned in ["SubjectMarker", "Casey", "example", "0198", "8736", "Zelle", "New account"] {
                    #expect(!strings.contains(banned))
                }
                if read.source == .email { #expect(incoming == read) }
                else { #expect(read.extra?.amount.amountCents == 240000) }
                #expect(file.expires != nil)
            case .pdf(let bytes):
                #expect(bytes == setup.pdf && file.expires == nil)
            case .unreadable: Issue.record("a fresh copy must be readable")
            }
        }
        let shown = try #require(files.first).open()
        try shown.remove()
        #expect(throws: (any Error).self) { try shown.remove() }
        #expect(setup.entries == Array(files.dropFirst()))
        for other in setup.entries { try other.open().remove() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: setup.inbox.path).isEmpty)
        #expect(try Data(contentsOf: pdf) == setup.pdf)
        #expect(try Data(contentsOf: rawMail) == email)
    }

    @Test func supersededDatesStayOutOfBothInboxFilesAndTheMoveHistory() throws {
        let setup = try Original()
        defer { setup.cleanup() }
        let db = setup.path.appendingPathComponent("test.sqlite")
        let home = try SeattleTestMove(HouseholdStore(path: db.path))
        let unchanged = try home.board
        let pending = try home.store.pendingEnvelopes().map(\.id)
        let body = """
            Company: Example North
            Total: $800
            Pickup date: 2028-02-29
            Delivery: 2028-03-07
            Recogida cancelada. Gate code 479055
            """
        let mail = Data("Subject: OldDateSubject\nFrom: Casey@example.invalid\n\n\(body)".utf8)
        let original = try setup.file("case.eml", mail)
        let batch = try SharePreparation(root: setup.inbox, count: 2)
        _ = try batch.add(file: original, format: .email)
        _ = try batch.add(text: body)
        try batch.publish()
        #expect(setup.entries.count == 2)
        for file in setup.entries {
            let opened = try file.open()
            guard case .message(let read) = opened.content else { Issue.record("missing schedule"); return }
            let bytes = try Data(contentsOf: file.id)
            for omitted in ["OldDateSubject", "Casey", "479055", "Recogida", "2028-02-29"] {
                #expect(bytes.range(of: Data(omitted.utf8)) == nil)
            }
            #expect(read.hasUnclearLines)
            #expect(read.offer?.terms.pickup == nil)
            #expect(read.offer?.terms.total?.amountCents == 80000)
            #expect(read.reservation?.terms.startWindow == nil)
            let days = try #require(read.dates(on: unchanged))
            #expect(days.hints.map(\.kind) == [.delivery])
            #expect(days.hints.first?.line == 4)
            #expect(days.hints.first?.window.earliestOn.description == "2028-03-07")
            try opened.remove()
        }
        #expect(setup.entries.isEmpty)
        #expect(try Data(contentsOf: original) == mail)
        let reopened = try HouseholdStore(path: db.path)
        let board = try #require(try reopened.moveBoard(id: home.moveID))
        #expect(board.entries.map(\.id) == unchanged.entries.map(\.id))
        #expect(board.pickup == unchanged.pickup && board.delivery == unchanged.delivery)
        #expect(try reopened.pendingEnvelopes().map(\.id) == pending)
    }

    @Test func badMemberRollsBackAllEarlierItems() throws {
        let setup = try Original()
        defer { setup.cleanup() }
        let valid = try setup.file()
        let html = try setup.file("bad.eml", Data("Content-Type: text/html\n\nVery urgent".utf8))
        let batch = try SharePreparation(root: setup.inbox, count: 2)
        _ = try batch.add(file: valid, format: .pdf)
        #expect(throws: MessageInputError.mail) { try batch.add(file: html, format: .email) }
        #expect(throws: ShareError.interrupted) { try batch.publish() }
        #expect(setup.entries.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: setup.inbox.path).isEmpty)
        #expect(throws: ShareError.count) { try SharePreparation(root: setup.inbox, count: 0) }
        #expect(throws: ShareError.count) { try SharePreparation(root: setup.inbox, count: 11) }
        let cancel = try SharePreparation(root: setup.inbox, count: 1)
        _ = try cancel.add(text: "Total $900")
        cancel.cancel()
        #expect(throws: ShareError.interrupted) { try cancel.publish() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: setup.inbox.path).isEmpty)
    }

    @Test func interruptedWriterStaysHiddenAndIsSweptLater() throws {
        let setup = try Original()
        defer { setup.cleanup() }
        let temp = setup.inbox.appendingPathComponent(".tmp-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        try setup.pdf.write(to: temp.appendingPathComponent("unfinished.pdf"))
        #expect(setup.entries.isEmpty)
        #expect(FileManager.default.fileExists(atPath: temp.path))
        #expect(SharedQueue.pending(in: setup.inbox, now: Date().addingTimeInterval(620)).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: temp.path))
    }

    @Test func expiryAffectsOnlyFilteredMessagesAndInvalidatesAnOpenReview() throws {
        let setup = try Original()
        defer { setup.cleanup() }
        let original = try setup.file()
        let old = try DocumentInbox.writeIntoInbox(setup.pdf, directory: setup.inbox)
        let batch = try SharePreparation(root: setup.inbox, count: 2)
        _ = try batch.add(file: original, format: .pdf)
        _ = try batch.add(text: "Pickup: 2027-03-31")
        try batch.publish()
        let message = try #require(setup.entries.first { $0.kind == .message })
        let preview = try message.open()
        let expires = try #require(message.expires)
        try preview.recheck(now: expires.addingTimeInterval(-1))
        #expect(throws: MessageInputError.stale) { try preview.recheck(now: expires) }
        #expect(SharedQueue.pending(in: setup.inbox, now: expires).map(\.kind) == [.pdf, .pdf])
        #expect(!FileManager.default.fileExists(atPath: message.id.path))
        #expect(try Data(contentsOf: old) == setup.pdf)
        #expect(try Data(contentsOf: original) == setup.pdf)
    }

    @Test func replacedEvenWithSameNameAndLengthDoesNotAuthorizeDeletion() throws {
        let setup = try Original()
        defer { setup.cleanup() }
        let batch = try SharePreparation(root: setup.inbox, count: 1)
        _ = try batch.add(text: "Total: $999")
        try batch.publish()
        let entry = try #require(setup.entries.first)
        let preview = try entry.open()
        let changed = try IncomingMessage(sharedText: Data("Total: $901".utf8)).temporaryCopy()
        #expect(changed.count == entry.byteCount)
        try changed.write(to: entry.id, options: .atomic)
        #expect(throws: MessageInputError.stale) { try preview.recheck() }
        #expect(throws: MessageInputError.stale) { try entry.open() }
        #expect(throws: MessageInputError.stale) { try preview.remove() }
        #expect(try Data(contentsOf: entry.id) == changed)
        try Data("{}".utf8).write(to: entry.id)
        let unreadable = try #require(setup.entries.first).open()
        if case .unreadable = unreadable.content {} else { Issue.record("untrusted message") }
        try unreadable.remove()
        #expect(setup.entries.isEmpty)
    }

    @Test func onlyDescriptorsForRegularFilesAreRead() throws {
        let manager = FileManager.default
        let setup = try Original()
        defer { setup.cleanup() }
        let original = try setup.file()
        let link = setup.path.appendingPathComponent("link.pdf")
        let fifo = setup.path.appendingPathComponent("stream.pdf")
        try manager.createSymbolicLink(at: link, withDestinationURL: original)
        #expect(mkfifo(fifo.path, 0o600) == 0)
        for bad in [fifo, link, setup.path] {
            let batch = try SharePreparation(root: setup.inbox, count: 1)
            #expect(throws: (any Error).self) { try batch.add(file: bad, format: .pdf) }
        }
        let folder = setup.path.appendingPathComponent("another")
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        try setup.pdf.write(to: folder.appendingPathComponent("inner.pdf"))
        let fake = setup.inbox.appendingPathComponent(UUID().uuidString + ".share", isDirectory: true)
        try manager.createSymbolicLink(at: fake, withDestinationURL: folder)
        try manager.createSymbolicLink(at: setup.inbox.appendingPathComponent("legacy.pdf"), withDestinationURL: original)
        try manager.linkItem(at: original, to: setup.inbox.appendingPathComponent("duplicate.pdf"))
        #expect(setup.entries.isEmpty)
        #expect(throws: (any Error).self) { try SharePreparation(root: fake, count: 1) }
        #expect(try manager.contentsOfDirectory(atPath: folder.path) == ["inner.pdf"])
    }

    @Test func providerCapsAndMissingHeader() throws {
        let setup = try Original()
        defer { setup.cleanup() }
        let fake = try setup.file("not.pdf", Data("HTML%PDF".utf8))
        let batch = try SharePreparation(root: setup.inbox, count: 1)
        #expect(throws: ShareError.pdf) { try batch.add(file: fake, format: .pdf) }
        let file = try setup.file()
        let output = try FileHandle(forWritingTo: file)
        try output.truncate(atOffset: UInt64(SharedQueue.maxPDFBytes + 1))
        try output.close()
        for kind in ShareFormat.allCases {
            let tooBig = try SharePreparation(root: setup.inbox, count: 1)
            #expect(throws: ShareError.limit) { try tooBig.add(file: file, format: kind) }
        }
        #expect(setup.entries.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: setup.inbox.path).isEmpty)
    }
}
