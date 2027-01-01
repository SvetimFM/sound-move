import Foundation

/// `Duration` has no built-in `TimeInterval` conversion; `DispatchTime.now() + <seconds>` needs
/// one. Approximate (attosecond precision collapsed to a `Double`) is more than enough for an
/// OCR timeout measured in seconds.
extension Duration {
    var timeIntervalApproximation: TimeInterval {
        let components = self.components
        return TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
    }
}

/// Local time limits shared by the standalone and household readers.
public enum DocumentTextExtractor {
    struct OCRTimeoutError: Error, Equatable {}

    /// Fix round 2 item 5 ("the OCR timeout really bounds Vision"): guarantees a
    /// `CheckedContinuation` is resumed *at most once*, no matter which of two independent,
    /// concurrent sources - a real result, or a timeout - gets there first. Calling `resume` a
    /// second time on the same `CheckedContinuation` is a fatal runtime trap, not merely a bug,
    /// so both `withTimeout` and `recognizeText` route every resume through this.
    /// `@unchecked Sendable`: every mutation is inside `lock`'s critical section, and the stored
    /// continuation's own type predates `Sendable` - the standard escape hatch under Swift 6's
    /// complete concurrency checking (CLAUDE.md), the same one this file already uses for `Regex`.
    final class SingleResume<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T, Error>?

        init(_ continuation: CheckedContinuation<T, Error>) {
            self.continuation = continuation
        }

        func resume(with result: Result<T, Error>) {
            lock.lock()
            let pending = continuation
            continuation = nil
            lock.unlock()
            pending?.resume(with: result)
        }
    }

    /// A bound on `operation`, correct even when `operation` can never be cancelled - Vision's
    /// own `VNImageRequestHandler.perform` is exactly this, a genuinely synchronous, blocking call
    /// with no cancellation hook at all. The previous version raced `operation` against a timer
    /// inside `withThrowingTaskGroup` and relied on `Task` cancellation to stop whichever one
    /// lost - but structured concurrency *waits* for every child task before the group itself can
    /// return, and cancellation is purely cooperative: a task stuck awaiting a continuation that
    /// nothing will ever resume (an uncancellable slow operation) never finishes, so the group -
    /// and this function - would hang indefinitely past the timeout exactly when the bound
    /// matters most. This version races the two with one unstructured `Task` (which does *not*
    /// hold up its own creating scope's return the way a `TaskGroup` child does) and a
    /// `DispatchQueue.asyncAfter` timer against a single continuation, guarded by `SingleResume`
    /// so whichever side gets there first is the only one that ever resumes it - the loser keeps
    /// running harmlessly in the background and its eventual result is simply discarded.
    /// `internal`, not `private`, so `withTimeoutReturnsPromptlyEvenWhenTheOperationIsUncancellable
    /// AndNeverFinishes` (HomerDataTests) can drive it directly with a synthetic, genuinely
    /// uncancellable slow operation - there is no reliable way to make real Vision OCR itself run
    /// long enough, on demand, to exercise this from the public API alone.
    static func withTimeout<T: Sendable>(_ duration: Duration, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
            let resumer = SingleResume(continuation)
            Task {
                do {
                    resumer.resume(with: .success(try await operation()))
                } catch {
                    resumer.resume(with: .failure(error))
                }
            }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + duration.timeIntervalApproximation) {
                resumer.resume(with: .failure(OCRTimeoutError()))
            }
        }
    }
}
