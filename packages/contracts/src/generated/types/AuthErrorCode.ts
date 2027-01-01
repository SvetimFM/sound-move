// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthErrorCode.schema.json

/** A machine-readable reason one of POST /v1/auth/{challenge,attest,refresh} rejected a request (correctness review, TestFlight fix round 1). The human `error` string in AuthError may change wording; this is what client code switches on. `challenge_invalid` covers a malformed, tampered or expired challenge; `challenge_replayed` means that exact challenge was already used once (ADR-0008: "a challenge works once"). Both mean: fetch a new challenge and retry once. `credential_invalid` means the presented refreshCredential itself is no good (tampered, unknown secret, or a development-environment credential rejected because GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT is off) - discard it and attest fresh. `assertion_invalid` means the App Attest assertion itself failed to verify against the stored credential - also discard and attest fresh. `attestation_invalid` means the App Attest attestation itself failed to verify - discard the generated key and attest again with a new one. */
export type AuthErrorCode = "challenge_invalid" | "challenge_replayed" | "credential_invalid" | "assertion_invalid" | "attestation_invalid";

export const AuthErrorCodeValues = ["challenge_invalid", "challenge_replayed", "credential_invalid", "assertion_invalid", "attestation_invalid"] as const;
