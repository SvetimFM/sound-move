import Foundation

/// Fix round 2 item 6 ("single-flight processing"): tracks which documentIds currently have an
/// ingest or processing attempt in flight, so a second, overlapping attempt for the same
/// document - a foreground resume (`AppEnvironment.resumePendingProcessing`) racing an
/// already-running extract (`importSharedPDF`/`importDocument`), say - is a
/// no-op rather than a duplicate attempt, a duplicate gateway call, or a duplicate committed
/// event. `AppEnvironment` holds one instance and checks it at the top of both `ingestDocument`
/// and `processDocument`, in each case skipping its own work entirely when the documentId is
/// already in flight (the other, already-running call owns completing it).
///
/// `AppEnvironment` itself is `@MainActor` and every real caller already runs there, so this is
/// deliberately *not* an actor: plain synchronous bookkeeping, checked and mutated only between
/// `await` points (never torn by a true data race), which is also what keeps it directly testable
/// here with no concurrency ceremony of its own - unlike `AppEnvironment`, which has no test
/// target (see `HouseholdBootstrapper`'s own doc comment on this same split).
public final class DocumentProcessingGate: @unchecked Sendable {
    private var inFlight: Set<UUID> = []

    public init() {}

    /// Marks `documentId` in flight and returns `true` the first time - the caller should
    /// proceed with its own work. Returns `false` (and changes nothing) if it was already in
    /// flight - the caller must skip its own work entirely in that case, leaving the in-flight
    /// call to finish it. Always pair a `true` result with `release(_:)`, typically via `defer`.
    @discardableResult
    public func beginIfNotInFlight(_ documentId: UUID) -> Bool {
        inFlight.insert(documentId).inserted
    }

    /// Releases `documentId`, letting a future call begin again. Safe to call even if
    /// `documentId` was never in flight (a no-op).
    public func release(_ documentId: UUID) {
        inFlight.remove(documentId)
    }

    /// Whether `documentId` is currently in flight - read-only, for tests and diagnostics.
    public func isInFlight(_ documentId: UUID) -> Bool {
        inFlight.contains(documentId)
    }
}
