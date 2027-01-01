/**
 * Compact, versioned, MACed tokens (ADR-0008: "All are compact MACed strings with a version
 * prefix") - the gateway's only form of state for challenges, access tokens and refresh
 * credentials. Nothing here is ever stored: a token is just its own payload plus a MAC over that
 * payload, verified fresh on every request, which is what keeps the gateway stateless (ADR-0007)
 * while still being able to reject a tampered or expired one.
 *
 * Keys are separated by purpose (SECURITY_BAR 5, "one key never serves two purposes"): each
 * purpose's MAC key is derived from `GATEWAY_TOKEN_SECRET` with HKDF under its own label
 * (`deriveTokenKey`), so a challenge-signing key can never also verify an access token or a
 * refresh credential even if the raw secret were somehow reused for something else.
 */
import { createHmac, hkdfSync, timingSafeEqual } from "node:crypto";

export class TokenError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "TokenError";
  }
}

const TOKEN_VERSION = "v1";
const HKDF_HASH = "sha256";
const HKDF_KEY_LENGTH = 32;
const MAC_HASH = "sha256";

/** Every purpose this gateway ever derives a MAC key for, each its own HKDF `info` label
 * (SECURITY_BAR 5) - adding a new one here can never collide with an existing label's bytes,
 * since each is a distinct, explicit string. */
export type TokenPurpose = "challenge" | "access-token" | "refresh-credential";

const HKDF_INFO_LABEL: Readonly<Record<TokenPurpose, string>> = {
  challenge: "homer-gateway-challenge-v1",
  "access-token": "homer-gateway-access-token-v1",
  "refresh-credential": "homer-gateway-refresh-credential-v1",
};

/** Derives one purpose's 32-byte MAC key from a single raw secret entry (one of
 * `GATEWAY_TOKEN_SECRET`'s comma-separated entries) via HKDF-SHA256, with no salt (the secret
 * itself already has at least 32 bytes of entropy - `env.ts`'s own length check - so an HKDF salt
 * would add no real benefit here) and this purpose's own `info` label. */
export function deriveTokenKey(secret: string, purpose: TokenPurpose): Buffer {
  const derived = hkdfSync(
    HKDF_HASH,
    Buffer.from(secret, "utf8"),
    Buffer.alloc(0),
    Buffer.from(HKDF_INFO_LABEL[purpose], "utf8"),
    HKDF_KEY_LENGTH,
  );
  return Buffer.from(derived);
}

/** Derives every secret entry's key for `purpose`, in the same order as `secrets` - "the first
 * entry signs, every entry verifies" (ADR-0008), so `secrets[0]`'s derived key is always the one
 * `encodeToken` uses, while `decodeToken` tries all of them in order (supporting rotation: an old
 * and a new secret both verify during rollover). */
export function deriveTokenKeys(secrets: readonly string[], purpose: TokenPurpose): Buffer[] {
  return secrets.map((secret) => deriveTokenKey(secret, purpose));
}

function base64UrlEncode(buf: Buffer): string {
  return buf.toString("base64url");
}

function base64UrlDecode(value: string): Buffer | null {
  // `Buffer.from(_, "base64url")` never throws on malformed input - it just decodes whatever it
  // can - so malformed base64url isn't caught here; it's caught by the MAC mismatch that
  // decoding garbage bytes and re-deriving the signing input will produce, or (for the JSON
  // payload itself) by `JSON.parse` throwing in `decodeToken` below. A quick character-class
  // check still rejects the obviously-wrong case early rather than paying for a Buffer allocation
  // and an HMAC per malformed candidate.
  if (!/^[A-Za-z0-9_-]*$/.test(value)) return null;
  return Buffer.from(value, "base64url");
}

function mac(key: Buffer, signingInput: string): Buffer {
  return createHmac(MAC_HASH, key).update(signingInput, "utf8").digest();
}

/** Encodes `payload` as `"v1.<base64url(JSON payload)>.<base64url(HMAC-SHA256)>"`, MACed with
 * `signingKey` (always the purpose's *first* secret's derived key - see `deriveTokenKeys`). */
export function encodeToken(payload: unknown, signingKey: Buffer): string {
  const body = base64UrlEncode(Buffer.from(JSON.stringify(payload), "utf8"));
  const signingInput = `${TOKEN_VERSION}.${body}`;
  const signature = base64UrlEncode(mac(signingKey, signingInput));
  return `${signingInput}.${signature}`;
}

/** Decodes and verifies a token encoded by `encodeToken`, trying each of `verificationKeys` in
 * turn (every secret's derived key verifies, per ADR-0008). Returns `null` - never throws - for
 * any reason the token is not acceptable: wrong shape, an unknown version (SECURITY_BAR 6, "fail
 * closed... unknown versions... reject"), malformed base64url, a MAC that matches no key, or a
 * payload that isn't valid JSON. The caller decides what "not acceptable" means (expired,
 * tampered, wrong purpose - this function only proves "this exact string was produced by one of
 * these keys for this exact payload", nothing about the payload's own fields).
 *
 * The MAC comparison is constant-time (SECURITY_BAR 4): `timingSafeEqual` over two fixed 32-byte
 * SHA-256 digests. A `providedMac` of any *other* length never reaches `timingSafeEqual` at all -
 * comparing public lengths (not secret-dependent content) leaks nothing a timing side channel
 * could use, since every genuine MAC for every key is the same fixed length regardless of which
 * key matched. */
export function decodeToken<T>(token: string, verificationKeys: readonly Buffer[]): T | null {
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  const [version, body, macPart] = parts as [string, string, string];
  if (version !== TOKEN_VERSION) return null;

  const providedMac = base64UrlDecode(macPart);
  if (!providedMac) return null;

  const signingInput = `${version}.${body}`;
  let matchedKey: Buffer | null = null;
  for (const key of verificationKeys) {
    const expected = mac(key, signingInput);
    if (expected.length === providedMac.length && timingSafeEqual(expected, providedMac)) {
      matchedKey = key;
      break;
    }
  }
  if (!matchedKey) return null;

  const bodyBytes = base64UrlDecode(body);
  if (!bodyBytes) return null;
  try {
    return JSON.parse(bodyBytes.toString("utf8")) as T;
  } catch {
    return null;
  }
}
