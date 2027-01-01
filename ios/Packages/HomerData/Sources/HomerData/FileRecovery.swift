import CryptoKit
import Foundation
import HomerDomain

public enum FileRecoveryError: Error, Equatable, Sendable {
    case changed, locked, noBackup, account, notSynced, unavailable
    case unsupported, mismatch, protectedCopy, noSpace, storage, pickFile

    public var guidance: String {
        switch self {
        case .changed: "The file or household changed. Check this move again."
        case .locked: "Homer couldn’t use the household key. Unlock the device and check household sync."
        case .noBackup: "No copy was returned for that file. Check the device that saved it."
        case .account: "Homer couldn’t confirm the same iCloud account. Check household sync before trying again."
        case .notSynced: "There’s no confirmed upload to fetch. Check the device that saved this file."
        case .unavailable: "Couldn’t reach the service. Check the connection or try again later."
        case .unsupported: "Homer can’t verify this file’s details. Keep your original."
        case .mismatch: "That copy doesn’t match the saved file. Keep both versions and check the original device."
        case .protectedCopy: "No preserved file matched. Try another source or check the original device."
        case .noSpace:
            "There are already several unreadable copies here. Homer kept them all. Check the original device."
        case .storage: "Homer couldn’t finish reading or saving the file. Check device storage and try again."
        case .pickFile: "Choose the original PDF in Files. Make sure the file is available on this device."
        }
    }
}

/// The user must choose a single source. A failed attempt never escalates
/// to another source, normal sync or an online analysis request.
public enum OriginalSource: Sendable, Hashable {
    case cloud
    case pdf(URL)
    case preserved
}

public enum RecoveryResult: Equatable, Sendable {
    case alreadyHere, restored
}

public enum CopyService: Equatable, Sendable {
    case iCloud, rehearsal

    public var name: String { self == .iCloud ? "iCloud" : "the practice account" }
}

enum OriginalPermission: Sendable, Equatable {
    case localOnly, pending, unbound
    case bound(String)
}

/// The request deliberately carries no titles, vendor, digest, move or
/// room details. The account comparison and byte cap are local only.
struct OriginalRequest: Equatable, Sendable {
    let household: UUID
    let subject: UUID
    let document: Bool
    let expectedSize: Int
    let account: String

    init(_ file: OriginalFile, account: String) {
        household = file.id.household
        subject = file.id.subject
        document = file.id.document
        expectedSize = BlobDescriptor(file).expectedSize
        self.account = account
    }
}

protocol OriginalDownloading: Sendable {
    var currentAccountID: String? { get async }
    var copyService: CopyService { get }
    func fetchOriginal(_ request: OriginalRequest) async throws -> Data?
}

/// Offer local choices without calling the transport, even for an account
/// status lookup. Current account verification starts only on explicit tap.
public struct RecoveryChoices: Sendable, Equatable {
    public let status: CustodyFileStatus
    public let preserved: Bool
    public let pdf: Bool
    public let service: CopyService?
    public let pending: Bool
    public let guidance: String?
}

public final class FileRecovery: Sendable {
    let store: HouseholdStore
    let keys: any HouseholdKeyStoring
    private let transport: (any OriginalDownloading)?
    private let photos: CaptureBlobStore
    private let pdfs: DocumentBlobStore
    private let session = Lifetime()

    /// Stop and the last local write are ordered. A retired syncer
    /// cannot install into the next household, even for a repeated ID.
    private final class Lifetime: @unchecked Sendable {
        private let lock = NSLock()
        private var stopped = false

        func stop() { lock.withLock { stopped = true } }
        func whileActive(_ body: () throws -> Void) throws {
            try lock.withLock {
                try Task.checkCancellation()
                guard !stopped else { throw FileRecoveryError.changed }
                try body()
            }
        }
    }

    init(
        store: HouseholdStore, keys: any HouseholdKeyStoring, transport: (any OriginalDownloading)?,
        photos: CaptureBlobStore, pdfs: DocumentBlobStore
    ) {
        self.store = store
        self.keys = keys
        self.transport = transport
        self.photos = photos
        self.pdfs = pdfs
    }

    func stop() { session.stop() }
    func checkActive() throws { try session.whileActive {} }

    func local(_ file: OriginalFile) -> ProtectedBlob {
        let subject = file.id.subject
        let url = file.id.document ? pdfs.fileURL(documentId: subject) : photos.fileURL(captureId: subject)
        return ProtectedBlob(url: url)
    }

    func key(_ file: OriginalFile) throws -> SymmetricKey {
        guard let key = try? keys.loadKey(householdId: file.id.household) else { throw FileRecoveryError.locked }
        return key
    }

    @concurrent public func choices(for file: OriginalFile) async throws -> RecoveryChoices {
        try checkActive()
        let permission = try store.originalPermission(file)
        let valid = file.supported && BlobDescriptor(file).valid
        let here = local(file)
        let initial = here.position
        let status: CustodyFileStatus = valid ? BlobDescriptor(file).check(url: here.url, keys: keys) : .unreadable
        let service: CopyService?
        let guidance: String?
        switch permission {
        case .localOnly:
            service = nil
            guidance = "This household is staying on this device."
        case .unbound:
            service = nil
            guidance = "No iCloud account is confirmed for this household. Check sync settings."
        case .pending:
            service = nil
            guidance = FileRecoveryError.notSynced.guidance
        case .bound:
            service = (transport as? any SessionTransport)?.requiresRestart == true ? nil : transport?.copyService
            guidance = service == nil ? "This version can’t request a cloud copy." : nil
        }
        let reason: String?
        if !valid {
            reason = FileRecoveryError.unsupported.guidance
        } else if initial == .inaccessible {
            reason = FileRecoveryError.storage.guidance
        } else if status == .changed {
            reason = FileRecoveryError.changed.guidance
        } else if status != .matches, (try? key(file)) == nil {
            reason = FileRecoveryError.locked.guidance
        } else {
            reason = nil
        }
        let canTry = status != .matches && reason == nil
        guard here.position == initial, try store.originalPermission(file) == permission else {
            throw FileRecoveryError.changed
        }
        try checkActive()
        return RecoveryChoices(
            status: status, preserved: canTry && here.hasSavedCopy, pdf: canTry && file.id.document,
            service: canTry ? service : nil, pending: permission == .pending,
            guidance: status == .matches ? nil : reason ?? guidance)
    }

    private func checkAccount(_ source: any OriginalDownloading, file: OriginalFile, account: String) async throws {
        try checkActive()
        guard try store.originalPermission(file) == .bound(account) else { throw FileRecoveryError.changed }
        guard (source as? any SessionTransport)?.requiresRestart != true,
            await source.currentAccountID == account else { throw FileRecoveryError.account }
        try checkActive()
        guard try store.originalPermission(file) == .bound(account) else { throw FileRecoveryError.changed }
    }

    private func download(_ file: OriginalFile, permission: OriginalPermission) async throws -> Data {
        guard case .bound(let account) = permission else { throw FileRecoveryError.notSynced }
        guard let transport else { throw FileRecoveryError.unavailable }
        try await checkAccount(transport, file: file, account: account)
        let bytes: Data?
        do {
            bytes = try await transport.fetchOriginal(.init(file, account: account))
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as FileRecoveryError {
            throw failure
        } catch {
            throw FileRecoveryError.unavailable
        }
        try await checkAccount(transport, file: file, account: account)
        guard let bytes else { throw FileRecoveryError.noBackup }
        return bytes
    }

    private func selectedPDF(_ url: URL, descriptor: BlobDescriptor, key: SymmetricKey) throws -> Data {
        guard descriptor.kind == .document, url.isFileURL else { throw FileRecoveryError.pickFile }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let contents: Data
        do {
            let source = try SharedQueue.CheckedFile(url, cap: descriptor.count, provider: true)
            contents = try source.contents()
        } catch ShareError.limit {
            throw FileRecoveryError.mismatch
        } catch {
            throw FileRecoveryError.pickFile
        }
        try checkActive()
        guard descriptor.matches(contents) else { throw FileRecoveryError.mismatch }
        return try BlobCipher.seal(
            plaintext: contents, key: key, kind: .document,
            householdId: descriptor.household, recordId: descriptor.subject)
    }

    private func saved(_ file: OriginalFile, descriptor: BlobDescriptor, key: SymmetricKey) throws -> Data {
        for url in local(file).saved {
            try checkActive()
            if let data = try? SharedQueue.CheckedFile(url, cap: descriptor.expectedSize).contents(),
                (try? descriptor.verify(data, key: key)) == true
            {
                return data
            }
        }
        throw FileRecoveryError.protectedCopy
    }

    @concurrent public func restore(_ file: OriginalFile, using source: OriginalSource) async throws -> RecoveryResult {
        try checkActive()
        let descriptor = BlobDescriptor(file)
        guard file.supported, descriptor.valid else { throw FileRecoveryError.unsupported }
        let permission = try store.originalPermission(file)
        let here = local(file)
        let initial = here.position
        guard initial != .inaccessible else { throw FileRecoveryError.storage }
        let startedWith = try key(file)
        let status = descriptor.check(url: here.url, keys: keys)
        try checkActive()
        guard initial == here.position, status != .changed, try store.originalPermission(file) == permission
        else { throw FileRecoveryError.changed }
        if status == .matches { return .alreadyHere }
        if status == .locked { throw FileRecoveryError.locked }
        let remote = transport as? any SessionTransport
        let initialRevision = remote?.accountRevision
        let ciphertext: Data
        switch source {
        case .cloud:
            ciphertext = try await download(file, permission: permission)
        case .pdf(let url):
            ciphertext = try selectedPDF(url, descriptor: descriptor, key: startedWith)
        case .preserved:
            ciphertext = try saved(file, descriptor: descriptor, key: startedWith)
        }
        try checkActive()
        guard try key(file) == startedWith else { throw FileRecoveryError.locked }
        guard (try? descriptor.verify(ciphertext, key: startedWith)) == true else { throw FileRecoveryError.mismatch }
        try checkActive()
        try store.restoreOriginal(file, permission: permission) {
            try self.session.whileActive {
                if case .cloud = source {
                    guard remote?.requiresRestart != true, remote?.accountRevision == initialRevision
                    else { throw FileRecoveryError.account }
                }
                guard try self.key(file) == startedWith else { throw FileRecoveryError.locked }
                try here.install(ciphertext, replacing: initial)
            }
        }
        try checkActive()
        guard descriptor.check(url: here.url, keys: keys) == .matches else { throw FileRecoveryError.storage }
        _ = try store.originalPermission(file)
        try checkActive()
        return .restored
    }
}
