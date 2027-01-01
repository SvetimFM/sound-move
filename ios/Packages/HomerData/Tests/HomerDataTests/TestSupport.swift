import Foundation

@testable import HomerData

/// A `CaptureBlobStore` backed by a fresh temporary directory and an in-memory key store - for
/// tests that need a `HouseholdSyncer` but aren't exercising blob or key behavior themselves
/// (the Phase 1a sync tests this phase extends `HouseholdSyncer`'s initializer for).
func makeTestBlobStore(keyStore: any HouseholdKeyStoring = InMemoryHouseholdKeyStore()) throws -> CaptureBlobStore {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    return try CaptureBlobStore(directory: directory, keyStore: keyStore)
}

/// `makeTestBlobStore`'s exact counterpart for documents - every `HouseholdSyncer` in this test
/// target needs one now that it takes a `documentBlobStore:` too (docs/briefs/testflight-
/// document-sync-and-household-setup.md).
func makeTestDocumentBlobStore(keyStore: any HouseholdKeyStoring = InMemoryHouseholdKeyStore()) throws -> DocumentBlobStore {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    return try DocumentBlobStore(directory: directory, keyStore: keyStore)
}

/// Fix round 1 item 11: a bounded poll in place of a fixed sleep followed by a one-shot check.
/// A fixed sleep then a single `#expect` races whatever the test is waiting for - too short on a
/// slow or contended CI runner, it fails even though the condition would have become true a few
/// milliseconds later. This instead returns as soon as `condition` is true, re-checking about
/// every 5ms, and only ever runs the full `timeout` when it genuinely never does - the caller's
/// own `#expect` right after still reports the failure clearly if that happens.
func waitUntil(timeout: Duration = .seconds(2), _ condition: () -> Bool) async {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while !condition() {
        if ContinuousClock.now >= deadline { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
}
