import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Testing

@testable import HomerData

/// Isolated Application Support layout and real SQLite. Keys and the
/// optional second phone's communications are in memory.
struct OfflineHouse: Sendable {
    let folder: URL
    let household: SeattleTestMove
    let keys: InMemoryHouseholdKeyStore
    let files: HouseholdStorage
    let tracking: InMemorySyncTransport
    let sync: HouseholdSyncer

    init(cloud: InMemoryCloud = .init(), consumed: Bool = false) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        keys = InMemoryHouseholdKeyStore()
        files = try HouseholdStorage(root: folder, keyStore: keys)
        household = try SeattleTestMove(files.store)
        tracking = InMemorySyncTransport(cloud: cloud, householdId: household.householdID, blobDeltasConsumed: consumed)
        sync = HouseholdSyncer(
            store: files.store, transport: tracking, keyStore: keys, blobStore: files.captures,
            documentBlobStore: files.documents)
    }

    var owner: UUID { household.householdID }
    var move: UUID { household.moveID }
    var store: HouseholdStore { files.store }
    var list: OfflineList { get throws { try store.offlineList(move: move, household: owner) } }
    var recovery: FileRecovery { sync.recovery }
    var key: SymmetricKey { get throws { try keys.keyCreatingIfNeeded(householdId: owner) } }
    var trail: CustodyTrail { get throws { try store.custodyTrail(move: move, household: owner) } }

    func recovery(_ source: (any OriginalDownloading)?) -> FileRecovery {
        FileRecovery(store: store, keys: keys, transport: source, photos: files.captures, pdfs: files.documents)
    }
    func close() {
        sync.shutdown()
        try? FileManager.default.removeItem(at: folder)
    }

    func file(_ subject: UUID) throws -> OriginalFile {
        try #require(list.files.first { $0.id.subject == subject })
    }

    func plain(_ data: Data) throws -> URL {
        let chosen = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension("pdf")
        try data.write(to: chosen)
        return chosen
    }

    func addPDF(_ body: String = "Company: Testing only\nTotal: $1,234.56\nPickup: 2/5/2027") throws -> (
        OriginalFile, Data
    ) {
        let data = TextPDFRenderer.render(title: "Practice agreement", bodyText: body)
        let digest = DocumentBlobStore.sha256Hex(data)
        let event = try DocumentCommands.recordDocumentReceived(
            householdId: owner, moveId: move,
            sha256: digest, pageCount: 1, byteCount: data.count, channel: .fileImport,
            receivedAt: Date(), context: household.command())
        _ = try key
        try files.documents.encryptAndSave(plaintext: data, householdId: owner, documentId: event.streamId)
        try store.appendLocalMedia(event)
        return try (file(event.streamId), data)
    }

    func capture(_ data: Data, shared: Bool = false, measure: Bool = false, point: CustodyPoint = .pickup) throws
        -> OriginalFile
    {
        let event = try Commands.addCapture(
            householdId: owner, homeId: household.board.move.originHomeId,
            roomId: household.roomID, moveId: shared ? nil : move, mediaType: measure ? .roomplanSummary : .jpeg,
            widthPx: measure ? nil : 3, heightPx: measure ? nil : 3, byteCount: data.count,
            sha256: DocumentBlobStore.sha256Hex(data), takenAt: Date(), custodyPoint: point,
            source: measure ? .roomplanScan : .camera, context: household.command())[0]
        _ = try key
        try files.captures.encryptAndSave(plaintext: data, householdId: owner, captureId: event.streamId)
        try store.appendLocalMedia(event)
        return try file(event.streamId)
    }

    func bind(_ account: String = InMemorySyncTransport.defaultAccountID) throws {
        try store.bindAccountIfNeeded(householdId: owner, accountID: account)
    }

    func remove(_ file: OriginalFile) throws {
        if file.id.document {
            try sync.deleteDocument(householdId: owner, documentId: file.id.subject, context: household.command())
        } else {
            try sync.deleteCapture(householdId: owner, captureId: file.id.subject, context: household.command())
        }
    }
}

actor RecordingRead: OriginalDownloading {
    nonisolated let copyService: CopyService = .rehearsal
    private(set) var accounts = 0
    private(set) var requests = [OriginalRequest]()
    let account: String?
    let after: String?
    private var read: @Sendable (OriginalRequest) async throws -> Data?

    init(
        account: String? = InMemorySyncTransport.defaultAccountID,
        after: String? = InMemorySyncTransport.defaultAccountID,
        read: @escaping @Sendable (OriginalRequest) async throws -> Data? = { _ in nil }
    ) {
        self.account = account
        self.after = after
        self.read = read
    }

    func onRead(_ action: @escaping @Sendable (OriginalRequest) async throws -> Data?) { read = action }

    var currentAccountID: String? {
        accounts += 1
        return requests.isEmpty ? account : after
    }

    func fetchOriginal(_ request: OriginalRequest) async throws -> Data? {
        requests.append(request)
        return try await read(request)
    }
}
