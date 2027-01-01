#if HOMER_REHEARSAL
import CryptoKit
import Foundation
import HomerData
import HomerDomain

/// The real app keeps a household's key in the Keychain. Practice keeps it beside the made-up files
/// it opens, so they open again after a restart and no test touches the Keychain.
struct RehearsalKeyStore: HouseholdKeyStoring {
    private let memory = InMemoryHouseholdKeyStore()
    private let folder: URL

    init(root: URL) { folder = root.appendingPathComponent("practice-keys", isDirectory: true) }

    func loadKey(householdId: UUID) throws -> SymmetricKey? {
        if let key = try memory.loadKey(householdId: householdId) { return key }
        guard let bytes = try? Data(contentsOf: file(householdId)) else { return nil }
        let key = SymmetricKey(data: bytes)
        try memory.store(key, householdId: householdId)
        return key
    }

    func store(_ key: SymmetricKey, householdId: UUID) throws {
        _ = try loadKey(householdId: householdId)
        try memory.store(key, householdId: householdId)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try key.withUnsafeBytes { Data($0) }.write(to: file(householdId))
    }

    func delete(householdId: UUID) throws {
        try memory.delete(householdId: householdId)
        try? FileManager.default.removeItem(at: file(householdId))
    }

    private func file(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString) }
}

/// A separate app ID and directory for UI tests. Refuse to substitute real
/// accounts or credentials if a test was launched without its fixtures.
enum Rehearsal {
    static func directory() throws -> URL {
        #if DEBUG && targetEnvironment(simulator) && !HOMER_CLOUDKIT_ENTITLED
        let process = ProcessInfo.processInfo
        guard Bundle.main.bundleIdentifier == "fm.svetim.homer.rehearsal",
              process.arguments.contains("--homer-fake-sync"),
              process.arguments.contains("--homer-fake-gateway"),
              let value = process.environment["HOMER_REHEARSAL_ID"], let id = UUID(uuidString: value),
              !process.arguments.contains("--homer-block-storage")
        else { throw HouseholdStorage.Failure.unreadableDirectory }
        return FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
        #else
        throw HouseholdStorage.Failure.unreadableDirectory
        #endif
    }

    /// Only on the freshly seeded comparison move in the isolated practice
    /// app. Remove only the new generated copy after a simulated upload.
    @MainActor static func prepareOfflineFile(_ move: UUID, in app: AppEnvironment) async throws {
        _ = try directory()
        guard let board = try app.store.moveBoard(id: move), board.documents.isEmpty, board.captures.count == 2,
            let recovery = app.syncer?.recovery else { throw MoveInputError.reference }
        let data = TextPDFRenderer.render(title: "Practice estimate", bodyText: "Sample Seattle mover · $1,987.54")
        let event = try DocumentCommands.recordDocumentReceived(householdId: board.move.householdId, moveId: move,
            sha256: DocumentBlobStore.sha256Hex(data), pageCount: 1, byteCount: data.count, channel: .fileImport,
            receivedAt: Date(), context: app.context())
        try app.documentBlobStore.encryptAndSave(plaintext: data, householdId: board.move.householdId,
                                                  documentId: event.streamId)
        try app.store.appendLocalMedia(event)
        guard await app.runSyncPass(), try !app.store.isDocumentBlobPendingUpload(documentId: event.streamId),
            let saved = try app.store.document(id: event.streamId), let file = OriginalFile(move: board.move, document: saved),
            try await recovery.choices(for: file).status == .matches,
            try app.documentBlobStore.verifiedDecryptedData(householdId: board.move.householdId,
                documentId: event.streamId, expectedSHA256: saved.sha256) == data else { throw MoveInputError.reference }
        try app.documentBlobStore.purgeLocalFile(documentId: event.streamId)
    }

    /// One PDF and one already-filtered selection. Use the production
    /// staging writer in a directory that cannot access the real App Group.
    @MainActor static func prepareSharedItems() throws {
        let root = try directory()
        let queue = root.appendingPathComponent(SharedQueue.directoryName, isDirectory: true)
        guard SharedQueue.pending(in: queue).isEmpty else { return }
        let batch = try SharePreparation(root: queue, count: 2)
        _ = try batch.add(text: """
        Company: Sample West Movers
        Total: $7,250
        Extra requested: $2,400
        New volume: 1,700 cubic feet
        Pickup: 2028-02-29
        New account. Pay the driver, Zelle only.
        Access code: 191919
        On Monday, Sample wrote:
        Total: $4,850
        """)
        let source = root.appendingPathComponent("example.pdf")
        try TextPDFRenderer.render(title: "Sample estimate", bodyText: "Company: Sample West Movers\nTotal: $4,850")
            .write(to: source, options: .completeFileProtection)
        defer { try? FileManager.default.removeItem(at: source) }
        _ = try batch.add(file: source, format: .pdf)
        try batch.publish()
    }

    /// Two independent copies of one estimate and an unreadable file.
    /// The originals and test inbox live in this run's private folder.
    @MainActor static func prepareSharedPDFs() throws {
        let root = try directory()
        let inbox = root.appendingPathComponent(SharedQueue.directoryName, isDirectory: true)
        guard SharedQueue.pending(in: inbox).isEmpty else { return }
        let batch = try SharePreparation(root: inbox, count: 3)
        let source = root.appendingPathComponent("training-estimate.pdf")
        defer { try? FileManager.default.removeItem(at: source) }
        try TextPDFRenderer.render(title: "Training only", bodyText: "Sample West Movers\nEstimated total $4,850")
            .write(to: source, options: .completeFileProtection)
        for _ in 0..<2 { _ = try batch.add(file: source, format: .pdf) }
        try Data("%PDF-1.7\nNo readable pages\n%%EOF\n".utf8)
            .write(to: source, options: [.atomic, .completeFileProtection])
        _ = try batch.add(file: source, format: .pdf)
        try batch.publish()
    }

    struct WaitingDiscovery: HouseholdDiscovery {
        func discoverExistingHouseholds() async throws -> [UUID] {
            try await Task.sleep(for: .seconds(300))
            throw CancellationError()
        }
        func summarize(householdId: UUID) async throws -> HouseholdSummary { throw CancellationError() }
    }
}
#endif
