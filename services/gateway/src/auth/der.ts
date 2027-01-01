/**
 * A minimal, bounded DER (ASN.1 Distinguished Encoding Rules) reader - just enough to walk an
 * X.509 certificate's structure far enough to find one extension's raw value by OID
 * (`findCertificateExtension`), used by `./app-attest.ts` to read the App Attest nonce extension
 * (`1.2.840.113635.100.8.2`) that Node's `crypto.X509Certificate` has no accessor for.
 *
 * Why hand-written rather than a library (TestFlight brief, "write a minimal decoder or use a
 * small library - either way, give a one-line reason"): the only thing this ever needs to do is
 * walk a fixed, shallow SEQUENCE/OCTET STRING/OID shape inside a certificate whose cryptographic
 * validity (signature, chain, dates) is checked separately with `node:crypto`'s own
 * `X509Certificate` - a general ASN.1 library would pull in far more surface (BER, indefinite
 * lengths, every tag type) than this one bounded walk needs, for no extra safety.
 *
 * Every read is bounded (SECURITY_BAR 6, "fail closed... parsed with explicit size, depth and
 * length limits and never crashes the process or the app"): a length that claims to run past the
 * end of the buffer, a nesting depth past `maxDepth`, or a declared length past `maxLength` all
 * throw `DerError` rather than reading out of bounds or recursing unboundedly. Indefinite-length
 * encodings (`0x80` length byte) are rejected outright - X.509 certificates are always
 * DER-encoded (definite lengths only), so an indefinite length here is itself a sign of malformed
 * or hostile input, not a form this reader needs to support.
 */

export class DerError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "DerError";
  }
}

export interface DerLimits {
  /** Maximum nesting depth `readTLV`/`sequenceChildren` will recurse into. */
  readonly maxDepth: number;
  /** Maximum length (in bytes) any single TLV's content may declare. */
  readonly maxLength: number;
}

export type DerTagClass = "universal" | "application" | "context" | "private";

export interface DerNode {
  readonly tagClass: DerTagClass;
  readonly constructed: boolean;
  readonly tagNumber: number;
  /** This TLV's content bytes only - not the tag/length header, and not re-parsed. */
  readonly content: Buffer;
}

const TAG_CLASSES: readonly DerTagClass[] = ["universal", "application", "context", "private"];

/** Reads exactly one DER TLV (tag-length-value) starting at `offset`. Returns the node and the
 * offset just past it, so a caller can read a sibling next. Throws `DerError` on anything
 * ambiguous or out of bounds - truncated input, an indefinite length, or a length/depth over its
 * limit - never guesses or reads past what `buf` actually contains. */
export function readTLV(
  buf: Buffer,
  offset: number,
  limits: DerLimits,
  depth: number,
): { node: DerNode; next: number } {
  if (depth > limits.maxDepth) {
    throw new DerError(`DER nesting exceeds the ${limits.maxDepth}-level depth limit`);
  }
  if (offset >= buf.length) {
    throw new DerError("DER input truncated: expected a tag byte, found end of input");
  }

  const tagByte = buf[offset] as number;
  const tagClass = TAG_CLASSES[(tagByte >> 6) & 0x03] as DerTagClass;
  const constructed = (tagByte & 0x20) !== 0;
  const tagNumber = tagByte & 0x1f;
  let pos = offset + 1;

  // High-tag-number form (tag number >= 31, encoded as a base-128 continuation) - not needed for
  // anything this reader looks at (every tag used in an X.509 certificate's structure and
  // extensions fits in the low 5 bits), so it's rejected rather than speculatively supported.
  if (tagNumber === 0x1f) {
    throw new DerError("DER high-tag-number form is not supported");
  }

  if (pos >= buf.length) {
    throw new DerError("DER input truncated: expected a length byte, found end of input");
  }
  const lengthByte = buf[pos] as number;
  pos += 1;
  let contentLength: number;
  if (lengthByte === 0x80) {
    throw new DerError("DER indefinite length is not supported (not valid in DER/X.509 anyway)");
  }
  if (lengthByte < 0x80) {
    contentLength = lengthByte;
  } else {
    const lengthByteCount = lengthByte & 0x7f;
    if (lengthByteCount === 0 || lengthByteCount > 4) {
      throw new DerError(
        `DER length encoded in an unsupported number of bytes (${lengthByteCount})`,
      );
    }
    if (pos + lengthByteCount > buf.length) {
      throw new DerError("DER input truncated: declared length bytes run past end of input");
    }
    contentLength = 0;
    for (let i = 0; i < lengthByteCount; i += 1) {
      contentLength = contentLength * 256 + (buf[pos + i] as number);
    }
    pos += lengthByteCount;
    // Reject non-minimal length encodings (a long form used where short form would do) -
    // defense in depth against ambiguous encodings, not something a genuine certificate emits.
    if (contentLength < 0x80) {
      throw new DerError(
        "DER length uses long form where short form was required (non-minimal encoding)",
      );
    }
  }

  if (contentLength > limits.maxLength) {
    throw new DerError(
      `DER content length ${contentLength} exceeds the ${limits.maxLength}-byte limit`,
    );
  }
  if (pos + contentLength > buf.length) {
    throw new DerError("DER input truncated: declared content length runs past end of input");
  }

  const content = buf.subarray(pos, pos + contentLength);
  const next = pos + contentLength;
  return { node: { tagClass, constructed, tagNumber, content }, next };
}

/** Reads every sibling TLV packed into `content` (a SEQUENCE's or SET's own content bytes) back
 * to back until it is fully consumed. Throws if a child's header or length runs past the end of
 * `content` (an inner TLV may never claim to extend past its parent's boundary) or if there are
 * more children than `maxChildren` (a bound against a pathological number of tiny elements). */
export function sequenceChildren(
  content: Buffer,
  limits: DerLimits,
  depth: number,
  maxChildren: number,
): DerNode[] {
  const children: DerNode[] = [];
  let offset = 0;
  while (offset < content.length) {
    if (children.length >= maxChildren) {
      throw new DerError(`DER SEQUENCE has more than ${maxChildren} children`);
    }
    const { node, next } = readTLV(content, offset, limits, depth + 1);
    children.push(node);
    offset = next;
  }
  return children;
}

const UNIVERSAL_TAG = {
  integer: 2,
  bitString: 3,
  octetString: 4,
  null: 5,
  objectIdentifier: 6,
  sequence: 16,
  set: 17,
  boolean: 1,
} as const;

export function isUniversal(node: DerNode, tagNumber: number): boolean {
  return node.tagClass === "universal" && node.tagNumber === tagNumber;
}

export const DerTag = UNIVERSAL_TAG;

/** Decodes a DER OBJECT IDENTIFIER's content into its dotted string form (e.g. "1.2.840.113635.
 * 100.8.2"). Bounded by `maxArcs` (an OID with more arcs than any real one we compare against is
 * simply not equal to anything we're looking for, and this never has to represent it exactly to
 * know that). */
export function decodeObjectIdentifier(content: Buffer, maxArcs = 32): string {
  if (content.length === 0) {
    throw new DerError("DER OBJECT IDENTIFIER has empty content");
  }
  const arcs: number[] = [];
  const first = content[0] as number;
  arcs.push(Math.floor(first / 40), first % 40);

  let value = 0;
  let sawByte = false;
  for (let i = 1; i < content.length; i += 1) {
    if (arcs.length > maxArcs) {
      throw new DerError(`DER OBJECT IDENTIFIER has more than ${maxArcs} arcs`);
    }
    const byte = content[i] as number;
    // Each base-128 group is bounded to 4 bytes (28 bits) - comfortably more than any arc value
    // this codebase ever compares against, and small enough to never overflow a JS number.
    value = value * 128 + (byte & 0x7f);
    sawByte = true;
    if (value > 0xfffffff) {
      throw new DerError("DER OBJECT IDENTIFIER arc value is implausibly large");
    }
    if ((byte & 0x80) === 0) {
      arcs.push(value);
      value = 0;
      sawByte = false;
    }
  }
  if (sawByte) {
    throw new DerError("DER OBJECT IDENTIFIER truncated mid-arc");
  }
  return arcs.join(".");
}

/** Walks a parsed X.509 `Certificate` (the full DER, as supplied in an App Attest `x5c` entry)
 * down to its `tbsCertificate.extensions`, and returns the raw `extnValue` OCTET STRING content
 * (not further unwrapped - callers decode whatever ASN.1 shape that particular extension itself
 * defines) for the extension named by `oidDotted`, or `null` if the certificate has no such
 * extension. Every step is bounded by `limits`; a certificate shaped unexpectedly (missing
 * extensions, too few top-level fields, a non-SEQUENCE where one is required) throws `DerError`
 * rather than returning something that silently looks like "no such extension". */
export function findCertificateExtension(
  certDer: Buffer,
  oidDotted: string,
  limits: DerLimits,
): Buffer | null {
  const { node: certificate, next } = readTLV(certDer, 0, limits, 0);
  if (next !== certDer.length) {
    throw new DerError("DER certificate has trailing bytes after its outer SEQUENCE");
  }
  if (!isUniversal(certificate, DerTag.sequence) || !certificate.constructed) {
    throw new DerError("DER certificate's outer value is not a SEQUENCE");
  }
  const certificateChildren = sequenceChildren(certificate.content, limits, 0, 8);
  const tbsCertificate = certificateChildren[0];
  if (
    !tbsCertificate ||
    !isUniversal(tbsCertificate, DerTag.sequence) ||
    !tbsCertificate.constructed
  ) {
    throw new DerError("DER certificate is missing tbsCertificate");
  }

  // TBSCertificate's children, in order: [0] version (EXPLICIT, v3 certs only), serialNumber,
  // signature, issuer, validity, subject, subjectPublicKeyInfo, then optionally
  // issuerUniqueID [1], subjectUniqueID [2], and extensions [3] - all context-tagged, so the
  // extensions block (if present at all) is found by tag number, not by a fixed index.
  const tbsChildren = sequenceChildren(tbsCertificate.content, limits, 1, 16);
  const extensionsWrapper = tbsChildren.find(
    (child) => child.tagClass === "context" && child.tagNumber === 3 && child.constructed,
  );
  if (!extensionsWrapper) return null;

  const extensionsWrapperChildren = sequenceChildren(extensionsWrapper.content, limits, 2, 1);
  const extensions = extensionsWrapperChildren[0];
  if (!extensions || !isUniversal(extensions, DerTag.sequence) || !extensions.constructed) {
    throw new DerError("DER certificate's extensions block is not a SEQUENCE");
  }
  const extensionList = sequenceChildren(extensions.content, limits, 3, 64);

  for (const extension of extensionList) {
    if (!isUniversal(extension, DerTag.sequence) || !extension.constructed) {
      throw new DerError("DER certificate extension entry is not a SEQUENCE");
    }
    // Extension ::= SEQUENCE { extnID OBJECT IDENTIFIER, critical BOOLEAN DEFAULT FALSE,
    // extnValue OCTET STRING } - `critical` is optional, so extnValue is either the 2nd or 3rd
    // child depending on whether it's present.
    const fields = sequenceChildren(extension.content, limits, 4, 3);
    const extnId = fields[0];
    if (!extnId || !isUniversal(extnId, DerTag.objectIdentifier)) {
      throw new DerError("DER certificate extension is missing extnID");
    }
    if (decodeObjectIdentifier(extnId.content) !== oidDotted) continue;

    const maybeCritical = fields[1];
    const extnValueNode =
      maybeCritical && isUniversal(maybeCritical, DerTag.boolean) ? fields[2] : fields[1];
    if (!extnValueNode || !isUniversal(extnValueNode, DerTag.octetString)) {
      throw new DerError("DER certificate extension is missing extnValue");
    }
    return extnValueNode.content;
  }
  return null;
}
