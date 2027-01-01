// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleProtectedCopy.schema.json

import Foundation

/// A portable copy protected by a user-entered password. The version selects fixed platform cryptography parameters. Never send the password or the file to the gateway.
public struct SeattleProtectedCopy: Codable, Hashable, Sendable {
    /// Fixed protection format and authenticated label for the encrypted contents.
    public let format: String
    /// Sixteen fresh random bytes in padded standard base64 for password-based key derivation.
    public let salt: String
    /// Twelve fresh random bytes in standard base64 for AES-GCM.
    public let nonce: String
    /// Ciphertext followed by a sixteen-byte authentication tag in a single standard base64 encoding. The recovered UTF-8 JSON must pass the ordinary portable file checks.
    public let sealed: String

    public init(format: String, salt: String, nonce: String, sealed: String) {
        self.format = format
        self.salt = salt
        self.nonce = nonce
        self.sealed = sealed
    }

    private enum CodingKeys: String, CodingKey {
        case format
        case salt
        case nonce
        case sealed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.format = try container.decode(String.self, forKey: .format)
        self.salt = try container.decode(String.self, forKey: .salt)
        self.nonce = try container.decode(String.self, forKey: .nonce)
        self.sealed = try container.decode(String.self, forKey: .sealed)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(salt, forKey: .salt)
        try container.encode(nonce, forKey: .nonce)
        try container.encode(sealed, forKey: .sealed)
    }

    /// Checks every constraint this type's schema declares (schemas/README.md "Validation
    /// in each language"). Decoding stays lenient; the app calls this before committing an
    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.
    public func validate() throws {
        do {
            let v0 = self.format
            if v0.count < 22 {
                throw ValidationError(pointer: "/format", keyword: "minLength", message: "expected at least 22 character(s), got \(v0.count)")
            }
            if v0.count > 22 {
                throw ValidationError(pointer: "/format", keyword: "maxLength", message: "expected at most 22 character(s), got \(v0.count)")
            }
            if v0.range(of: "^homer[.]seattle/locked/1$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/format", keyword: "pattern", message: "does not match pattern " + "^homer[.]seattle/locked/1$")
            }
        }
        do {
            let v0 = self.salt
            if v0.count < 24 {
                throw ValidationError(pointer: "/salt", keyword: "minLength", message: "expected at least 24 character(s), got \(v0.count)")
            }
            if v0.count > 24 {
                throw ValidationError(pointer: "/salt", keyword: "maxLength", message: "expected at most 24 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/]{22}==$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/salt", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/]{22}==$")
            }
        }
        do {
            let v0 = self.nonce
            if v0.count < 16 {
                throw ValidationError(pointer: "/nonce", keyword: "minLength", message: "expected at least 16 character(s), got \(v0.count)")
            }
            if v0.count > 16 {
                throw ValidationError(pointer: "/nonce", keyword: "maxLength", message: "expected at most 16 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/]{16}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/nonce", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/]{16}$")
            }
        }
        do {
            let v0 = self.sealed
            if v0.count < 24 {
                throw ValidationError(pointer: "/sealed", keyword: "minLength", message: "expected at least 24 character(s), got \(v0.count)")
            }
            if v0.count > 4194328 {
                throw ValidationError(pointer: "/sealed", keyword: "maxLength", message: "expected at most 4194328 character(s), got \(v0.count)")
            }
            if v0.range(of: "^[A-Za-z0-9+/]+={0,2}$", options: .regularExpression) == nil {
                throw ValidationError(pointer: "/sealed", keyword: "pattern", message: "does not match pattern " + "^[A-Za-z0-9+/]+={0,2}$")
            }
        }
    }
}
