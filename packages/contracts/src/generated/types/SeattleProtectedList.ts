// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleProtectedList.schema.json

/** An explicitly reviewed inventory list for a separate move. The fixed authenticated label selects the list reader. This file never represents the entire move or goes to the gateway. */
export interface SeattleProtectedList {
  /** Fixed protection format and authenticated label for the encrypted contents. */
  format: string;
  /** Sixteen fresh random bytes in padded standard base64 for password-based key derivation. */
  salt: string;
  /** Twelve fresh random bytes in standard base64 for AES-GCM. */
  nonce: string;
  /** A canonical, six-column UTF-8 room list up to 128 KiB. Ciphertext followed by a sixteen-byte authentication tag in one padded standard base64 string. Verify the opened size, room list grammar and canonical representation before review. */
  sealed: string;
}
