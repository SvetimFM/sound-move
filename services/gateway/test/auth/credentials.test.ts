import { createHash } from "node:crypto";
import { describe, expect, it } from "vitest";
import {
  decodeAccessToken,
  decodeRefreshCredential,
  encodeAccessToken,
  encodeRefreshCredential,
  installIdForKeyId,
} from "../../src/auth/credentials";
import { deriveTokenKeys, encodeToken } from "../../src/auth/tokens";

const SECRET_A = "a".repeat(32);
const SECRET_B = "b".repeat(40);

describe("installIdForKeyId", () => {
  it("is SHA256 of the key id bytes, hex-encoded", () => {
    const keyId = Buffer.from("some-key-id", "utf8");
    expect(installIdForKeyId(keyId)).toBe(createHash("sha256").update(keyId).digest("hex"));
  });

  it("is deterministic and distinct per key id", () => {
    expect(installIdForKeyId(Buffer.from("a"))).toBe(installIdForKeyId(Buffer.from("a")));
    expect(installIdForKeyId(Buffer.from("a"))).not.toBe(installIdForKeyId(Buffer.from("b")));
  });
});

describe("access token", () => {
  const signingKey = deriveTokenKeys([SECRET_A], "access-token")[0] as Buffer;

  it("round-trips and expires 30 minutes after issuance", () => {
    const now = 1_000_000;
    const { token, expiresAtMs } = encodeAccessToken("install-1", signingKey, now);
    expect(expiresAtMs).toBe(now + 30 * 60 * 1000);
    expect(decodeAccessToken(token, [SECRET_A], now)).toEqual({
      installId: "install-1",
      exp: expiresAtMs,
    });
  });

  it("is rejected once expired", () => {
    const now = 1_000_000;
    const { token, expiresAtMs } = encodeAccessToken("install-1", signingKey, now);
    expect(decodeAccessToken(token, [SECRET_A], expiresAtMs)).toBeNull();
  });

  it("is never accepted as a refresh credential (purpose separation)", () => {
    const { token } = encodeAccessToken("install-1", signingKey, 0);
    expect(decodeRefreshCredential(token, [SECRET_A])).toBeNull();
  });

  it("is rejected against the wrong secret", () => {
    const { token } = encodeAccessToken("install-1", signingKey, 0);
    expect(decodeAccessToken(token, [SECRET_B], 0)).toBeNull();
  });

  it("rejects garbage without throwing", () => {
    expect(() => decodeAccessToken("garbage", [SECRET_A], 0)).not.toThrow();
    expect(decodeAccessToken("garbage", [SECRET_A], 0)).toBeNull();
  });
});

describe("refresh credential", () => {
  const signingKey = deriveTokenKeys([SECRET_A], "refresh-credential")[0] as Buffer;

  it("round-trips", () => {
    const token = encodeRefreshCredential(
      { keyId: "key-1", publicKey: "cHVia2V5", counter: 3, env: "production" },
      signingKey,
    );
    expect(decodeRefreshCredential(token, [SECRET_A])).toEqual({
      keyId: "key-1",
      publicKey: "cHVia2V5",
      counter: 3,
      env: "production",
    });
  });

  it("never expires on its own (no exp field) - only its MAC gates it", () => {
    const token = encodeRefreshCredential(
      { keyId: "key-1", publicKey: "cHVia2V5", counter: 0, env: "production" },
      signingKey,
    );
    // No clock parameter at all - unlike decodeAccessToken/verifyChallenge.
    expect(decodeRefreshCredential(token, [SECRET_A])).not.toBeNull();
  });

  it("is never accepted as an access token (purpose separation)", () => {
    const token = encodeRefreshCredential(
      { keyId: "key-1", publicKey: "cHVia2V5", counter: 0, env: "production" },
      signingKey,
    );
    expect(decodeAccessToken(token, [SECRET_A], 0)).toBeNull();
  });

  it("rejects a payload missing a required field", () => {
    const token = encodeRefreshCredential(
      { keyId: "", publicKey: "cHVia2V5", counter: 0, env: "production" },
      signingKey,
    );
    expect(decodeRefreshCredential(token, [SECRET_A])).toBeNull();
  });

  it("rejects a negative or non-integer counter", () => {
    const negative = encodeRefreshCredential(
      { keyId: "k", publicKey: "p", counter: -1, env: "production" },
      signingKey,
    );
    expect(decodeRefreshCredential(negative, [SECRET_A])).toBeNull();
    const fractional = encodeRefreshCredential(
      { keyId: "k", publicKey: "p", counter: 1.5, env: "production" },
      signingKey,
    );
    expect(decodeRefreshCredential(fractional, [SECRET_A])).toBeNull();
  });

  it("rejects a tampered credential", () => {
    const token = encodeRefreshCredential(
      { keyId: "key-1", publicKey: "cHVia2V5", counter: 0, env: "production" },
      signingKey,
    );
    expect(decodeRefreshCredential(`${token}x`, [SECRET_A])).toBeNull();
  });

  // Security review L2: the environment travels with the credential so a later refresh can
  // reject a development credential once GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT is off - see
  // routes.test.ts for the end-to-end rejection; these cover `decodeRefreshCredential`'s own
  // validation of the field.
  describe("env (security review L2)", () => {
    it("round-trips 'development'", () => {
      const token = encodeRefreshCredential(
        { keyId: "key-1", publicKey: "cHVia2V5", counter: 0, env: "development" },
        signingKey,
      );
      expect(decodeRefreshCredential(token, [SECRET_A])?.env).toBe("development");
    });

    it("rejects a payload whose env is neither 'production' nor 'development'", () => {
      const token = encodeToken(
        { keyId: "key-1", publicKey: "cHVia2V5", counter: 0, env: "staging" },
        signingKey,
      );
      expect(decodeRefreshCredential(token, [SECRET_A])).toBeNull();
    });

    it("rejects a payload missing env entirely (an older-shaped token)", () => {
      const token = encodeToken({ keyId: "key-1", publicKey: "cHVia2V5", counter: 0 }, signingKey);
      expect(decodeRefreshCredential(token, [SECRET_A])).toBeNull();
    });
  });
});
