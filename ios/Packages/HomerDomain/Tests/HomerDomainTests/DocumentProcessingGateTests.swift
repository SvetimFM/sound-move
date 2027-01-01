import Foundation
import Testing

@testable import HomerDomain

/// Fix round 2 item 6 ("single-flight processing"): the bookkeeping `AppEnvironment.
/// ingestDocument`/`processDocument` both check before doing any work for a given documentId.
@Test func beginIfNotInFlightSucceedsOnceThenFailsUntilReleased() {
    let gate = DocumentProcessingGate()
    let documentId = UUID()

    #expect(gate.beginIfNotInFlight(documentId))
    #expect(gate.isInFlight(documentId))
    // The exact scenario item 6 names: a second, overlapping attempt for the same document (a
    // foreground resume racing an already-in-flight extract) must be a no-op, not a duplicate.
    #expect(!gate.beginIfNotInFlight(documentId))
    #expect(!gate.beginIfNotInFlight(documentId))

    gate.release(documentId)
    #expect(!gate.isInFlight(documentId))
    // Released, so a fresh attempt can begin again - the normal ingest-then-process sequence for
    // one document, one step completing before the next begins.
    #expect(gate.beginIfNotInFlight(documentId))
}

@Test func releaseIsANoOpForADocumentThatWasNeverInFlight() {
    let gate = DocumentProcessingGate()
    gate.release(UUID())  // must not trap or otherwise misbehave
}

@Test func differentDocumentIdsNeverBlockEachOther() {
    let gate = DocumentProcessingGate()
    let a = UUID()
    let b = UUID()

    #expect(gate.beginIfNotInFlight(a))
    #expect(gate.beginIfNotInFlight(b))
    #expect(gate.isInFlight(a))
    #expect(gate.isInFlight(b))
}
