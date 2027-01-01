import CoreGraphics
import Foundation
import HomerContracts
import HomerDomain
import Testing
@testable import HomerData

@MainActor @Suite struct PaperworkSessionTests {
    typealias Session = PaperworkSession

    private func draft(_ h: OfflineHouse, count: Int = 2) async throws -> Session {
        let session = try #require(try Session(h.household.board, owner: h.owner, kind: .receipt))
        let request = try #require(session.start(.scanner))
        let source = DocumentCameraBatch(count: count) { index in
            let page = try #require(CGContext(
                data: nil, width: 200, height: 120, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            page.setFillColor(CGColor(gray: index == 0 ? 0 : 1, alpha: 1))
            page.fill(CGRect(x: 0, y: 0, width: 200, height: 120))
            let image = try #require(page.makeImage())
            return DocumentCameraPicture(image, orientation: .up)
        }
        let pages = try await source.paperwork(remaining: request.remaining)
        session.receive(pages, for: request)
        #expect(session.scan.pages.count == count && session.phase == .pages)
        return session
    }

    private func page(_ session: Session) throws -> Session.PageCheck {
        guard case .checking(let page) = session.phase else { throw DocumentImportIssue.changed }
        return page
    }

    private func finish(_ session: Session) async throws -> UUID {
        while case .checking(let next) = session.phase {
            await session.display(next)
            try #require(session.picture != nil)
            session.confirm(next)
        }
        guard case .ready(let ticket) = session.phase else { throw DocumentImportIssue.changed }
        return ticket
    }

    @Test func B2707B2708StaleCameraOrPaperActionLeavesTheExistingPagesInPlace() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let session = try await draft(h)
        let ids = session.scan.pages.map(\.id)
        let spare = try await draft(h)
        let late = try #require(session.start(.photos))
        #expect(late.remaining == 6 && session.start(.camera) == nil)
        session.edit(.remove, page: ids[0])
        session.select(.invoice)
        #expect(session.kind == .receipt)
        session.returnToPages(from: .loading(late))
        let current = try #require(session.start(.scanner))
        session.receive(spare.scan.pages, for: late)
        session.fail(late, error: DocumentCameraIssue.interrupted)
        #expect(session.phase == .loading(current))
        #expect(session.scan.pages.map(\.id) == ids)
        session.fail(current, error: NSError(domain: "PRIVATE-address", code: 55))
        #expect(session.notice == PaperScan.Failure.unreadable.errorDescription)
        session.receive(spare.scan.pages, for: current)
        #expect(session.scan.pages.map(\.id) == ids)
        let single = try #require(session.start(.camera))
        session.receive(spare.scan.pages, for: single)
        #expect(session.scan.pages.map(\.id) == ids)
        session.edit(.rotate, page: ids[1])
        session.edit(.earlier, page: ids[1])
        #expect(session.scan.pages.first?.quarterTurns == 1)
        #expect(session.scan.pages.map(\.id) == [ids[1], ids[0]])
        session.edit(.remove, page: ids[1])
        session.edit(.rotate, page: ids[1])
        #expect(session.scan.pages.first?.quarterTurns == 0)
        #expect(session.scan.pages.map(\.id) == [ids[0]])
        session.edit(.remove, page: ids[0])
        await session.prepare()
        #expect(session.phase == .pages)
        #expect(try h.store.documents(moveId: h.move).isEmpty)
    }

    @Test func B2709ThroughB2712OnlyTheCurrentPageCanAdvanceAndEditingVoidsTheDecision() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let session = try await draft(h, count: 3)
        let board = try h.household.board
        await session.prepare()
        let first = try page(session)
        let bytes = try #require(session.preview(first))
        #expect(try PaperScan.pageCount(bytes) == 3)
        session.confirm(first)
        #expect(session.phase == .checking(first))
        await session.display(first)
        #expect(session.picture?.width == 1224 && session.picture?.height == 1584)
        session.confirm(first)
        #expect(session.picture == nil)
        await session.display(first)
        #expect(session.picture == nil)
        let second = try page(session)
        #expect(second.number == 2 && second.total == 3)
        #expect(session.preview(first) == nil)
        #expect(session.preview(second) == bytes)
        session.confirm(first)
        session.select(.inventory)
        #expect(session.kind == .receipt && session.phase == .checking(second))
        #expect(throws: DocumentImportIssue.changed) {
            try session.requestSave(second.id, board: board, owner: h.owner)
        }
        session.earlier(second)
        let again = try page(session)
        #expect(again.number == 1 && again != first)
        session.confirm(second)
        session.confirm(first)
        #expect(session.phase == .checking(again))
        let old = try await finish(session)
        #expect(try h.store.documents(moveId: h.move).isEmpty)
        session.recheck(old)
        #expect(try page(session).number == 1)
        let ready = try await finish(session)
        #expect(ready != old)
        session.returnToPages(from: .ready(old))
        #expect(session.phase == .ready(ready))
        session.returnToPages(from: .ready(ready))
        session.select(.inventory)
        let last = try #require(session.scan.pages.last)
        session.edit(.remove, page: last.id)
        await session.prepare()
        let changed = try page(session)
        #expect(changed.total == 2 && session.kind == .inventory)
        #expect(throws: DocumentImportIssue.changed) {
            try session.requestSave(ready, board: board, owner: h.owner)
        }
        session.close()
        #expect(session.preview(changed) == nil && session.scan.pages.isEmpty)
    }

    @Test func B2713OtherOwnersAndMovesCannotReceiveTheCopy() async throws {
        let h = try OfflineHouse(), other = try OfflineHouse()
        defer { h.close(); other.close() }
        let board = try h.household.board
        #expect(Session(board, owner: nil, kind: .other) == nil)
        #expect(Session(board, owner: other.owner, kind: .other) == nil)
        #expect(Session(board, owner: h.owner, kind: .unrecognized("mock")) == nil)
        let moved = [true, false].map { origin in
            MoveBoard(move: MoveProjection(
                id: h.move, householdId: h.owner,
                originHomeId: origin ? UUID() : board.move.originHomeId,
                destinationHomeId: origin ? board.move.destinationHomeId : UUID(),
                dateWindow: nil, captureIntent: nil))
        }
        let targets = [(board, other.owner), (try other.household.board, h.owner)] + moved.map { ($0, h.owner) }
        for (target, user) in targets {
            let session = try await draft(h)
            await session.prepare()
            let ready = try await finish(session)
            #expect(!session.current(target, owner: user))
            #expect(throws: DocumentImportIssue.changed) {
                try session.requestSave(ready, board: target, owner: user)
            }
            #expect(session.phase == .closed && session.scan.pages.isEmpty)
            #expect(!session.current(board, owner: h.owner))
        }
        #expect(try h.store.documents(moveId: h.move).isEmpty)
        #expect(try other.store.documents(moveId: other.move).isEmpty)
    }

    @Test func B2714B2715B2718B2719B2724ReviewedPDFIsExactlyTheEncryptedCopyEvenAfterRetry() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        _ = try h.key
        _ = try h.store.setOnlinePaused(true, from: h.store.onlineSettings())
        let board = try h.household.board
        let session = try await draft(h)
        session.select(.inventory)
        let last = try #require(session.scan.pages.last)
        session.edit(.earlier, page: last.id)
        session.edit(.rotate, page: last.id)
        await session.prepare()
        let first = try page(session)
        let bytes = try #require(session.preview(first))
        let decision = try await finish(session)
        #expect(try h.store.documents(moveId: h.move).isEmpty)
        #expect(try h.store.pendingDocumentBlobUploads().isEmpty)

        let request = try session.requestSave(decision, board: board, owner: h.owner)
        #expect(request.kind == .inventory && request.move == h.move && request.bytes == bytes)
        session.select(.quote)
        session.returnToPages(from: .saving(request.ticket))
        session.close()
        #expect(session.saving && session.kind == .inventory)
        #expect(throws: DocumentImportIssue.changed) {
            try session.requestSave(decision, board: board, owner: h.owner)
        }
        session.saveFailed(request.ticket, error: NSError(domain: "PRIVATE-identifier", code: 4))
        #expect(session.notice == DocumentImportIssue.storage.errorDescription)
        let retry = try await finish(session)
        #expect(retry != decision)
        let repeatSave = try session.requestSave(retry, board: board, owner: h.owner)
        #expect(repeatSave.bytes == request.bytes && repeatSave.ticket != request.ticket)
        session.saveFailed(request.ticket, error: DocumentImportIssue.changed)
        #expect(!session.saved(request.ticket))
        #expect(session.saving)
        let writer = DocumentIntake(
            store: h.store, files: h.files.documents, keys: h.keys,
            gate: DocumentProcessingGate(), access: DocumentImportAccess(),
            deviceID: h.household.device, clock: h.household.clock)
        #expect(repeatSave.owner == h.owner)
        let input = DocumentIntake.Source.paper(repeatSave)
        for (owner, move) in [(UUID(), repeatSave.move), (h.owner, UUID())] {
            await #expect(throws: DocumentImportIssue.changed) {
                try await writer.keep(input, householdID: owner, moveID: move)
            }
        }
        #expect(try h.store.documents(moveId: h.move).isEmpty)
        for switchOrigin in [true, false] {
            let changed = MoveProjection(
                id: h.move, householdId: h.owner,
                originHomeId: switchOrigin ? UUID() : board.move.originHomeId,
                destinationHomeId: switchOrigin ? board.move.destinationHomeId : UUID(),
                dateWindow: nil, captureIntent: nil)
            let wrong = Session.Copy(
                ticket: repeatSave.ticket, bytes: repeatSave.bytes, kind: repeatSave.kind,
                target: Session.Destination(changed))
            await #expect(throws: DocumentImportIssue.changed) {
                try await writer.keep(.paper(wrong), householdID: h.owner, moveID: repeatSave.move)
            }
        }
        #expect(try h.store.documents(moveId: h.move).isEmpty)
        let saved = try await writer.keep(input, householdID: h.owner, moveID: repeatSave.move)
        #expect(saved.status == .kept)
        #expect(session.saved(repeatSave.ticket))
        #expect(session.phase == .closed && session.scan.pages.isEmpty)
        #expect(!session.saved(repeatSave.ticket))
        let duplicate = try await writer.keep(input, householdID: h.owner, moveID: h.move)
        #expect(duplicate.status == .alreadyHere && duplicate.id == saved.id)
        #expect(try h.store.documents(moveId: h.move).count == 1)
        let record = try #require(try h.store.document(id: saved.id))
        #expect(record.kind == .inventory && record.channel == .paperCopy)
        #expect(try !h.store.allowsDocumentNetwork(householdID: h.owner, documentID: saved.id))
        let current = try h.household.board
        #expect(current.items.count == board.items.count && current.boxes.count == board.boxes.count)
        let encrypted = try Data(contentsOf: h.files.documents.fileURL(documentId: saved.id))
        #expect(encrypted != bytes && !encrypted.starts(with: Data("%PDF".utf8)))
        let reopened = try #require(try h.files.documents.verifiedDecryptedData(
            householdId: h.owner, documentId: saved.id, expectedSHA256: record.sha256))
        #expect(reopened == bytes)
        #expect(try PaperScan.pageCount(reopened) == 2)

        let provider = try #require(CGDataProvider(data: reopened as CFData))
        let document = try #require(CGPDFDocument(provider))
        for number in 1...2 {
            let sheet = try #require(document.page(at: number))
            let context = try #require(CGContext(
                data: nil, width: 306, height: 396, bitsPerComponent: 8, bytesPerRow: 306,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.setFillColor(gray: 0.5, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 306, height: 396))
            context.scaleBy(x: 0.5, y: 0.5)
            context.drawPDFPage(sheet)
            context.flush()
            let pixels = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
            // The rotated white page should now be first, tall and narrow.
            let center = pixels[198 * 306 + 153], top = pixels[60 * 306 + 153]
            let side = pixels[198 * 306 + 20]
            if number == 1 {
                #expect(center > 240 && top > 240 && (115...140).contains(side))
            } else {
                #expect(center < 15 && side < 15 && (115...140).contains(top))
            }
        }
    }

    @Test func B2716B2717SuspensionCloseAndSavingAreSeparate() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let board = try h.household.board
        let session = try await draft(h)
        let pages = session.scan.pages
        let old = try #require(session.start(.scanner))
        session.pause()
        session.receive(pages, for: old)
        #expect(session.phase == .paused && session.start(.photos) == nil)
        session.resume()
        #expect(session.phase == .pages && session.scan.pages.count == 2)
        await session.prepare()
        let checked = try page(session)
        await session.display(checked)
        #expect(session.picture != nil)
        session.pause()
        #expect(session.picture == nil)
        #expect(session.preview(checked) == nil)
        session.confirm(checked)
        session.returnToPages(from: .checking(checked))
        #expect(session.phase == .paused)
        session.resume()
        await session.prepare()
        let again = try page(session)
        let reviewed = try #require(session.preview(again))
        let decision = try await finish(session)
        let save = try session.requestSave(decision, board: board, owner: h.owner)
        session.pause()
        session.saveFailed(save.ticket, error: DocumentImportIssue.key)
        #expect(session.phase == .paused)
        session.resume()
        let recheck = try page(session)
        #expect(recheck.number == 1 && recheck != again)
        #expect(session.preview(recheck) == reviewed)
        session.returnToPages(from: .checking(recheck))
        let pending = try #require(session.start(.camera))
        session.close()
        session.receive([pages[0]], for: pending)
        session.resume()
        #expect(session.scan.pages.isEmpty && session.phase == .closed)
        #expect(try h.store.documents(moveId: h.move).isEmpty)
    }
}
