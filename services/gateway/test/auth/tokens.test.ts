import { createHmac } from "node:crypto";
import { describe, expect, it } from "vitest";
import {
  decodeToken,
  deriveTokenKey,
  deriveTokenKeys,
  encodeToken,
  type TokenPurpose,
} from "../../src/auth/tokens";

const SECRET_A = "a".repeat(32);
const SECRET_B = "b".repeat(40);

describe("deriveTokenKey / deriveTokenKeys", () => {
  it("is deterministic for the same secret and purpose", () => {
    expect(deriveTokenKey(SECRET_A, "challenge")).toEqual(deriveTokenKey(SECRET_A, "challenge"));
  });

  it("derives a different key per purpose (SECURITY_BAR 5: one key never serves two purposes)", () => {
    const purposes: TokenPurpose[] = ["challenge", "access-token", "refresh-credential"];
    const keys = purposes.map((purpose) => deriveTokenKey(SECRET_A, purpose));
    expect(keys[0]).not.toEqual(keys[1]);
    expect(keys[1]).not.toEqual(keys[2]);
    expect(keys[0]).not.toEqual(keys[2]);
  });

  it("derives a different key for a different secret", () => {
    expect(deriveTokenKey(SECRET_A, "challenge")).not.toEqual(
      deriveTokenKey(SECRET_B, "challenge"),
    );
  });

  it("derives one 32-byte key per secret, in order", () => {
    const keys = deriveTokenKeys([SECRET_A, SECRET_B], "challenge");
    expect(keys).toHaveLength(2);
    expect(keys[0]).toEqual(deriveTokenKey(SECRET_A, "challenge"));
    expect(keys[1]).toEqual(deriveTokenKey(SECRET_B, "challenge"));
    expect(keys[0]?.length).toBe(32);
  });
});

describe("encodeToken / decodeToken", () => {
  const key = deriveTokenKey(SECRET_A, "challenge");

  it("round-trips a payload", () => {
    const token = encodeToken({ nonce: "abc", exp: 123 }, key);
    expect(decodeToken<{ nonce: string; exp: number }>(token, [key])).toEqual({
      nonce: "abc",
      exp: 123,
    });
  });

  it("is prefixed with the version", () => {
    const token = encodeToken({ a: 1 }, key);
    expect(token.startsWith("v1.")).toBe(true);
  });

  it("verifies against any key in the list (rotation: the first entry signs, every entry verifies)", () => {
    const oldKey = deriveTokenKey(SECRET_A, "challenge");
    const newKey = deriveTokenKey(SECRET_B, "challenge");
    const token = encodeToken({ a: 1 }, oldKey);
    expect(decodeToken(token, [newKey, oldKey])).toEqual({ a: 1 });
  });

  it("rejects an unknown version prefix (fail closed on unknown versions)", () => {
    const token = encodeToken({ a: 1 }, key);
    const tampered = `v2.${token.slice(3)}`;
    expect(decodeToken(tampered, [key])).toBeNull();
  });

  it("rejects a token with the wrong number of segments", () => {
    expect(decodeToken("v1.onlyonepart", [key])).toBeNull();
    expect(decodeToken("v1.a.b.c", [key])).toBeNull();
  });

  it("rejects a tampered payload (MAC no longer matches)", () => {
    const token = encodeToken({ a: 1 }, key);
    const parts = token.split(".");
    const tamperedBody = Buffer.from(JSON.stringify({ a: 2 }), "utf8").toString("base64url");
    const tampered = `${parts[0]}.${tamperedBody}.${parts[2]}`;
    expect(decodeToken(tampered, [key])).toBeNull();
  });

  it("rejects a tampered MAC", () => {
    const token = encodeToken({ a: 1 }, key);
    const parts = token.split(".");
    const tampered = `${parts[0]}.${parts[1]}.${(parts[2] as string).slice(0, -2)}xx`;
    expect(decodeToken(tampered, [key])).toBeNull();
  });

  it("rejects a MAC of the wrong length", () => {
    const token = encodeToken({ a: 1 }, key);
    const parts = token.split(".");
    expect(decodeToken(`${parts[0]}.${parts[1]}.short`, [key])).toBeNull();
  });

  it("rejects a MAC verified against no key at all (wrong secret)", () => {
    const otherKey = deriveTokenKey(SECRET_B, "access-token");
    const token = encodeToken({ a: 1 }, key);
    expect(decodeToken(token, [otherKey])).toBeNull();
  });

  it("rejects malformed base64url in the body or MAC", () => {
    expect(decodeToken("v1.not valid base64!.alsoNotValid!!", [key])).toBeNull();
  });

  it("rejects a body that decodes to non-JSON, even with a genuinely valid MAC", () => {
    const notJsonBody = Buffer.from("not json", "utf8").toString("base64url");
    const signingInput = `v1.${notJsonBody}`;
    const mac = createHmac("sha256", key)
      .update(signingInput, "utf8")
      .digest()
      .toString("base64url");
    expect(decodeToken(`${signingInput}.${mac}`, [key])).toBeNull();
  });

  it("never throws, for arbitrary garbage input", () => {
    const garbageInputs = ["", "...", "v1..", "🙂".repeat(50), "a".repeat(10000)];
    for (const garbage of garbageInputs) {
      expect(() => decodeToken(garbage, [key])).not.toThrow();
      expect(decodeToken(garbage, [key])).toBeNull();
    }
  });
});
