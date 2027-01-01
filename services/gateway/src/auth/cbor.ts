/**
 * A minimal, bounded CBOR (RFC 8949) decoder - just enough to read the two shapes App Attest ever
 * sends: the attestation object (`{ fmt, attStmt: { x5c: [bytes, ...] }, authData: bytes }`) and
 * the assertion (`{ signature: bytes, authenticatorData: bytes }`). Both are small, flat,
 * definite-length maps of text strings to byte strings, arrays or nested maps - this never has to
 * represent a float, a CBOR tag, or an indefinite-length item to decode either one.
 *
 * Why hand-written rather than a library (TestFlight brief, "write a minimal decoder or use a
 * small library - either way, give a one-line reason"): the two shapes above are the entire
 * surface this gateway ever needs to decode, and a general CBOR library's extra surface (tags,
 * floats, indefinite-length streaming, bignums) is attack surface with no corresponding need
 * here. Indefinite-length items are rejected outright rather than speculatively supported -
 * Apple's own CBOR encoder emits definite lengths for exactly this kind of flat, known-size
 * object, so an indefinite length here is itself a sign of malformed input.
 *
 * Every read is bounded (SECURITY_BAR 6): a declared length that runs past the end of the input,
 * a nesting depth past `maxDepth`, a single string/array/map bigger than its own limit, or more
 * than `maxTotalItems` items across the whole decode all throw `CborError` rather than reading
 * out of bounds, recursing unboundedly, or allocating something sized by untrusted input alone.
 */

export class CborError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "CborError";
  }
}

export interface CborLimits {
  readonly maxDepth: number;
  /** The most bytes any single byte-string/text-string item's declared length may claim. */
  readonly maxStringBytes: number;
  /** The most entries any single array or map item's declared length may claim. */
  readonly maxContainerItems: number;
  /** The most items (of any kind - strings, array elements, map entries, scalars) this decode
   * may produce in total, counted across every level of nesting combined - bounds the overall
   * work and memory of one decode regardless of how it's distributed across the structure. */
  readonly maxTotalItems: number;
}

export type CborValue =
  | number
  | bigint
  | boolean
  | null
  | Buffer
  | CborValue[]
  | { readonly [key: string]: CborValue };

interface Cursor {
  readonly buf: Buffer;
  pos: number;
  itemsDecoded: number;
}

const MAJOR_UNSIGNED_INT = 0;
const MAJOR_NEGATIVE_INT = 1;
const MAJOR_BYTE_STRING = 2;
const MAJOR_TEXT_STRING = 3;
const MAJOR_ARRAY = 4;
const MAJOR_MAP = 5;
const MAJOR_TAG = 6;
const MAJOR_SIMPLE_OR_FLOAT = 7;

const SIMPLE_FALSE = 20;
const SIMPLE_TRUE = 21;
const SIMPLE_NULL = 22;

function countItem(cursor: Cursor, limits: CborLimits): void {
  cursor.itemsDecoded += 1;
  if (cursor.itemsDecoded > limits.maxTotalItems) {
    throw new CborError(`CBOR input decodes to more than ${limits.maxTotalItems} items`);
  }
}

/** Reads the initial byte's length/argument: for additional-info 0-23, the value itself; for
 * 24/25/26/27, the next 1/2/4/8 bytes (big-endian); for 31 (indefinite), throws - unsupported, by
 * design (see the module doc comment). 28-30 are reserved and also throw. Returns a `number` even
 * for the 8-byte form, since every use of this here (a length or a small integer value) is always
 * far below `Number.MAX_SAFE_INTEGER` for genuine input - a declared length within any of this
 * decoder's limits always is, and this throws before that number is ever used otherwise. */
function readArgument(cursor: Cursor, additionalInfo: number): number {
  if (additionalInfo < 24) return additionalInfo;
  let byteCount: number;
  if (additionalInfo === 24) byteCount = 1;
  else if (additionalInfo === 25) byteCount = 2;
  else if (additionalInfo === 26) byteCount = 4;
  else if (additionalInfo === 27) byteCount = 8;
  else
    throw new CborError(
      `CBOR additional info ${additionalInfo} is indefinite-length or reserved (unsupported)`,
    );

  if (cursor.pos + byteCount > cursor.buf.length) {
    throw new CborError("CBOR input truncated: argument bytes run past end of input");
  }
  let value = 0;
  for (let i = 0; i < byteCount; i += 1) {
    value = value * 256 + (cursor.buf[cursor.pos + i] as number);
  }
  cursor.pos += byteCount;
  if (!Number.isSafeInteger(value)) {
    throw new CborError("CBOR argument value is too large to represent safely");
  }
  return value;
}

function decodeValue(cursor: Cursor, limits: CborLimits, depth: number): CborValue {
  if (depth > limits.maxDepth) {
    throw new CborError(`CBOR nesting exceeds the ${limits.maxDepth}-level depth limit`);
  }
  countItem(cursor, limits);

  if (cursor.pos >= cursor.buf.length) {
    throw new CborError("CBOR input truncated: expected an item, found end of input");
  }
  const initialByte = cursor.buf[cursor.pos] as number;
  const majorType = initialByte >> 5;
  const additionalInfo = initialByte & 0x1f;
  cursor.pos += 1;

  switch (majorType) {
    case MAJOR_UNSIGNED_INT:
      return readArgument(cursor, additionalInfo);
    case MAJOR_NEGATIVE_INT:
      return -1 - readArgument(cursor, additionalInfo);
    case MAJOR_BYTE_STRING:
    case MAJOR_TEXT_STRING: {
      const length = readArgument(cursor, additionalInfo);
      if (length > limits.maxStringBytes) {
        throw new CborError(
          `CBOR string length ${length} exceeds the ${limits.maxStringBytes}-byte limit`,
        );
      }
      if (cursor.pos + length > cursor.buf.length) {
        throw new CborError("CBOR input truncated: string content runs past end of input");
      }
      const bytes = cursor.buf.subarray(cursor.pos, cursor.pos + length);
      cursor.pos += length;
      if (majorType === MAJOR_TEXT_STRING) {
        // Apple's CBOR objects only ever use text strings for map keys ("fmt", "attStmt", ...),
        // which this decoder represents as plain JS object keys - returned here as a decoded
        // `string` scalar (same representation a map-key read uses directly), never as a
        // `CborValue` case of its own, since nothing calling this ever needs a text string as a
        // *value*. `Buffer.toString("utf8")` never throws on malformed UTF-8 (it replaces invalid
        // sequences), which is fine here: an invalid key can never equal "fmt"/"attStmt"/etc.
        // either way, so it just falls through to "unrecognized field", not a crash.
        return bytes.toString("utf8") as unknown as CborValue;
      }
      return Buffer.from(bytes);
    }
    case MAJOR_ARRAY: {
      const length = readArgument(cursor, additionalInfo);
      if (length > limits.maxContainerItems) {
        throw new CborError(
          `CBOR array length ${length} exceeds the ${limits.maxContainerItems}-item limit`,
        );
      }
      const items: CborValue[] = [];
      for (let i = 0; i < length; i += 1) {
        items.push(decodeValue(cursor, limits, depth + 1));
      }
      return items;
    }
    case MAJOR_MAP: {
      const length = readArgument(cursor, additionalInfo);
      if (length > limits.maxContainerItems) {
        throw new CborError(
          `CBOR map length ${length} exceeds the ${limits.maxContainerItems}-item limit`,
        );
      }
      // Built with a null prototype, not `{}` (security review L1): a key literally named
      // "__proto__" assigned into a plain object literal goes through Object.prototype's
      // inherited `__proto__` *setter*, silently repointing this map's own prototype to whatever
      // CBOR value happens to decode under that key - which can then make an unrelated later
      // check (e.g. `Buffer.isBuffer`, which is `instanceof` under the hood) pass for a value
      // that was never actually a byte string. A null-prototype object has no such setter, so
      // the assignment below just creates an ordinary own data property. "__proto__" is also
      // rejected outright as a second layer, and duplicate keys are rejected too: CBOR (unlike
      // this decoder's own guarantee of one shape per document) allows a map to repeat a key, and
      // silently preferring whichever one decoded last would let a document mean two different
      // things depending on which reader's tiebreak happens to run.
      const entries: Record<string, CborValue> = Object.create(null) as Record<string, CborValue>;
      for (let i = 0; i < length; i += 1) {
        const key = decodeValue(cursor, limits, depth + 1);
        if (typeof key !== "string") {
          throw new CborError("CBOR map key is not a text string (unsupported)");
        }
        if (key === "__proto__") {
          throw new CborError('CBOR map key "__proto__" is not allowed');
        }
        if (Object.hasOwn(entries, key)) {
          throw new CborError(`CBOR map has a duplicate key "${key}"`);
        }
        const value = decodeValue(cursor, limits, depth + 1);
        entries[key] = value;
      }
      return entries;
    }
    case MAJOR_TAG:
      throw new CborError("CBOR tags are not supported");
    case MAJOR_SIMPLE_OR_FLOAT: {
      if (additionalInfo === SIMPLE_FALSE) return false;
      if (additionalInfo === SIMPLE_TRUE) return true;
      if (additionalInfo === SIMPLE_NULL) return null;
      throw new CborError(`CBOR simple/float value ${additionalInfo} is not supported`);
    }
    default:
      throw new CborError(`unreachable CBOR major type ${majorType}`);
  }
}

/** Decodes exactly one CBOR item from `buf`, requiring the entire buffer to be consumed - App
 * Attest's attestation object and assertion are each the *whole* decoded value with nothing
 * else appended, so trailing bytes are themselves a sign of malformed or smuggled input, not
 * something to silently ignore. */
export function decodeCborDocument(buf: Buffer, limits: CborLimits): CborValue {
  const cursor: Cursor = { buf, pos: 0, itemsDecoded: 0 };
  const value = decodeValue(cursor, limits, 0);
  if (cursor.pos !== buf.length) {
    throw new CborError("CBOR input has trailing bytes after its one top-level item");
  }
  return value;
}

/** Walks exactly one CBOR item starting at the beginning of `buf` *without* building a value
 * tree, and returns how many bytes it occupied - unlike `decodeValue`/`decodeCborDocument`, a
 * map's keys may be of any type here, not only text strings. This exists for one reason
 * (security review H1): App Attest's attested authData carries the credential's public key as a
 * COSE_Key (RFC 8152) immediately after `credentialId`, and COSE_Key maps are keyed by small
 * (negative) integers ("kty", "alg", "crv", "x", "y" - 1, 3, -1, -2, -3), not text strings.
 * `./app-attest.ts`/`./assertion.ts` never need that key's *contents* - the actual public key
 * they verify against comes from the X.509 credential certificate (SPKI) - they only need to
 * know where it ends, so an optional extensions block (also CBOR, keyed however Apple's
 * extensions dictionary is keyed) can be found right after it. Still bounded exactly like
 * `decodeValue` (depth, string/container/total-item limits) and still rejects indefinite
 * lengths, tags, and floats/unsupported-simple-values the same way - this is a narrower walk,
 * never a looser one. */
export function skipCborItem(buf: Buffer, limits: CborLimits): number {
  const cursor: Cursor = { buf, pos: 0, itemsDecoded: 0 };
  skipValue(cursor, limits, 0);
  return cursor.pos;
}

function skipValue(cursor: Cursor, limits: CborLimits, depth: number): void {
  if (depth > limits.maxDepth) {
    throw new CborError(`CBOR nesting exceeds the ${limits.maxDepth}-level depth limit`);
  }
  countItem(cursor, limits);

  if (cursor.pos >= cursor.buf.length) {
    throw new CborError("CBOR input truncated: expected an item, found end of input");
  }
  const initialByte = cursor.buf[cursor.pos] as number;
  const majorType = initialByte >> 5;
  const additionalInfo = initialByte & 0x1f;
  cursor.pos += 1;

  switch (majorType) {
    case MAJOR_UNSIGNED_INT:
    case MAJOR_NEGATIVE_INT:
      readArgument(cursor, additionalInfo);
      return;
    case MAJOR_BYTE_STRING:
    case MAJOR_TEXT_STRING: {
      const length = readArgument(cursor, additionalInfo);
      if (length > limits.maxStringBytes) {
        throw new CborError(
          `CBOR string length ${length} exceeds the ${limits.maxStringBytes}-byte limit`,
        );
      }
      if (cursor.pos + length > cursor.buf.length) {
        throw new CborError("CBOR input truncated: string content runs past end of input");
      }
      cursor.pos += length;
      return;
    }
    case MAJOR_ARRAY: {
      const length = readArgument(cursor, additionalInfo);
      if (length > limits.maxContainerItems) {
        throw new CborError(
          `CBOR array length ${length} exceeds the ${limits.maxContainerItems}-item limit`,
        );
      }
      for (let i = 0; i < length; i += 1) skipValue(cursor, limits, depth + 1);
      return;
    }
    case MAJOR_MAP: {
      const length = readArgument(cursor, additionalInfo);
      if (length > limits.maxContainerItems) {
        throw new CborError(
          `CBOR map length ${length} exceeds the ${limits.maxContainerItems}-item limit`,
        );
      }
      for (let i = 0; i < length; i += 1) {
        skipValue(cursor, limits, depth + 1); // key - any major type, unlike decodeValue's map
        skipValue(cursor, limits, depth + 1); // value
      }
      return;
    }
    case MAJOR_TAG:
      throw new CborError("CBOR tags are not supported");
    case MAJOR_SIMPLE_OR_FLOAT: {
      if (
        additionalInfo === SIMPLE_FALSE ||
        additionalInfo === SIMPLE_TRUE ||
        additionalInfo === SIMPLE_NULL
      ) {
        return;
      }
      throw new CborError(`CBOR simple/float value ${additionalInfo} is not supported`);
    }
    default:
      throw new CborError(`unreachable CBOR major type ${majorType}`);
  }
}

/** Narrows a decoded `CborValue` map entry to a `Buffer`, or throws `field` is not a byte string -
 * every caller in `./app-attest.ts`/`./assertion.ts` needs exactly this, never a raw `CborValue`. */
export function expectBytes(value: CborValue | undefined, field: string): Buffer {
  if (!Buffer.isBuffer(value)) {
    throw new CborError(`CBOR field "${field}" is missing or not a byte string`);
  }
  return value;
}

export function expectString(value: CborValue | undefined, field: string): string {
  if (typeof value !== "string") {
    throw new CborError(`CBOR field "${field}" is missing or not a text string`);
  }
  return value;
}

export function expectArray(value: CborValue | undefined, field: string): CborValue[] {
  if (!Array.isArray(value)) {
    throw new CborError(`CBOR field "${field}" is missing or not an array`);
  }
  return value;
}

export function expectMap(value: CborValue | undefined, field: string): Record<string, CborValue> {
  if (
    typeof value !== "object" ||
    value === null ||
    Array.isArray(value) ||
    Buffer.isBuffer(value)
  ) {
    throw new CborError(`CBOR field "${field}" is missing or not a map`);
  }
  return value as Record<string, CborValue>;
}
