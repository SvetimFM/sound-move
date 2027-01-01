/**
 * A minimal CBOR *encoder* - test support only, never imported by `src/`. Builds the two shapes
 * App Attest sends (an attestation object, an assertion) so `src/auth/cbor.ts`'s real decoder has
 * something genuine to decode in tests, without needing a device or a third-party CBOR library.
 */

function header(majorType: number, length: number): Buffer {
  const mt = majorType << 5;
  if (length < 24) return Buffer.from([mt | length]);
  if (length <= 0xff) return Buffer.from([mt | 24, length]);
  if (length <= 0xffff) return Buffer.from([mt | 25, (length >> 8) & 0xff, length & 0xff]);
  return Buffer.from([
    mt | 26,
    (length >>> 24) & 0xff,
    (length >>> 16) & 0xff,
    (length >>> 8) & 0xff,
    length & 0xff,
  ]);
}

export function cborBytes(buf: Buffer): Buffer {
  return Buffer.concat([header(2, buf.length), buf]);
}

export function cborText(value: string): Buffer {
  const bytes = Buffer.from(value, "utf8");
  return Buffer.concat([header(3, bytes.length), bytes]);
}

export function cborArray(items: readonly Buffer[]): Buffer {
  return Buffer.concat([header(4, items.length), ...items]);
}

export function cborMap(entries: readonly (readonly [string, Buffer])[]): Buffer {
  return Buffer.concat([
    header(5, entries.length),
    ...entries.flatMap(([key, value]) => [cborText(key), value]),
  ]);
}

export function cborUnsignedInt(value: number): Buffer {
  return header(0, value);
}

/** CBOR major type 1 (negative integer): the wire argument for value `v` (v < 0) is `-1 - v`. */
export function cborNegativeInt(value: number): Buffer {
  return header(1, -1 - value);
}

/** A CBOR map whose keys are themselves already-encoded CBOR items (unlike `cborMap`, which only
 * ever encodes text-string keys) - needed for a COSE_Key (RFC 8152), whose keys are small
 * integers, not text strings. */
export function cborMapRaw(entries: readonly (readonly [Buffer, Buffer])[]): Buffer {
  return Buffer.concat([header(5, entries.length), ...entries.flat()]);
}

/** A COSE_Key (RFC 8152) for a P-256 EC public key, laid out exactly the way `DCAppAttestService`
 * embeds the attested credential's public key in genuine authData: `{1: 2 (kty=EC2), 3: -7
 * (alg=ES256), -1: 1 (crv=P-256), -2: x, -3: y}` - 77 bytes for a 32-byte x/y pair, matching
 * Apple's documented "Encoded key (77 bytes)" exactly (security review H1). */
export function buildCoseP256PublicKeyCbor(x: Buffer, y: Buffer): Buffer {
  return cborMapRaw([
    [cborUnsignedInt(1), cborUnsignedInt(2)],
    [cborUnsignedInt(3), cborNegativeInt(-7)],
    [cborNegativeInt(-1), cborUnsignedInt(1)],
    [cborNegativeInt(-2), cborBytes(x)],
    [cborNegativeInt(-3), cborBytes(y)],
  ]);
}

/** A small, genuinely-CBOR-valid extensions map, standing in for Apple's own extensions
 * dictionary (`apple_validation_category_01` / `apple_bundle_version_01` - L6 in the PR's threat
 * model) - test fixtures only need *a* valid CBOR item here, never its real semantic content,
 * since neither `app-attest.ts` nor `assertion.ts` parses extensions beyond walking past them. */
export function buildSampleExtensionsCbor(): Buffer {
  return cborMap([["test-extension", cborBytes(Buffer.from([0x01]))]]);
}

export function buildAttestationObjectCbor(options: {
  readonly leafDer: Buffer;
  readonly intermediateDer: Buffer;
  readonly authData: Buffer;
  readonly fmt?: string;
  readonly x5c?: readonly Buffer[];
}): Buffer {
  const x5c = options.x5c ?? [options.leafDer, options.intermediateDer];
  return cborMap([
    ["fmt", cborText(options.fmt ?? "apple-appattest")],
    ["attStmt", cborMap([["x5c", cborArray(x5c.map(cborBytes))]])],
    ["authData", cborBytes(options.authData)],
  ]);
}

export function buildAssertionCbor(signature: Buffer, authenticatorData: Buffer): Buffer {
  return cborMap([
    ["signature", cborBytes(signature)],
    ["authenticatorData", cborBytes(authenticatorData)],
  ]);
}

export function buildAttestedAuthData(options: {
  readonly rpIdHash: Buffer;
  readonly counter: number;
  readonly aaguid: Buffer;
  readonly credentialId: Buffer;
  /** The COSE-encoded public key that genuine authData always carries right after
   * `credentialId` (security review H1 - the fixture generator used to omit this entirely,
   * which is exactly why the gateway's own over-strict exact-length check passed every test).
   * Required, not defaulted, so every caller has to decide what key this authData actually
   * attests to. */
  readonly cosePublicKey: Buffer;
  /** When set, appended after the COSE key with the ED flag turned on - exercises the
   * "assertion/attestation authData may carry extensions" path (security review H1). Omit for
   * the (also genuine) no-extensions case. */
  readonly extensions?: Buffer;
}): Buffer {
  const counterBuf = Buffer.alloc(4);
  counterBuf.writeUInt32BE(options.counter, 0);
  const credentialIdLength = Buffer.alloc(2);
  credentialIdLength.writeUInt16BE(options.credentialId.length, 0);
  // flags: bit 6 (0x40, "attested credential data included") always set for attestation
  // authData; bit 7 (0x80, "extension data included") set only when `extensions` is given.
  const flags = options.extensions !== undefined ? 0xc0 : 0x40;
  return Buffer.concat([
    options.rpIdHash,
    Buffer.from([flags]),
    counterBuf,
    options.aaguid,
    credentialIdLength,
    options.credentialId,
    options.cosePublicKey,
    ...(options.extensions !== undefined ? [options.extensions] : []),
  ]);
}

export function buildAssertionAuthData(options: {
  readonly rpIdHash: Buffer;
  readonly counter: number;
  /** When set, appended after the fixed 37-byte prefix with the ED flag turned on (security
   * review H1 - Apple's doc: assertion authenticatorData may carry an extensions CBOR
   * dictionary). Omit for the no-extensions case, which is still the common one. */
  readonly extensions?: Buffer;
}): Buffer {
  const counterBuf = Buffer.alloc(4);
  counterBuf.writeUInt32BE(options.counter, 0);
  const flags = options.extensions !== undefined ? 0x80 : 0x00;
  return Buffer.concat([
    options.rpIdHash,
    Buffer.from([flags]),
    counterBuf,
    ...(options.extensions !== undefined ? [options.extensions] : []),
  ]);
}
