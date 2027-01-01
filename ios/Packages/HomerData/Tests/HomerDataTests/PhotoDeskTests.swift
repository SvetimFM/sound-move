import Dispatch
import Foundation
import Synchronization
import Testing

@testable import HomerData

@Suite struct PhotoDeskTests {
    private final class Count: Sendable {
        let value = Mutex(0)
        func add() { value.withLock { $0 += 1 } }
        var now: Int { value.withLock { $0 } }
    }

    /// A room page with several photos once took every thread the app's other work runs on.
    @Test func photosWaitForTheDeskAndOtherWorkDoesNot() async throws {
        let bytes = try SeattleDemo.tabletop(marked: false)
        let busy = DispatchSemaphore(value: 0)
        let holding = Task { try await PhotoDesk.shared.run { _ = busy.wait(timeout: .now() + 20) } }
        let decoded = Count()
        let photos = (0..<ProcessInfo.processInfo.activeProcessorCount * 2).map { _ in
            Task {
                _ = try await InspectionPhoto.forCounting(bytes)
                decoded.add()
            }
        }
        let other = Count()
        for _ in 0..<20 { await Task.detached { other.add() }.value }
        try await Task.sleep(for: .milliseconds(400))
        #expect(other.now == 20)
        #expect(decoded.now == 0, "A photo was decoded on a thread the rest of the app needs")
        busy.signal()
        try await holding.value
        for photo in photos { try await photo.value }
        #expect(decoded.now == photos.count)
    }

    @Test func aPageThatClosedDoesNotDecodeItsPhotos() async throws {
        let busy = DispatchSemaphore(value: 0)
        let holding = Task { try await PhotoDesk.shared.run { _ = busy.wait(timeout: .now() + 20) } }
        let decoded = Count()
        let photo = Task { try await PhotoDesk.shared.run { decoded.add() } }
        photo.cancel()
        busy.signal()
        try await holding.value
        await #expect(throws: CancellationError.self) { try await photo.value }
        #expect(decoded.now == 0)
    }
}
