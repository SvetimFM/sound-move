import { createHash, generateKeyPairSync, X509Certificate } from "node:crypto";
import { describe, expect, it } from "vitest";
import {
  APPLE_APP_ATTEST_ROOT_FINGERPRINT_SHA256,
  APPLE_APP_ATTEST_ROOT_PEM,
  AttestationError,
  computeKeyId,
  DEVELOPMENT_AAGUID,
  PRODUCTION_AAGUID,
  verifyAttestation,
} from "../../src/auth/app-attest";
import {
  buildAttestationFixture,
  DEFAULT_TEST_APP_ID,
  DEFAULT_TEST_CHALLENGE,
} from "../support/app-attest-fixture";
import { buildCoseP256PublicKeyCbor } from "../support/cbor-encode";

/** Hand-builds one authData buffer following Apple's documented attested-credential layout
 * (rpIdHash(32) + flags(1) + counter(4) + aaguid(16) + credentialIdLength(2) + credentialId +
 * COSE key + optional trailing bytes) so H1's layout tests can corrupt exactly one knob -
 * independent of `buildAttestedAuthData`, which always sets the flags/COSE key correctly. */
function buildRawAuthData(options: { readonly flags: number; readonly trailing?: Buffer }): Buffer {
  const rpIdHash = createHash("sha256").update(Buffer.from(DEFAULT_TEST_APP_ID, "utf8")).digest();
  const credentialId = Buffer.alloc(32, 0x01);
  const cosePublicKey = buildCoseP256PublicKeyCbor(Buffer.alloc(32, 0x02), Buffer.alloc(32, 0x03));
  const counterBuf = Buffer.alloc(4);
  const credentialIdLength = Buffer.alloc(2);
  credentialIdLength.writeUInt16BE(credentialId.length, 0);
  return Buffer.concat([
    rpIdHash,
    Buffer.from([options.flags]),
    counterBuf,
    PRODUCTION_AAGUID,
    credentialIdLength,
    credentialId,
    cosePublicKey,
    ...(options.trailing ? [options.trailing] : []),
  ]);
}

describe("APPLE_APP_ATTEST_ROOT_PEM", () => {
  it("pins the real Apple App Attestation Root CA by SHA-256 fingerprint", () => {
    const cert = new X509Certificate(APPLE_APP_ATTEST_ROOT_PEM);
    expect(cert.fingerprint256).toBe(APPLE_APP_ATTEST_ROOT_FINGERPRINT_SHA256);
    expect(cert.subject).toContain("Apple App Attestation Root CA");
  });
});

describe("verifyAttestation - happy path", () => {
  it("accepts a well-formed production attestation against a generated CA chain", () => {
    const fixture = buildAttestationFixture();
    const result = verifyAttestation({
      attestationBase64: fixture.attestationBase64,
      keyIdBase64: fixture.keyIdBase64,
      challenge: fixture.challenge,
      appId: fixture.appId,
      allowDevelopment: false,
      trustedRootPem: fixture.trustedRootPem,
    });
    expect(result.publicKeySpkiDer).toEqual(fixture.leafPublicKeySpkiDer);
    expect(result.keyId.toString("base64")).toBe(fixture.keyIdBase64);
  });

  it("accepts a development attestation only when allowDevelopment is true", () => {
    const fixture = buildAttestationFixture({ aaguid: DEVELOPMENT_AAGUID });
    expect(() =>
      verifyAttestation({
        attestationBase64: fixture.attestationBase64,
        keyIdBase64: fixture.keyIdBase64,
        challenge: fixture.challenge,
        appId: fixture.appId,
        allowDevelopment: true,
        trustedRootPem: fixture.trustedRootPem,
      }),
    ).not.toThrow();
  });

  // Security review H1: authData carries a real COSE public key (and may carry extensions)
  // after credentialId - Apple's documented layout, not the shorter shape the old exact-length
  // check assumed. These are the exact positive cases H1 says were broken for every real device.
  it("accepts a genuine Apple-layout attestation (COSE key, no extensions)", () => {
    const fixture = buildAttestationFixture({ withExtensions: false });
    expect(() =>
      verifyAttestation({
        attestationBase64: fixture.attestationBase64,
        keyIdBase64: fixture.keyIdBase64,
        challenge: fixture.challenge,
        appId: fixture.appId,
        allowDevelopment: false,
        trustedRootPem: fixture.trustedRootPem,
      }),
    ).not.toThrow();
  });

  it("accepts a genuine Apple-layout attestation with an extensions CBOR dictionary (ED flag set)", () => {
    const fixture = buildAttestationFixture({ withExtensions: true });
    expect(() =>
      verifyAttestation({
        attestationBase64: fixture.attestationBase64,
        keyIdBase64: fixture.keyIdBase64,
        challenge: fixture.challenge,
        appId: fixture.appId,
        allowDevelopment: false,
        trustedRootPem: fixture.trustedRootPem,
      }),
    ).not.toThrow();
  });
});

describe("verifyAttestation - authData layout (security review H1)", () => {
  it("rejects authData missing the attested-credential-data (AT) flag", () => {
    rejects({ authDataOverride: buildRawAuthData({ flags: 0x00 }) }, "malformed");
  });

  it("rejects authData whose COSE public key is truncated mid-item", () => {
    rejects({ cosePublicKeyOverride: Buffer.alloc(3, 0xff) }, "malformed");
  });

  it("rejects authData with trailing bytes after the COSE key when the ED flag is not set", () => {
    rejects(
      {
        authDataOverride: buildRawAuthData({
          flags: 0x40,
          trailing: Buffer.from([0x01, 0x02, 0x03]),
        }),
      },
      "malformed",
    );
  });

  it("rejects authData whose ED flag is set but the extensions bytes are malformed CBOR", () => {
    rejects(
      {
        authDataOverride: buildRawAuthData({
          flags: 0xc0,
          trailing: Buffer.from([0xff, 0xff, 0xff]),
        }),
      },
      "malformed",
    );
  });
});

describe("verifyAttestation - keyId derivation (security review H2)", () => {
  it("rejects a keyId computed from the SPKI DER encoding instead of SHA256(0x04||X||Y) - the exact H2 bug", () => {
    // Security review R2 informational: this used to hash an *unrelated* key's SPKI DER, which
    // would also have been rejected (as a plain mismatch) under the pre-H2-fix code - never
    // actually exercising the bug. Deriving the wrong keyId from the *same* leaf key this
    // fixture embeds (`leafKeyPair`) means the old, buggy `computeKeyId` (SHA256 of the SPKI DER)
    // would have computed exactly this value for both the request's keyId and authData's
    // credentialId, wrongly *accepting* the attestation - only the fixed derivation (SHA256 of
    // 0x04||X||Y) tells the two apart and rejects it.
    const leafKeyPair = generateKeyPairSync("ec", { namedCurve: "P-256" });
    const leafPublicKeySpkiDer = leafKeyPair.publicKey.export({
      type: "spki",
      format: "der",
    }) as Buffer;
    const wrongKeyId = createHash("sha256").update(leafPublicKeySpkiDer).digest();
    rejects(
      {
        leafKeyPair,
        keyIdBase64Override: wrongKeyId.toString("base64"),
        credentialIdOverride: wrongKeyId,
      },
      "key_id_invalid",
    );
  });

  it("computeKeyId matches Apple's documented derivation (SHA256 of the X9.62 uncompressed point)", () => {
    const { publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
    const jwk = publicKey.export({ format: "jwk" }) as { x: string; y: string };
    const x = Buffer.from(jwk.x, "base64url");
    const y = Buffer.from(jwk.y, "base64url");
    expect(x).toHaveLength(32);
    expect(y).toHaveLength(32);
    const expected = createHash("sha256")
      .update(Buffer.concat([Buffer.from([0x04]), x, y]))
      .digest();
    expect(computeKeyId(publicKey)).toEqual(expected);
  });

  it("rejects a non-EC public key", () => {
    const { publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
    expect(() => computeKeyId(publicKey)).toThrow(AttestationError);
  });
});

function rejects(
  fixtureOptions: Parameters<typeof buildAttestationFixture>[0],
  reason: AttestationError["reason"],
  allowDevelopment = false,
) {
  const fixture = buildAttestationFixture(fixtureOptions);
  try {
    verifyAttestation({
      attestationBase64: fixture.attestationBase64,
      keyIdBase64: fixture.keyIdBase64,
      challenge: fixture.challenge,
      appId: fixture.appId,
      allowDevelopment,
      trustedRootPem: fixture.trustedRootPem,
    });
    expect.fail(`expected verifyAttestation to throw AttestationError("${reason}")`);
  } catch (error) {
    expect(error).toBeInstanceOf(AttestationError);
    expect((error as AttestationError).reason).toBe(reason);
  }
}

describe("verifyAttestation - negative checks (one per rejection reason)", () => {
  it('rejects fmt other than "apple-appattest"', () => {
    rejects({ fmt: "packed" }, "malformed");
  });

  it("rejects attStmt.x5c with fewer than 2 certificates", () => {
    rejects({ x5cTooShort: true }, "malformed");
  });

  it("rejects a chain that doesn't lead to the trusted root", () => {
    rejects({ untrustedChain: true }, "chain_invalid");
  });

  it("rejects an expired leaf certificate", () => {
    const now = Date.now();
    rejects(
      {
        leafValidity: {
          notBefore: new Date(now - 100 * 24 * 60 * 60 * 1000),
          notAfter: new Date(now - 1000),
        },
      },
      "chain_invalid",
    );
  });

  it("rejects a leaf certificate not yet valid", () => {
    const now = Date.now();
    rejects(
      {
        leafValidity: {
          notBefore: new Date(now + 1000 * 60 * 60),
          notAfter: new Date(now + 100 * 24 * 60 * 60 * 1000),
        },
      },
      "chain_invalid",
    );
  });

  it("rejects a missing nonce extension", () => {
    rejects({ omitNonceExtension: true }, "nonce_invalid");
  });

  it("rejects a nonce extension that doesn't match SHA256(authData || SHA256(challenge))", () => {
    rejects({ nonceOverride: Buffer.alloc(32, 0xff) }, "nonce_invalid");
  });

  it("rejects a keyId that doesn't equal SHA256(credential certificate public key)", () => {
    rejects({ keyIdBase64Override: Buffer.alloc(32, 0x11).toString("base64") }, "key_id_invalid");
  });

  it("rejects an rpIdHash that doesn't equal SHA256(appId)", () => {
    rejects({ rpIdHashOverride: Buffer.alloc(32, 0x22) }, "app_id_invalid");
  });

  it("rejects a nonzero counter", () => {
    rejects({ counter: 1 }, "counter_invalid");
  });

  it("rejects a development aaguid when development is not allowed", () => {
    rejects({ aaguid: DEVELOPMENT_AAGUID }, "environment_invalid", false);
  });

  it("rejects an aaguid that is neither production nor development", () => {
    rejects({ aaguid: Buffer.alloc(16, 0x33) }, "environment_invalid", true);
  });

  it("rejects a credentialId that doesn't equal keyId", () => {
    // Override credentialId only - keyId (and so SHA256(publicKey) == keyId) stays correct, so
    // this exercises credential_id_invalid specifically rather than key_id_invalid.
    rejects({ credentialIdOverride: Buffer.alloc(32, 0x44) }, "credential_id_invalid");
  });
});

describe("verifyAttestation - malformed/truncated input (fuzz-style)", () => {
  it("rejects attestation base64 that doesn't decode to CBOR at all", () => {
    const fixture = buildAttestationFixture();
    expect(() =>
      verifyAttestation({
        attestationBase64: Buffer.from("not cbor at all, just text").toString("base64"),
        keyIdBase64: fixture.keyIdBase64,
        challenge: fixture.challenge,
        appId: fixture.appId,
        allowDevelopment: false,
        trustedRootPem: fixture.trustedRootPem,
      }),
    ).toThrow(AttestationError);
  });

  it("rejects every truncation of a genuine attestation object", () => {
    const fixture = buildAttestationFixture();
    const full = Buffer.from(fixture.attestationBase64, "base64");
    for (const cut of [0, 1, 5, Math.floor(full.length / 2), full.length - 1]) {
      const truncatedBase64 = full.subarray(0, cut).toString("base64");
      expect(() =>
        verifyAttestation({
          attestationBase64: truncatedBase64,
          keyIdBase64: fixture.keyIdBase64,
          challenge: fixture.challenge,
          appId: fixture.appId,
          allowDevelopment: false,
          trustedRootPem: fixture.trustedRootPem,
        }),
      ).toThrow(AttestationError);
    }
  });

  it("rejects an empty keyId", () => {
    const fixture = buildAttestationFixture();
    try {
      verifyAttestation({
        attestationBase64: fixture.attestationBase64,
        keyIdBase64: "",
        challenge: fixture.challenge,
        appId: fixture.appId,
        allowDevelopment: false,
        trustedRootPem: fixture.trustedRootPem,
      });
      expect.fail("expected verifyAttestation to throw");
    } catch (error) {
      expect(error).toBeInstanceOf(AttestationError);
      expect((error as AttestationError).reason).toBe("malformed");
    }
  });

  it("rejects a leaf certificate whose chain-signing certificate is self-inconsistent (corrupted DER)", () => {
    const fixture = buildAttestationFixture();
    // Corrupt a byte deep inside the base64 payload (well past the CBOR map header) - this is a
    // best-effort fuzz: it must land on AttestationError, not crash the process or hang.
    const bytes = Buffer.from(fixture.attestationBase64, "base64");
    bytes[Math.floor(bytes.length / 2)] = (bytes[Math.floor(bytes.length / 2)] as number) ^ 0xff;
    expect(() =>
      verifyAttestation({
        attestationBase64: bytes.toString("base64"),
        keyIdBase64: fixture.keyIdBase64,
        challenge: fixture.challenge,
        appId: fixture.appId,
        allowDevelopment: false,
        trustedRootPem: fixture.trustedRootPem,
      }),
    ).toThrow(AttestationError);
  });
});

describe("verifyAttestation - no partial trust widening", () => {
  it("PRODUCTION_AAGUID and DEVELOPMENT_AAGUID are each exactly 16 bytes and distinct", () => {
    expect(PRODUCTION_AAGUID).toHaveLength(16);
    expect(DEVELOPMENT_AAGUID).toHaveLength(16);
    expect(PRODUCTION_AAGUID.equals(DEVELOPMENT_AAGUID)).toBe(false);
  });

  it("a fixture built with the real default app id/challenge constants actually succeeds (sanity check for the other tests' defaults)", () => {
    expect(() => {
      const fixture = buildAttestationFixture({
        appId: DEFAULT_TEST_APP_ID,
        challenge: DEFAULT_TEST_CHALLENGE,
      });
      verifyAttestation({
        attestationBase64: fixture.attestationBase64,
        keyIdBase64: fixture.keyIdBase64,
        challenge: fixture.challenge,
        appId: fixture.appId,
        allowDevelopment: false,
        trustedRootPem: fixture.trustedRootPem,
      });
    }).not.toThrow();
  });
});
