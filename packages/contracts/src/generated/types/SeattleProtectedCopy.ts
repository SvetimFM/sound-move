// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleProtectedCopy.schema.json

/** A portable copy protected by a user-entered password. The version selects fixed platform cryptography parameters. Never send the password or the file to the gateway. */
export interface SeattleProtectedCopy {
  /** Fixed protection format and authenticated label for the encrypted contents. */
  format: string;
  /** Sixteen fresh random bytes in padded standard base64 for password-based key derivation. */
  salt: string;
  /** Twelve fresh random bytes in standard base64 for AES-GCM. */
  nonce: string;
  /** Ciphertext followed by a sixteen-byte authentication tag in a single standard base64 encoding. The recovered UTF-8 JSON must pass the ordinary portable file checks. */
  sealed: string;
}
