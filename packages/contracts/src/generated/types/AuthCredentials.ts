// GENERATED FILE - do not edit.
// Source: schemas/gateway/AuthCredentials.schema.json

/** The response to both POST /v1/auth/attest and POST /v1/auth/refresh (ADR-0008): a fresh access token for calling task and lookup routes, plus a fresh refresh credential to store in place of the one just spent. Neither is stored by the gateway - both are compact, MACed, self-contained tokens. */
export interface AuthCredentials {
  /** Bearer token for POST /v1/tasks/* and POST /v1/lookups/* for the next 30 minutes. */
  accessToken: string;
  /** When accessToken stops being accepted (30 minutes after issuance - ADR-0008). */
  accessExpiresAt: string;
  /** Replaces whatever refresh credential the app had stored; carries the attested public key, key id and the counter last seen, MACed by the gateway. */
  refreshCredential: string;
}
