import Testing

@testable import HomerDomain

struct RoomScanStartTests {
    private final class Session {}

    @Test(arguments: [RoomScanGate.Problem.unsupported, .restricted, .denied, .interrupted, .unknown])
    func B2805CannotOpenWhenBlocked(_ issue: RoomScanGate.Problem) throws {
        let gate = RoomScanGate()
        var mounts = 0
        #expect(throws: issue) {
            _ = try gate.open(blockedBy: issue) { mounts += 1; return Session() }
        }
        let retry = try gate.open { mounts += 1; return Session() }
        #expect(mounts == 0)
        #expect(retry == nil)
        #expect(!gate.finish())
        #expect(!gate.cancel())
        #expect(gate.didProcess(.tracking) == .ignore)
    }

    @Test func B2806MissingSessionIsAReportedFailure() {
        let gate = RoomScanGate()
        #expect(throws: RoomScanGate.Problem.unavailable) {
            _ = try gate.open { nil as Session? }
        }
        #expect(!gate.start())
        #expect(!gate.finish())
        #expect(gate.shouldProcess(nil) == .ignore)
        #expect(gate.didProcess(nil) == .ignore)
        #expect(!gate.cancel())
        #expect(RoomScanGate.Problem.unavailable.canRetry)
        #expect(RoomScanGate.Problem.unavailable.guidance.contains("Quick picks"))
    }

    @Test(arguments: [true, false])
    func B2807CancellationDuringSetupWins(evenIfMissing: Bool) throws {
        let gate = RoomScanGate()
        let result = try gate.open { () -> Session? in
            #expect(!gate.finish())
            #expect(gate.shouldProcess(.tracking) == .ignore)
            #expect(gate.didProcess(nil) == .ignore)
            #expect(!gate.start())
            #expect(!gate.cancel())
            return evenIfMissing ? nil : Session()
        }
        #expect(result == nil)
        #expect(!gate.cancel())
        #expect(!gate.start())
    }

    @Test func B2807DoNotConstructAfterDismissal() throws {
        let gate = RoomScanGate()
        #expect(!gate.cancel())
        let camera = try gate.open {
            Issue.record("Created a camera after dismissal")
            return Session()
        }
        #expect(camera == nil)
    }

    @Test(arguments: [true, false])
    func B2808OneMountAndOneStop(finishNormally: Bool) throws {
        let gate = RoomScanGate()
        let expected = Session()
        let camera = try gate.open { expected }
        #expect(camera === expected)
        let duplicate = try gate.open {
            Issue.record("Created a second session")
            return Session()
        }
        #expect(duplicate == nil)
        if finishNormally { #expect(gate.finish()) }
        #expect(gate.cancel() == !finishNormally)
        #expect(!gate.finish())
        #expect(!gate.cancel())
        #expect(gate.didProcess(nil) == .ignore)
    }

    @Test func B2809ACleanAttemptAfterMissingSession() throws {
        var flow = RoomScanFlow()
        flow.begin()
        let previous = flow.attempt
        flow.permission(nil, for: previous, active: true)
        do {
            _ = try RoomScanGate().open { nil as Session? }
            Issue.record("The camera had no session")
        } catch {
            flow.receive(.failure(error), for: previous)
        }
        #expect(flow.phase == .failed(.unavailable))
        #expect(flow.survey == nil)
        flow.begin()
        let current = flow.attempt
        #expect(current != previous)
        flow.permission(nil, for: current, active: true)
        let gate = RoomScanGate()
        let session = try gate.open { Session() }
        #expect(session != nil)
        flow.finish()
        #expect(gate.finish())
        flow.timeout(for: previous)
        flow.receive(.failure(.unavailable), for: previous)
        #expect(flow.phase == .finishing)
        #expect(gate.shouldProcess(nil) == .accept)
        #expect(gate.didProcess(nil) == .accept)
        flow.receive(.success(.init(floor: nil, surfaces: [], objects: [])), for: current)
        #expect(flow.phase == .choosing)
        #expect(flow.survey != nil)
        flow.receive(.failure(.unknown), for: previous)
        #expect(flow.phase == .choosing)
    }
}
