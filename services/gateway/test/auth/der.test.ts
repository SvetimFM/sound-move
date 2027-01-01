import { generateKeyPairSync } from "node:crypto";
import { describe, expect, it } from "vitest";
import {
  DerError,
  DerTag,
  decodeObjectIdentifier,
  findCertificateExtension,
  isUniversal,
  readTLV,
  sequenceChildren,
} from "../../src/auth/der";
import {
  appAttestNonceExtensionValue,
  buildCertificate,
  objectIdentifier,
} from "../support/der-encode";

const LIMITS = { maxDepth: 16, maxLength: 8192 };

describe("readTLV", () => {
  it("decodes a short-form INTEGER", () => {
    const { node, next } = readTLV(Buffer.from([0x02, 0x01, 0x05]), 0, LIMITS, 0);
    expect(isUniversal(node, DerTag.integer)).toBe(true);
    expect(node.content).toEqual(Buffer.from([0x05]));
    expect(next).toBe(3);
  });

  it("decodes a long-form length", () => {
    const content = Buffer.alloc(200, 0xaa);
    const der = Buffer.concat([Buffer.from([0x04, 0x81, 200]), content]);
    const { node, next } = readTLV(der, 0, LIMITS, 0);
    expect(node.content).toEqual(content);
    expect(next).toBe(der.length);
  });

  it("rejects truncated input: a length byte with no following tag", () => {
    expect(() => readTLV(Buffer.from([0x02]), 0, LIMITS, 0)).toThrow(DerError);
  });

  it("rejects truncated input: declared content length runs past the end", () => {
    const der = Buffer.from([0x04, 0x05, 0x01, 0x02]); // claims 5 bytes, has 2
    expect(() => readTLV(der, 0, LIMITS, 0)).toThrow(/truncated/);
  });

  it("rejects truncated input: long-form length bytes run past the end", () => {
    const der = Buffer.from([0x04, 0x82, 0x01]); // 2-byte length, only 1 byte present
    expect(() => readTLV(der, 0, LIMITS, 0)).toThrow(/truncated/);
  });

  it("rejects an indefinite length (0x80)", () => {
    const der = Buffer.from([0x04, 0x80]);
    expect(() => readTLV(der, 0, LIMITS, 0)).toThrow(/indefinite/);
  });

  it("rejects a non-minimal long-form length encoding", () => {
    // Length 5 encoded in long form (0x81 0x05) where short form (0x05) would do.
    const der = Buffer.from([0x04, 0x81, 0x05, 0x01, 0x02, 0x03, 0x04, 0x05]);
    expect(() => readTLV(der, 0, LIMITS, 0)).toThrow(/non-minimal/);
  });

  it("rejects a declared length over the configured maxLength", () => {
    const der = Buffer.from([0x04, 0x7f, ...Buffer.alloc(127, 1)]);
    expect(() => readTLV(der, 0, { maxDepth: 16, maxLength: 10 }, 0)).toThrow(/exceeds/);
  });

  it("rejects oversized input generically for every declared-length form (fuzz-style)", () => {
    // A handful of structurally-plausible-looking byte strings, every one of which truncates or
    // overflows somewhere - none should ever throw anything other than DerError, and none should
    // read out of bounds (verified implicitly: Buffer.subarray clamps, so an out-of-bounds read
    // would silently succeed with the wrong data unless the length check below it catches it
    // first, which is exactly what each of these exercises).
    const malformed: Buffer[] = [
      Buffer.from([]),
      Buffer.from([0x30]),
      Buffer.from([0x30, 0x84, 0xff, 0xff, 0xff, 0xff]), // length ~4 billion
      Buffer.from([0x30, 0x85, 1, 1, 1, 1, 1]), // 5-byte length form (unsupported)
      Buffer.from([0x1f, 0x00]), // high-tag-number form
    ];
    for (const input of malformed) {
      expect(() => readTLV(input, 0, LIMITS, 0)).toThrow(DerError);
    }
  });

  it("rejects nesting deeper than maxDepth", () => {
    expect(() => readTLV(Buffer.from([0x02, 0x01, 0x00]), 0, LIMITS, 100)).toThrow(/depth/);
  });
});

describe("sequenceChildren", () => {
  it("reads every sibling TLV packed into a SEQUENCE's content", () => {
    const a = Buffer.from([0x02, 0x01, 0x01]);
    const b = Buffer.from([0x02, 0x01, 0x02]);
    const children = sequenceChildren(Buffer.concat([a, b]), LIMITS, 0, 10);
    expect(children).toHaveLength(2);
    expect(children[0]?.content).toEqual(Buffer.from([0x01]));
    expect(children[1]?.content).toEqual(Buffer.from([0x02]));
  });

  it("rejects more children than maxChildren", () => {
    const one = Buffer.from([0x02, 0x01, 0x01]);
    const content = Buffer.concat([one, one, one]);
    expect(() => sequenceChildren(content, LIMITS, 0, 2)).toThrow(/children/);
  });

  it("rejects a child whose length runs past the parent's own content boundary", () => {
    // A TLV that claims 10 bytes of content but the parent's content buffer is only 3 bytes.
    const content = Buffer.from([0x04, 0x0a, 0x01, 0x02]);
    expect(() => sequenceChildren(content, LIMITS, 0, 10)).toThrow(DerError);
  });
});

describe("decodeObjectIdentifier", () => {
  it("round-trips through the test encoder", () => {
    const encoded = objectIdentifier("1.2.840.113635.100.8.2");
    const { node } = readTLV(encoded, 0, LIMITS, 0);
    expect(decodeObjectIdentifier(node.content)).toBe("1.2.840.113635.100.8.2");
  });

  it("rejects empty content", () => {
    expect(() => decodeObjectIdentifier(Buffer.from([]))).toThrow(DerError);
  });

  it("rejects a truncated multi-byte arc", () => {
    // 0x88 has the continuation bit set but no following byte.
    expect(() => decodeObjectIdentifier(Buffer.from([0x2a, 0x88]))).toThrow(/truncated/);
  });
});

describe("findCertificateExtension", () => {
  function selfSignedCertWithExtension(oid: string, value: Buffer): Buffer {
    const { publicKey, privateKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
    return buildCertificate({
      subjectCN: "Test",
      issuerCN: "Test",
      subjectPublicKey: publicKey,
      signingKey: privateKey,
      serialNumber: 1,
      notBefore: new Date(Date.now() - 1000),
      notAfter: new Date(Date.now() + 1000 * 60 * 60),
      extensions: [{ oid, value }],
    });
  }

  it("finds the App Attest nonce extension by OID", () => {
    const nonce = Buffer.alloc(32, 0x42);
    const cert = selfSignedCertWithExtension(
      "1.2.840.113635.100.8.2",
      appAttestNonceExtensionValue(nonce),
    );
    const found = findCertificateExtension(cert, "1.2.840.113635.100.8.2", LIMITS);
    expect(found).not.toBeNull();
  });

  it("returns null when the certificate has no extensions at all", () => {
    const { publicKey, privateKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
    const cert = buildCertificate({
      subjectCN: "Test",
      issuerCN: "Test",
      subjectPublicKey: publicKey,
      signingKey: privateKey,
      serialNumber: 1,
      notBefore: new Date(Date.now() - 1000),
      notAfter: new Date(Date.now() + 1000 * 60 * 60),
    });
    expect(findCertificateExtension(cert, "1.2.840.113635.100.8.2", LIMITS)).toBeNull();
  });

  it("returns null when the certificate has extensions but not the one asked for", () => {
    const cert = selfSignedCertWithExtension("2.5.29.19", Buffer.from([0x30, 0x00]));
    expect(findCertificateExtension(cert, "1.2.840.113635.100.8.2", LIMITS)).toBeNull();
  });

  it("rejects a truncated certificate", () => {
    const { publicKey, privateKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
    const cert = selfSignedCertWithExtension(
      "1.2.840.113635.100.8.2",
      appAttestNonceExtensionValue(Buffer.alloc(32)),
    );
    expect(() =>
      findCertificateExtension(
        cert.subarray(0, cert.length - 50),
        "1.2.840.113635.100.8.2",
        LIMITS,
      ),
    ).toThrow(DerError);
    void publicKey;
    void privateKey;
  });

  it("rejects a certificate with trailing bytes after its outer SEQUENCE", () => {
    const cert = selfSignedCertWithExtension(
      "1.2.840.113635.100.8.2",
      appAttestNonceExtensionValue(Buffer.alloc(32)),
    );
    const withGarbage = Buffer.concat([cert, Buffer.from([0x00, 0x00, 0x00])]);
    expect(() => findCertificateExtension(withGarbage, "1.2.840.113635.100.8.2", LIMITS)).toThrow(
      /trailing/,
    );
  });
});
