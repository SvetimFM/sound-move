// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthAttestRequest.schema.json

/** The request body for POST /v1/auth/attest (ADR-0008): the app's first-run proof that it is a genuine install, over a challenge it just received. All three fields are base64. */
export interface AuthAttestRequest {
  /** The App Attest key identifier DCAppAttestService.generateKey() returned (base64 of SHA256 of the key's public key). */
  keyId: string;
  /** The CBOR attestation object DCAppAttestService.attestKey(_:clientDataHash:) returned (base64) - fmt "apple-appattest", an attStmt.x5c certificate chain, and authData. */
  attestation: string;
  /** The exact challenge token returned by POST /v1/auth/challenge that this attestation was computed over. */
  challenge: string;
}
