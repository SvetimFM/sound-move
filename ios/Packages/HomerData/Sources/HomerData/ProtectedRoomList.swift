import CryptoKit
import Foundation
import HomerContracts
import HomerDomain
import Security

/// Holds one checked selection. Neither the filename nor the selected URL
/// is kept. The outer label is also authenticated by the platform library.
struct ProtectedRoomList: Sendable {
    let salt, nonce, sealed: Data

    static func bytes(_ url: URL) throws -> Data {
        guard url.isFileURL else { throw PhoneListError.unavailable }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            return try SharedQueue.CheckedFile(url, cap: PhoneListFile.wrappedLimit, provider: true).contents()
        } catch ShareError.limit { throw PhoneListError.format } catch { throw PhoneListError.unavailable }
    }

    init(_ data: Data) throws {
        let copy = try PhoneListFile.inspect(data)
        func decode(_ text: String, _ range: ClosedRange<Int>) throws -> Data {
            guard let value = Data(base64Encoded: text), range.contains(value.count),
                value.base64EncodedString() == text
            else { throw PhoneListError.format }
            return value
        }
        salt = try decode(copy.salt, 16...16)
        nonce = try decode(copy.nonce, 12...12)
        sealed = try decode(copy.sealed, 17...(RoomList.limit + 16))
    }

    func open(_ password: String) throws -> [RoomListRow] {
        try Task.checkCancellation()
        var data: Data
        do {
            let key = try SeattleCopyReader.key(for: password, salt: salt)
            try Task.checkCancellation()
            let box = try AES.GCM.SealedBox(
                nonce: .init(data: nonce), ciphertext: sealed.dropLast(16), tag: sealed.suffix(16))
            data = try AES.GCM.open(box, using: key, authenticating: Data(PhoneListFile.format.utf8))
        } catch is CancellationError { throw CancellationError() } catch { throw PhoneListError.unlock }
        defer { data.resetBytes(in: 0..<data.count) }
        try Task.checkCancellation()
        return try PhoneListFile.read(data)
    }

    private static func password(_ first: String, _ again: String) throws {
        var a = Data()
        var b = Data()
        defer {
            a.resetBytes(in: 0..<a.count)
            b.resetBytes(in: 0..<b.count)
        }
        do {
            a = try SeattleCopyReader.passwordBytes(first)
            b = try SeattleCopyReader.passwordBytes(again)
        } catch { throw PhoneListError.password }
        guard a == b else { throw PhoneListError.match }
    }

    /// Shared KDF and password rules with a whole-move copy. Fresh random
    /// inputs are generated on the phone for every preparation, including retry.
    static func prepare(_ review: PhoneList, _ first: String, _ again: String) throws -> Data {
        try Task.checkCancellation()
        try password(first, again)
        var data = try review.approvedData()
        defer { data.resetBytes(in: 0..<data.count) }
        do {
            var salt = Data(count: 16)
            let result = salt.withUnsafeMutableBytes { bytes -> OSStatus in
                guard let start = bytes.baseAddress else { return errSecParam }
                return SecRandomCopyBytes(kSecRandomDefault, bytes.count, start)
            }
            guard result == errSecSuccess else { throw PhoneListError.protect }
            let key = try SeattleCopyReader.key(for: first, salt: salt)
            try Task.checkCancellation()
            let box = try AES.GCM.seal(data, using: key, authenticating: Data(PhoneListFile.format.utf8))
            let nonce = box.nonce.withUnsafeBytes { Data($0) }
            let value = SeattleProtectedList(
                format: PhoneListFile.format,
                salt: salt.base64EncodedString(), nonce: nonce.base64EncodedString(),
                sealed: (box.ciphertext + box.tag).base64EncodedString())
            let bytes = try HomerJSON.encoder.encode(value)
            _ = try Self(bytes)
            return bytes
        } catch is CancellationError { throw CancellationError() } catch { throw PhoneListError.protect }
    }
}
