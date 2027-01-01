import { createPublicKey, generateKeyPairSync, type KeyObject } from "node:crypto";
import { describe, expect, it } from "vitest";
import { AssertionError, verifyAssertion } from "../../src/auth/assertion";
import { buildAssertionBase64 } from "../support/assertion-fixture";
import { buildAssertionCbor, cborBytes, cborMap } from "../support/cbor-encode";

const APP_ID = "U7ZH28L48F.fm.svetim.homer";
const CHALLENGE = "test-challenge-string";

function buildAssertion(options: {
  readonly privateKey: KeyObject;
  readonly challenge?: string;
  readonly counter?: number;
  readonly rpIdHash?: Buffer;
  readonly corruptSignature?: boolean;
}): string {
  return buildAssertionBase64({
    privateKey: options.privateKey,
    challenge: options.challenge ?? CHALLENGE,
    appId: APP_ID,
    counter: options.counter ?? 1,
    ...(options.rpIdHash !== undefined ? { rpIdHashOverride: options.rpIdHash } : {}),
    ...(options.corruptSignature !== undefined
      ? { corruptSignature: options.corruptSignature }
      : {}),
  });
}

describe("verifyAssertion", () => {
  const { publicKey, privateKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
  const publicKeySpkiDer = publicKey.export({ type: "spki", format: "der" }) as Buffer;

  it("accepts a well-formed assertion with an incremented counter", () => {
    const assertionBase64 = buildAssertion({ privateKey, counter: 5 });
    const result = verifyAssertion({
      assertionBase64,
      challenge: CHALLENGE,
      appId: APP_ID,
      publicKeySpkiDer,
      previousCounter: 4,
    });
    expect(result.counter).toBe(5);
  });

  it("rejects a signature that doesn't verify against the stored public key", () => {
    const assertionBase64 = buildAssertion({ privateKey, counter: 5, corruptSignature: true });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 4,
      }),
    ).toThrow(expect.objectContaining({ reason: "signature_invalid" }));
  });

  it("rejects a signature produced by a different key", () => {
    const other = generateKeyPairSync("ec", { namedCurve: "P-256" });
    const assertionBase64 = buildAssertion({ privateKey: other.privateKey, counter: 5 });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 4,
      }),
    ).toThrow(expect.objectContaining({ reason: "signature_invalid" }));
  });

  it("rejects a signature computed over a different challenge", () => {
    const assertionBase64 = buildAssertion({
      privateKey,
      counter: 5,
      challenge: "a-different-challenge",
    });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 4,
      }),
    ).toThrow(expect.objectContaining({ reason: "signature_invalid" }));
  });

  it("rejects an rpIdHash that doesn't equal SHA256(appId)", () => {
    const assertionBase64 = buildAssertion({
      privateKey,
      counter: 5,
      rpIdHash: Buffer.alloc(32, 0x99),
    });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 4,
      }),
    ).toThrow(expect.objectContaining({ reason: "app_id_invalid" }));
  });

  it("rejects a counter equal to the stored counter (no replay of the same assertion)", () => {
    const assertionBase64 = buildAssertion({ privateKey, counter: 4 });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 4,
      }),
    ).toThrow(expect.objectContaining({ reason: "counter_invalid" }));
  });

  it("rejects a counter lower than the stored counter", () => {
    const assertionBase64 = buildAssertion({ privateKey, counter: 2 });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 4,
      }),
    ).toThrow(expect.objectContaining({ reason: "counter_invalid" }));
  });

  it("rejects CBOR that doesn't decode at all", () => {
    expect(() =>
      verifyAssertion({
        assertionBase64: Buffer.from("not cbor").toString("base64"),
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 0,
      }),
    ).toThrow(expect.objectContaining({ reason: "malformed" }));
  });

  it("rejects authenticatorData of the wrong length", () => {
    const authenticatorData = Buffer.alloc(10); // not 37 bytes
    const assertionBase64 = buildAssertionCbor(Buffer.from([1]), authenticatorData).toString(
      "base64",
    );
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 0,
      }),
    ).toThrow(expect.objectContaining({ reason: "malformed" }));
  });

  it("rejects an unparseable public key without crashing", () => {
    const assertionBase64 = buildAssertion({ privateKey, counter: 5 });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer: Buffer.from([0x00, 0x01, 0x02]),
        previousCounter: 4,
      }),
    ).toThrow(expect.objectContaining({ reason: "signature_invalid" }));
  });

  it("rejects every truncation of a genuine assertion (fuzz-style)", () => {
    const full = Buffer.from(buildAssertion({ privateKey, counter: 5 }), "base64");
    for (const cut of [0, 1, 5, Math.floor(full.length / 2), full.length - 1]) {
      const assertionBase64 = full.subarray(0, cut).toString("base64");
      expect(() =>
        verifyAssertion({
          assertionBase64,
          challenge: CHALLENGE,
          appId: APP_ID,
          publicKeySpkiDer,
          previousCounter: 4,
        }),
      ).toThrow(AssertionError);
    }
  });

  it("sanity-checks createPublicKey import is actually exercised (SPKI round-trip)", () => {
    const parsed = createPublicKey({ key: publicKeySpkiDer, format: "der", type: "spki" });
    expect(parsed.asymmetricKeyType).toBe("ec");
  });

  // Security review H1: genuine assertion authenticatorData may carry an extensions CBOR
  // dictionary after the fixed 37-byte prefix (Apple's doc: validationCategory/bundleVersion
  // "within the extensions CBOR dictionary"). The old exact-37-byte check rejected this on
  // every refresh an app version sending those extensions ever made.
  it("accepts a genuine assertion with no extensions (ED flag unset)", () => {
    const assertionBase64 = buildAssertion({ privateKey, counter: 5 });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 4,
      }),
    ).not.toThrow();
  });

  it("accepts a genuine assertion with an extensions CBOR dictionary (ED flag set)", () => {
    const assertionBase64 = buildAssertionBase64({
      privateKey,
      challenge: CHALLENGE,
      appId: APP_ID,
      counter: 5,
      withExtensions: true,
    });
    const result = verifyAssertion({
      assertionBase64,
      challenge: CHALLENGE,
      appId: APP_ID,
      publicKeySpkiDer,
      previousCounter: 4,
    });
    expect(result.counter).toBe(5);
  });

  // Security review R2-L4: the extensions map lives inside authenticatorData, which the ECDSA
  // signature check covers - a future iOS sending more entries than the outer document's own
  // tight CBOR_LIMITS.maxContainerItems (4) allows must not fail every refresh as malformed.
  // Before this fix, this exact map (5 entries) failed with "malformed" - an H1-style outage
  // that only failed closed by accident.
  it("accepts an extensions dictionary with more entries than the outer document's own tight CBOR limits allow", () => {
    const richExtensions = cborMap(
      Array.from({ length: 5 }, (_, i) => [`ext-${i}`, cborBytes(Buffer.from([i]))] as const),
    );
    const assertionBase64 = buildAssertionBase64({
      privateKey,
      challenge: CHALLENGE,
      appId: APP_ID,
      counter: 5,
      extensionsOverride: richExtensions,
    });
    const result = verifyAssertion({
      assertionBase64,
      challenge: CHALLENGE,
      appId: APP_ID,
      publicKeySpkiDer,
      previousCounter: 4,
    });
    expect(result.counter).toBe(5);
  });

  it("rejects authenticatorData with trailing bytes after the fixed prefix when the ED flag is not set", () => {
    const authenticatorData = Buffer.concat([
      Buffer.alloc(32, 9), // rpIdHash (wrong, but the length check runs first)
      Buffer.from([0x00]), // flags: ED not set
      Buffer.alloc(4), // counter
      Buffer.from([0x01, 0x02, 0x03]), // trailing garbage, undeclared by the flags
    ]);
    const assertionBase64 = buildAssertionCbor(Buffer.from([1]), authenticatorData).toString(
      "base64",
    );
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 0,
      }),
    ).toThrow(expect.objectContaining({ reason: "malformed" }));
  });

  it("rejects authenticatorData whose ED flag is set but the extensions bytes are malformed CBOR", () => {
    const authenticatorData = Buffer.concat([
      Buffer.alloc(32, 9),
      Buffer.from([0x80]), // flags: ED set
      Buffer.alloc(4),
      Buffer.from([0xff, 0xff, 0xff]), // not valid CBOR
    ]);
    const assertionBase64 = buildAssertionCbor(Buffer.from([1]), authenticatorData).toString(
      "base64",
    );
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer,
        previousCounter: 0,
      }),
    ).toThrow(expect.objectContaining({ reason: "malformed" }));
  });

  // Informational: the key type/curve are pinned explicitly before verifying, rather than
  // trusting that only ever a P-256 EC key ever reaches this function.
  it("rejects (without crashing) a well-formed non-EC public key", () => {
    const { publicKey: rsaPublicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
    const rsaSpkiDer = rsaPublicKey.export({ type: "spki", format: "der" }) as Buffer;
    const assertionBase64 = buildAssertion({ privateKey, counter: 5 });
    expect(() =>
      verifyAssertion({
        assertionBase64,
        challenge: CHALLENGE,
        appId: APP_ID,
        publicKeySpkiDer: rsaSpkiDer,
        previousCounter: 4,
      }),
    ).toThrow(expect.objectContaining({ reason: "signature_invalid" }));
  });
});
