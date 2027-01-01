/**
 * The gateway's only logging surface. LogFields deliberately has no field that could ever hold
 * document text or any other request content - "Stateless: no disk, no database. Logs hold
 * request id, task, model, tokens, cost, latency and outcome only" (docs/briefs/
 * phase-1b-gateway-quote-extraction.md; ADR-0007). A route handler cannot leak input text through
 * this path even by accident: there is no field to put it in.
 */

export type RequestOutcome =
  | "success"
  | "auth_error"
  | "validation_error"
  | "body_too_large"
  | "rate_limited"
  /** Security review M2: rejected by a route's own per-instance in-flight concurrency cap
   * (inventory_from_capture only) - distinct from `rate_limited`, which is per-token. */
  | "concurrency_limited"
  | "spend_cap_exceeded"
  | "timeout"
  | "provider_error"
  | "internal_error"
  /** POST /v1/lookups/fmcsa only (docs/briefs/phase-1d-fmcsa-lookup.md): no FMCSA carrier or
   * broker matched the given identifier (an upstream 404). */
  | "not_found"
  /** POST /v1/lookups/fmcsa only: FMCSA_WEB_KEY is unset, so the route never attempted a call -
   * distinct from "provider_error", which is a call that was attempted and failed. */
  | "lookup_unavailable"
  /** Mover checks only (ADR-0029): Swytchcode or its rules could not decide a step, so none was
   * taken - distinct from a step that a rule stopped, which is a normal receipt and a success. */
  | "gate_unavailable"
  // TestFlight brief / ADR-0008: POST /v1/auth/{challenge,attest,refresh} outcomes. "An outcome
  // code for each rejection reason" - never the attestation/assertion/challenge/token bytes
  // themselves (SECURITY_BAR 8), only which named check rejected the request.
  /** GATEWAY_TOKEN_SECRET is unset outside production, so none of the three auth routes can
   * issue or verify anything - distinct from "lookup_unavailable" only by which route it's on. */
  | "auth_unavailable"
  /** A presented challenge's MAC didn't verify, or it had already expired. */
  | "challenge_invalid"
  /** A presented challenge verified and hadn't expired, but had already been spent once
   * (ADR-0008: "a challenge works once"). */
  | "challenge_replayed"
  /** The attestation object itself couldn't be parsed as CBOR, or its CBOR/authData shape
   * doesn't match what apple-appattest attestations always have (wrong fmt, too few x5c
   * entries, a short/malformed authData). */
  | "attest_malformed"
  /** The x5c certificate chain didn't verify to the trusted root, or a certificate in it is
   * outside its validity window. */
  | "attest_chain_invalid"
  /** The leaf certificate's nonce extension doesn't equal SHA256(authData || SHA256(challenge)). */
  | "attest_nonce_invalid"
  /** SHA256(credential certificate public key) doesn't equal the presented keyId. */
  | "attest_key_id_invalid"
  /** authData's rpIdHash doesn't equal SHA256(appId). */
  | "attest_app_id_invalid"
  /** authData's counter is nonzero (an attestation's counter must always be 0). */
  | "attest_counter_invalid"
  /** authData's aaguid is neither the production App Attest environment, nor (when
   * GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT is set) the development one. */
  | "attest_environment_invalid"
  /** authData's credentialId doesn't equal the presented keyId. */
  | "attest_credential_id_invalid"
  /** A presented refresh credential's MAC didn't verify, or its payload shape is invalid. */
  | "refresh_credential_invalid"
  /** The assertion object itself couldn't be parsed as CBOR, or its authenticatorData isn't the
   * fixed 37-byte shape an assertion always has. */
  | "assertion_malformed"
  /** The assertion's ECDSA signature doesn't verify against the refresh credential's stored
   * public key. */
  | "assertion_signature_invalid"
  /** The assertion's authenticatorData rpIdHash doesn't equal SHA256(appId). */
  | "assertion_app_id_invalid"
  /** The assertion's counter did not strictly increase past the refresh credential's stored
   * counter. */
  | "assertion_counter_invalid";

export interface LogFields {
  readonly requestId: string;
  readonly task: string;
  /** The last attempt's adapter and model - the one that produced the result, or the one that
   * was still being tried when the request failed. Null when the request never reached a
   * router candidate (for example an auth or validation failure). */
  readonly adapter: string | null;
  readonly model: string | null;
  /** Summed across every router candidate attempt made for this request. Zero when no attempt
   * was made. */
  readonly inputTokens: number;
  readonly outputTokens: number;
  readonly costMicroUsd: number;
  readonly latencyMs: number;
  readonly outcome: RequestOutcome;
  /** Set only on a sampled `auth_error` line (security review N7: "failed-auth flooding") - how
   * many failed-auth attempts were suppressed (not individually logged) since the last one that
   * was. Omitted everywhere else. */
  readonly suppressedAuthFailures?: number;
  /** POST /v1/lookups/fmcsa only (fix round 1, lead principle): which VendorRegistration field(s)
   * this lookup had to resolve as "unknown" because the upstream value didn't match any shape
   * @homer/fmcsa recognizes - the field name only, never the upstream value, so production can
   * tell when an assumption about FMCSA's unconfirmed response shape breaks without this log ever
   * holding response content. Omitted (never an empty array) when nothing was unrecognized, and
   * on every non-fmcsa_lookup task. */
  readonly fmcsaUnrecognizedShapeFields?: readonly string[];
}

export interface Logger {
  log(fields: LogFields): void;
}

/** The real logger: one JSON line per request, to stdout. */
export const consoleLogger: Logger = {
  log(fields) {
    console.log(JSON.stringify(fields));
  },
};
