// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthChallengeResponse.schema.json

/** The response to POST /v1/auth/challenge (ADR-0008): a fresh, short-lived challenge the app attests or asserts over. Stateless and MACed by the gateway - never stored, only verified when presented back. */
export interface AuthChallengeResponse {
  /** A compact, versioned, MACed token (base64/base64url alphabet) carrying a random nonce and this challenge's own expiry. The app passes it back unmodified to POST /v1/auth/attest or POST /v1/auth/refresh, computing SHA256(challenge) as App Attest's clientDataHash. */
  challenge: string;
  /** When this challenge stops being accepted (5 minutes after issuance - ADR-0008). */
  expiresAt: string;
}
