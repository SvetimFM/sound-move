/**
 * The two credentials `POST /v1/auth/attest` and `POST /v1/auth/refresh` issue (ADR-0008), both
 * compact MACed tokens (`./tokens.ts`) under their own purpose label - an access token is never
 * accepted as a refresh credential or vice versa, even though both are just strings on the wire.
 */
import { createHash } from "node:crypto";
import { decodeToken, deriveTokenKeys, encodeToken } from "./tokens";

const ACCESS_TOKEN_LIFETIME_MS = 30 * 60 * 1000;

export interface AccessTokenPayload {
  /** A hash of the install's key id (ADR-0008: "It names the install by a hash of the key id,
   * which also keys the rate limiter") - never the key id itself, so an access token alone
   * cannot be used to recompute or look up the raw key id. */
  readonly installId: string;
  readonly exp: number;
}

export interface RefreshCredentialPayload {
  /** The attested key's id, base64 - compared directly against a presented attestation/
   * assertion's own key id; never hashed here (unlike `installId` above), since the gateway
   * does need the real value to re-verify a later assertion's `credentialId`. */
  readonly keyId: string;
  /** The attested public key, as SubjectPublicKeyInfo DER, base64 - what an assertion's
   * signature is verified against on refresh. */
  readonly publicKey: string;
  /** The counter value last seen for this credential (0 right after attestation; the assertion's
   * own counter after every subsequent refresh). */
  readonly counter: number;
  /** Security review L2: which App Attest environment this credential was originally attested
   * in (`AttestationResult.environment`, `./app-attest.ts`) - carried forward unchanged on every
   * refresh. A refresh credential never expires on its own (this type's own doc comment), so
   * without this a development-environment credential attested while
   * `GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT` was on would keep refreshing forever after that flag
   * was turned back off; `./routes.ts`'s `handleRefresh` rejects a "development" credential
   * outright whenever the flag is off. */
  readonly env: "production" | "development";
}

/** `SHA256(keyId bytes)`, hex - the rate limiter and access-token `installId` both key on this,
 * never the raw key id (ADR-0008). */
export function installIdForKeyId(keyId: Buffer): string {
  return createHash("sha256").update(keyId).digest("hex");
}

export function encodeAccessToken(
  installId: string,
  signingKey: Buffer,
  nowMs: number,
): { token: string; expiresAtMs: number } {
  const exp = nowMs + ACCESS_TOKEN_LIFETIME_MS;
  const payload: AccessTokenPayload = { installId, exp };
  return { token: encodeToken(payload, signingKey), expiresAtMs: exp };
}

/** Decodes and verifies an access token, returning its payload only if the MAC matches one of
 * `secrets`' derived keys *and* it has not expired as of `nowMs` - never throws (SECURITY_BAR 6).
 */
export function decodeAccessToken(
  token: string,
  secrets: readonly string[],
  nowMs: number,
): AccessTokenPayload | null {
  const keys = deriveTokenKeys(secrets, "access-token");
  const payload = decodeToken<AccessTokenPayload>(token, keys);
  if (!payload) return null;
  if (typeof payload.installId !== "string" || payload.installId.length === 0) return null;
  if (typeof payload.exp !== "number" || !Number.isFinite(payload.exp)) return null;
  if (payload.exp <= nowMs) return null;
  return payload;
}

export function encodeRefreshCredential(
  payload: RefreshCredentialPayload,
  signingKey: Buffer,
): string {
  return encodeToken(payload, signingKey);
}

/** Decodes and verifies a refresh credential's MAC - never throws. Unlike an access token or a
 * challenge, a refresh credential carries no expiry of its own (ADR-0008 names none): it stays
 * valid for as long as its MAC verifies, which is exactly as long as `GATEWAY_TOKEN_SECRET` keeps
 * including the secret entry that signed it. */
export function decodeRefreshCredential(
  token: string,
  secrets: readonly string[],
): RefreshCredentialPayload | null {
  const keys = deriveTokenKeys(secrets, "refresh-credential");
  const payload = decodeToken<RefreshCredentialPayload>(token, keys);
  if (!payload) return null;
  if (typeof payload.keyId !== "string" || payload.keyId.length === 0) return null;
  if (typeof payload.publicKey !== "string" || payload.publicKey.length === 0) return null;
  if (
    typeof payload.counter !== "number" ||
    !Number.isInteger(payload.counter) ||
    payload.counter < 0
  )
    return null;
  if (payload.env !== "production" && payload.env !== "development") return null;
  return payload;
}
