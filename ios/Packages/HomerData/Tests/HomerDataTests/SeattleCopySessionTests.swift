import Foundation
import HomerDomain
import Testing

@testable import HomerData

/// A Files provider can finish even after the user cancels. Control the
/// exact point where it returns to avoid sleeping or depending on CPU speed.
private actor HeldSeattleRead {
    private var held: CheckedContinuation<Void, Never>?
    private var waiting: CheckedContinuation<Void, Never>?
    func waitUntilHeld() async {
        if held == nil { await withCheckedContinuation { waiting = $0 } }
    }
    func pause() async {
        await withCheckedContinuation {
            held = $0
            waiting?.resume()
            waiting = nil
        }
    }
    func finish() {
        held?.resume()
        held = nil
    }
}

@MainActor @Suite struct SeattleCopySessionTests {
    private func reader(plain: Bool = false) throws -> SeattleCopyReader {
        let file = plain ? "vectors/seattle-portable" : "fixtures/SeattleProtectedCopy/known"
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { root.deleteLastPathComponent() }
        return try SeattleCopyReader(root.appendingPathComponent("schemas/\(file).json"))
    }
    private let password = "Practice only 🌲 · Mudanza del café"

    @Test func aCanceledPickerAndLateFileCannotOverwriteANewerReview() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let before = try h.store.eventCount()
        let session = SeattleCopySession()
        let old = try #require(session.choose(in: h.store))
        let lock = try reader()
        let plain = try reader(plain: true)
        let gate = HeldSeattleRead()
        let first = try #require(
            session.read(old, in: h.store) {
                await gate.pause()
                return lock
            })
        await gate.waitUntilHeld()
        #expect(session.busy && session.sheet == nil)
        session.close()
        let current = try #require(session.choose(in: h.store))
        session.failedPicker(old, error: SeattleCopyError.unavailable)
        #expect(session.read(old, in: h.store) { lock } == nil)
        let second = try #require(session.read(current, in: h.store) { plain })
        await second.value
        await gate.finish()
        await first.value
        #expect(session.sheet == current)
        #expect(session.review?.file.version == "2" && session.review?.wasProtected == false)
        #expect(!session.busy && session.notice == nil)
        #expect(session.unlock(password, for: current, in: h.store) == nil)
        session.close()
        #expect(session.review == nil && session.sheet == nil)
        #expect(try h.store.eventCount() == before)
    }

    @Test func anAccountChangeWhileTheProviderRunsDropsTheFile() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let session = SeattleCopySession()
        let current = try #require(session.choose(in: h.store))
        let gate = HeldSeattleRead()
        let plain = try reader(plain: true)
        let job = try #require(
            session.read(current, in: h.store) {
                await gate.pause()
                return plain
            })
        await gate.waitUntilHeld()
        try h.store.wipeLocalHouseholdCompletely(
            householdId: h.owner, captureBlobStore: h.files.captures,
            documentBlobStore: h.files.documents, keyStore: h.keys)
        await gate.finish()
        await job.value
        #expect(!session.busy && session.review == nil && session.sheet == nil)
        #expect(session.notice == SeattleFileError.account.errorDescription)
        #expect(session.choose(in: h.store) == nil)
        #expect(try h.store.eventCount() == 0)
    }

    @Test func unlockHasOneResultNoSaveAndAnInterruptibleRetry() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let before = try h.store.eventCount()
        let session = SeattleCopySession()
        let current = try #require(session.choose(in: h.store))
        let file = try reader()
        let initial = try #require(session.read(current, in: h.store) { file })
        await initial.value
        #expect(session.sheet == current && session.review == nil)
        let wrong = try #require(session.unlock(password + " ", for: current, in: h.store))
        #expect(session.unlock(password, for: current, in: h.store) == nil)
        await wrong.value
        #expect(session.notice == SeattleCopyError.unlock.errorDescription)
        #expect(session.sheet == current && session.review == nil && !session.busy)
        let canceled = try #require(session.unlock(password, for: current, in: h.store))
        session.pauseUnlock()
        await canceled.value
        #expect(!session.busy && session.sheet == current && session.notice == nil && session.review == nil)
        let right = try #require(session.unlock(password, for: current, in: h.store))
        await right.value
        #expect(session.sheet == current && session.review?.wasProtected == true)
        #expect(session.review?.file.version == "5" && session.review?.household == h.owner)
        session.changed(to: UUID())
        #expect(session.notice == SeattleFileError.account.errorDescription && session.review == nil)
        #expect(session.sheet == nil && session.unlock(password, for: current, in: h.store) == nil)
        #expect(try h.store.eventCount() == before)
    }

    @Test func anUnrelatedHouseholdCannotOpenTheSelection() async throws {
        let h = try OfflineHouse()
        defer { h.close() }
        let other = try OfflineHouse()
        defer { other.close() }
        let file = try reader()
        let session = SeattleCopySession()
        let current = try #require(session.choose(in: h.store))
        let initial = try #require(session.read(current, in: h.store) { file })
        await initial.value
        #expect(session.sheet == current)
        #expect(session.unlock(password, for: current, in: other.store) == nil)
        #expect(
            session.sheet == nil && session.review == nil && session.notice == SeattleFileError.account.errorDescription
        )
        let next = try #require(session.choose(in: h.store))
        session.failedPicker(next, error: CocoaError(.userCancelled))
        #expect(session.read(next, in: h.store) { file } == nil)
        #expect(session.sheet == nil && session.review == nil && session.notice == nil)
    }
}
