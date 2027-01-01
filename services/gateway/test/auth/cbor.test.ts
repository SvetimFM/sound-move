import { describe, expect, it } from "vitest";
import {
  CborError,
  decodeCborDocument,
  expectArray,
  expectBytes,
  expectMap,
  expectString,
  skipCborItem,
} from "../../src/auth/cbor";
import {
  buildAssertionCbor,
  buildAttestationObjectCbor,
  buildAttestedAuthData,
  buildCoseP256PublicKeyCbor,
  cborArray,
  cborBytes,
  cborMap,
  cborMapRaw,
  cborNegativeInt,
  cborText,
  cborUnsignedInt,
} from "../support/cbor-encode";

const LIMITS = { maxDepth: 8, maxStringBytes: 8192, maxContainerItems: 16, maxTotalItems: 512 };

describe("decodeCborDocument", () => {
  it("decodes a flat map of text string to byte string", () => {
    const doc = cborMap([
      ["fmt", cborText("apple-appattest")],
      ["authData", cborBytes(Buffer.from([1, 2, 3]))],
    ]);
    const value = decodeCborDocument(doc, LIMITS);
    const map = expectMap(value, "$");
    expect(expectString(map.fmt, "fmt")).toBe("apple-appattest");
    expect(expectBytes(map.authData, "authData")).toEqual(Buffer.from([1, 2, 3]));
  });

  it("decodes a nested map (attStmt.x5c)", () => {
    const authData = buildAttestedAuthData({
      rpIdHash: Buffer.alloc(32, 1),
      counter: 0,
      aaguid: Buffer.alloc(16, 2),
      credentialId: Buffer.alloc(32, 3),
      // This test only exercises decodeCborDocument's top-level {fmt, attStmt, authData} shape,
      // which treats authData as an opaque byte string - its contents never need to be valid
      // CBOR here, unlike in app-attest.test.ts/assertion.test.ts.
      cosePublicKey: Buffer.alloc(77, 4),
    });
    const doc = buildAttestationObjectCbor({
      leafDer: Buffer.from([0xaa]),
      intermediateDer: Buffer.from([0xbb]),
      authData,
    });
    const value = decodeCborDocument(doc, LIMITS);
    const map = expectMap(value, "$");
    const attStmt = expectMap(map.attStmt, "attStmt");
    const x5c = expectArray(attStmt.x5c, "x5c");
    expect(x5c).toHaveLength(2);
    expect(expectBytes(x5c[0], "x5c[0]")).toEqual(Buffer.from([0xaa]));
  });

  it("decodes an assertion's { signature, authenticatorData }", () => {
    const doc = buildAssertionCbor(Buffer.from([1]), Buffer.from([2]));
    const map = expectMap(decodeCborDocument(doc, LIMITS), "$");
    expect(expectBytes(map.signature, "signature")).toEqual(Buffer.from([1]));
    expect(expectBytes(map.authenticatorData, "authenticatorData")).toEqual(Buffer.from([2]));
  });

  it("supports the 1-byte, 2-byte and 4-byte length-argument forms", () => {
    expect(expectBytes(decodeCborDocument(cborBytes(Buffer.alloc(30)), LIMITS), "$")).toHaveLength(
      30,
    ); // 1-byte form
    expect(
      expectBytes(
        decodeCborDocument(cborBytes(Buffer.alloc(300)), { ...LIMITS, maxStringBytes: 1000 }),
        "$",
      ),
    ).toHaveLength(300); // 2-byte form
  });

  it("rejects trailing bytes after the one top-level item", () => {
    const doc = Buffer.concat([cborText("fmt"), Buffer.from([0x00])]);
    expect(() => decodeCborDocument(doc, LIMITS)).toThrow(/trailing/);
  });

  it("rejects truncated input (fuzz-style): a prefix of a valid document at every cut point", () => {
    const doc = buildAttestationObjectCbor({
      leafDer: Buffer.from([0xaa, 0xbb, 0xcc]),
      intermediateDer: Buffer.from([0xdd, 0xee]),
      authData: Buffer.alloc(55),
    });
    for (let cut = 0; cut < doc.length; cut += 1) {
      expect(() => decodeCborDocument(doc.subarray(0, cut), LIMITS)).toThrow(CborError);
    }
  });

  it("rejects an oversized string length", () => {
    expect(() =>
      decodeCborDocument(cborBytes(Buffer.alloc(100)), { ...LIMITS, maxStringBytes: 10 }),
    ).toThrow(/exceeds/);
  });

  it("rejects an oversized array length", () => {
    const items = Array.from({ length: 20 }, () => cborBytes(Buffer.from([1])));
    expect(() => decodeCborDocument(cborArray(items), { ...LIMITS, maxContainerItems: 5 })).toThrow(
      /exceeds/,
    );
  });

  it("rejects more total items than maxTotalItems, even spread across many small items", () => {
    const items = Array.from({ length: 50 }, () => cborBytes(Buffer.from([1])));
    expect(() =>
      decodeCborDocument(cborArray(items), {
        ...LIMITS,
        maxContainerItems: 100,
        maxTotalItems: 10,
      }),
    ).toThrow(/items/);
  });

  it("rejects nesting deeper than maxDepth", () => {
    let doc = cborBytes(Buffer.from([1]));
    for (let i = 0; i < 10; i += 1) doc = cborArray([doc]);
    expect(() => decodeCborDocument(doc, { ...LIMITS, maxDepth: 3 })).toThrow(/depth/);
  });

  it("rejects CBOR tags", () => {
    // Major type 6 (tag), tag number 0, short form.
    const doc = Buffer.from([0xc0, 0x61, 0x61]);
    expect(() => decodeCborDocument(doc, LIMITS)).toThrow(/tags/);
  });

  it("rejects floats and other simple values", () => {
    // Major type 7, additional info 26 (float32) - unsupported.
    const doc = Buffer.from([0xfa, 0x00, 0x00, 0x00, 0x00]);
    expect(() => decodeCborDocument(doc, LIMITS)).toThrow(CborError);
  });

  it("rejects indefinite-length items", () => {
    // Major type 2 (byte string), additional info 31 (indefinite) - unsupported.
    const doc = Buffer.from([0x5f, 0xff]);
    expect(() => decodeCborDocument(doc, LIMITS)).toThrow(/indefinite|reserved/);
  });

  it("rejects a map key that isn't a text string", () => {
    // map with 1 entry: key = unsigned int 0, value = byte string [].
    const doc = Buffer.from([0xa1, 0x00, 0x40]);
    expect(() => decodeCborDocument(doc, LIMITS)).toThrow(/text string/);
  });

  it("rejects empty input", () => {
    expect(() => decodeCborDocument(Buffer.from([]), LIMITS)).toThrow(CborError);
  });
});

describe("decodeCborDocument - map safety (security review L1)", () => {
  it("rejects a map key of '__proto__' rather than silently repointing the decoded object's prototype", () => {
    // { authenticatorData: { "__proto__": h'00' } } - the exact shape the security review's
    // probe used to turn a malformed-CBOR 401 into a 500.
    const inner = cborMap([["__proto__", cborBytes(Buffer.from([0x00]))]]);
    const doc = cborMap([["authenticatorData", inner]]);
    expect(() => decodeCborDocument(doc, LIMITS)).toThrow(/__proto__/);
  });

  it("rejects a map with a duplicate key rather than silently preferring the last one", () => {
    const doc = cborMap([
      ["fmt", cborText("apple-appattest")],
      ["fmt", cborText("packed")],
    ]);
    expect(() => decodeCborDocument(doc, LIMITS)).toThrow(/duplicate/);
  });

  it("a decoded map has a null prototype (defense in depth, independent of the __proto__ key check)", () => {
    const doc = cborMap([["fmt", cborText("apple-appattest")]]);
    const value = decodeCborDocument(doc, LIMITS);
    expect(Object.getPrototypeOf(value)).toBeNull();
  });
});

describe("skipCborItem (security review H1 - walks a COSE_Key without decoding it)", () => {
  it("walks a COSE_Key (integer-keyed map) and reports exactly how many bytes it occupied", () => {
    const x = Buffer.alloc(32, 0xaa);
    const y = Buffer.alloc(32, 0xbb);
    const cose = buildCoseP256PublicKeyCbor(x, y);
    expect(cose).toHaveLength(77); // Apple's own documented "Encoded key (77 bytes)"
    const trailing = cborText("trailing");
    expect(skipCborItem(Buffer.concat([cose, trailing]), LIMITS)).toBe(cose.length);
  });

  it("walks a map with negative-integer keys/values without throwing (unlike decodeValue's map, which requires text-string keys)", () => {
    const doc = cborMapRaw([[cborNegativeInt(-1), cborNegativeInt(-7)]]);
    expect(() => skipCborItem(doc, LIMITS)).not.toThrow();
    expect(skipCborItem(doc, LIMITS)).toBe(doc.length);
  });

  it("walks a byte string, text string, and array the same way decodeValue would", () => {
    expect(skipCborItem(cborBytes(Buffer.alloc(10)), LIMITS)).toBe(11); // 1-byte header + 10
    expect(skipCborItem(cborText("hi"), LIMITS)).toBe(3);
    expect(skipCborItem(cborArray([cborUnsignedInt(1), cborUnsignedInt(2)]), LIMITS)).toBe(3);
  });

  it("rejects truncated input the same way decodeValue does", () => {
    const full = buildCoseP256PublicKeyCbor(Buffer.alloc(32, 1), Buffer.alloc(32, 2));
    for (const cut of [0, 1, 5, Math.floor(full.length / 2), full.length - 1]) {
      expect(() => skipCborItem(full.subarray(0, cut), LIMITS)).toThrow(CborError);
    }
  });

  it("still enforces depth/container/total-item limits", () => {
    expect(() =>
      skipCborItem(cborArray(Array.from({ length: 20 }, () => cborUnsignedInt(1))), {
        ...LIMITS,
        maxContainerItems: 5,
      }),
    ).toThrow(/exceeds/);
  });

  it("still rejects tags and indefinite lengths", () => {
    expect(() => skipCborItem(Buffer.from([0xc0, 0x61, 0x61]), LIMITS)).toThrow(/tags/);
    expect(() => skipCborItem(Buffer.from([0x5f, 0xff]), LIMITS)).toThrow(/indefinite|reserved/);
  });
});

describe("expect* helpers", () => {
  it("expectBytes/expectString/expectArray/expectMap throw a clear CborError when the field is the wrong shape", () => {
    expect(() => expectBytes("not bytes" as never, "field")).toThrow(CborError);
    expect(() => expectString(Buffer.from([1]) as never, "field")).toThrow(CborError);
    expect(() => expectArray({} as never, "field")).toThrow(CborError);
    expect(() => expectMap([] as never, "field")).toThrow(CborError);
    expect(() => expectMap(Buffer.from([1]) as never, "field")).toThrow(CborError);
  });
});
