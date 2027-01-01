import CommonCrypto
import CryptoKit
import Foundation
import HomerContracts
import HomerDomain

public enum SeattleCopyError: LocalizedError, Equatable {
    case size, unavailable, passphrase, unlock

    public var errorDescription: String? {
        switch self {
        case .size: "Choose a complete Seattle guide copy. The move inside can be up to 3 MB."
        case .unavailable: "Couldn’t read the copy. Choose a local JSON file in Files."
        case .passphrase: "Enter the full password for this copy. Check spaces, accents and capitalization."
        case .unlock: "Couldn’t unlock this copy. Check the password or choose another file."
        }
    }
}

/// Read a single immutable selection while picker access is valid. The only
/// way to get a move from a protected file is through both authenticated
/// decryption and the same untrusted, user-reported SeattleFile import path.
public struct SeattleCopyReader: Sendable {
    private struct Locked: Sendable {
        let salt, nonce, sealed: Data
    }

    public let plain: SeattleFile?
    private let locked: Locked?

    public init(_ url: URL) throws {
        guard url.isFileURL else { throw SeattleCopyError.unavailable }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let bytes: Data
        do {
            bytes = try SharedQueue.CheckedFile(url, cap: SeattleFile.wrappedLimit, provider: true).contents()
        } catch ShareError.limit {
            throw SeattleCopyError.size
        } catch {
            throw SeattleCopyError.unavailable
        }
        try self.init(data: bytes)
    }

    public init(data: Data) throws {
        guard !data.isEmpty, data.count <= SeattleFile.wrappedLimit else { throw SeattleCopyError.size }
        guard let outer = try SeattleFile.protectedCopy(in: data) else {
            plain = try SeattleFile(data: data)
            locked = nil
            return
        }
        func decode(_ input: String, length: ClosedRange<Int>) throws -> Data {
            guard let bytes = Data(base64Encoded: input), length.contains(bytes.count),
                bytes.base64EncodedString() == input
            else { throw SeattleFileError.format }
            return bytes
        }
        locked = Locked(
            salt: try decode(outer.salt, length: 16...16),
            nonce: try decode(outer.nonce, length: 12...12),
            sealed: try decode(outer.sealed, length: 17...(SeattleFile.limit + 16)))
        plain = nil
    }

    static func passwordBytes(_ password: String) throws -> Data {
        guard password.utf8.count <= 8192 else { throw SeattleCopyError.passphrase }
        let canonical = password.precomposedStringWithCanonicalMapping
        guard (15...256).contains(canonical.unicodeScalars.count),
            canonical.unicodeScalars.contains(where: {
                switch $0.properties.generalCategory {
                case .format, .spaceSeparator, .nonspacingMark, .enclosingMark, .spacingMark: false
                default: true
                }
            }),
            !canonical.unicodeScalars.contains(where: {
                $0.value <= 31 || (127...159).contains($0.value) || $0.value == 0x2028 || $0.value == 0x2029
            })
        else { throw SeattleCopyError.passphrase }
        return Data(canonical.utf8)
    }

    /// This version fixes all algorithm choices and bounds. No decoded field
    /// can select an iteration count, key size, mode, or nested envelope.
    static func key(for password: String, salt: Data) throws -> SymmetricKey {
        var input = try passwordBytes(password)
        defer { input.resetBytes(in: 0..<input.count) }
        var output = Data(count: 32)
        defer { output.resetBytes(in: 0..<output.count) }
        let status = output.withUnsafeMutableBytes { bytes in
            input.withUnsafeBytes { text in
                salt.withUnsafeBytes { random in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2), text.bindMemory(to: Int8.self).baseAddress, text.count,
                        random.bindMemory(to: UInt8.self).baseAddress, random.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000,
                        bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count)
                }
            }
        }
        guard status == kCCSuccess else { throw SeattleCopyError.unlock }
        return SymmetricKey(data: output)
    }

    /// Called on a worker. No URLs, passwords, keys, service calls or preview
    /// side effects are retained by the reader.
    public func unlock(_ password: String) throws -> SeattleFile {
        try Task.checkCancellation()
        guard let locked else { throw SeattleFileError.format }
        let key = try Self.key(for: password, salt: locked.salt)
        try Task.checkCancellation()
        var data: Data
        do {
            let box = try AES.GCM.SealedBox(
                nonce: .init(data: locked.nonce),
                ciphertext: locked.sealed.dropLast(16),
                tag: locked.sealed.suffix(16))
            data = try AES.GCM.open(box, using: key, authenticating: Data(SeattleFile.protectedFormat.utf8))
        } catch {
            throw SeattleCopyError.unlock
        }
        defer { data.resetBytes(in: 0..<data.count) }
        try Task.checkCancellation()
        return try SeattleFile(data: data)
    }
}
