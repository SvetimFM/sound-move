import Dispatch

/// Photos are decoded here, one at a time, on a thread of their own.
///
/// The threads that run the app's other work are few, one for each core. Decoding holds on to its thread
/// while it waits for helpers. A room page with several photos once took every thread, and the app stopped.
actor PhotoDesk {
    static let shared = PhotoDesk()
    private let queue = DispatchSerialQueue(label: "fm.svetim.homer.photo-desk", qos: .userInitiated)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    func run<Result: Sendable>(_ work: @Sendable () throws -> Result) throws -> Result {
        try Task.checkCancellation()
        let result = try work()
        try Task.checkCancellation()
        return result
    }
}
