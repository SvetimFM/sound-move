// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthError.schema.json

import type { AuthErrorCode } from "./AuthErrorCode";

/** The 401 response body from POST /v1/auth/{challenge,attest,refresh} (correctness review, TestFlight fix round 1). Every other error status from these routes (400 validation, 413 too large, 429 rate limited, 503 unavailable) keeps the plain { error } shape every other gateway route uses - only a 401 from these three routes carries this machine-readable code, so a client can tell a stale challenge (fetch a new one and retry once) apart from a rejected key (discard it and attest again) without parsing the human-readable message. */
export interface AuthError {
  /** A human-readable summary - never includes the attestation, assertion, challenge or any credential bytes. */
  error: string;
  /** Which of the five reasons this 401 was - see AuthErrorCode. */
  code: AuthErrorCode;
}
