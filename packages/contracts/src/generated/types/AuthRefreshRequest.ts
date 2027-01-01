// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthRefreshRequest.schema.json

/** The request body for POST /v1/auth/refresh (ADR-0008): trades a stored refresh credential plus a fresh App Attest assertion for a new access token and refresh credential. */
export interface AuthRefreshRequest {
  /** The compact, MACed refresh credential the app stored in the Keychain from a previous attest or refresh response - carries the attested public key, key id and last-seen counter, never trusted without its MAC verifying. */
  refreshCredential: string;
  /** The CBOR assertion DCAppAttestService.generateAssertion(_:clientDataHash:) returned (base64) - { signature, authenticatorData }, signed by the attested key over this challenge. */
  assertion: string;
  /** The exact challenge token returned by POST /v1/auth/challenge that this assertion was computed over. */
  challenge: string;
}
