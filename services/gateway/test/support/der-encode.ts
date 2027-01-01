/**
 * A minimal DER *encoder* - test support only, never imported by `src/`. Builds just enough of an
 * X.509v3 certificate (and the one extension shape App Attest uses) to generate a CA chain for
 * `src/auth/app-attest.test.ts` to verify with the real, shipped verifier (`src/auth/der.ts`'s
 * decoder, `src/auth/app-attest.ts`'s chain/nonce checks) - exactly what the TestFlight brief asks
 * for ("The verifier takes the trust anchor as a parameter, so tests can use a generated CA
 * chain"). Node's `node:crypto` has no certificate-*generation* API (only `X509Certificate` for
 * parsing an existing one), so this exists purely to produce syntactically valid test fixtures;
 * it is not a general ASN.1 library and never claims to be boring production crypto - the actual
 * signing underneath is still plain `node:crypto` (`generateKeyPairSync`, `sign`).
 */
import { type KeyObject, sign as signWithKey } from "node:crypto";

function encodeLength(length: number): Buffer {
  if (length < 0x80) return Buffer.from([length]);
  const bytes: number[] = [];
  let remaining = length;
  while (remaining > 0) {
    bytes.unshift(remaining & 0xff);
    remaining = Math.floor(remaining / 256);
  }
  return Buffer.from([0x80 | bytes.length, ...bytes]);
}

function tlv(tagByte: number, content: Buffer): Buffer {
  return Buffer.concat([Buffer.from([tagByte]), encodeLength(content.length), content]);
}

const UNIVERSAL = 0x00;
const CONTEXT = 0x80;
const CONSTRUCTED = 0x20;

const TAG = {
  boolean: 0x01,
  integer: 0x02,
  bitString: 0x03,
  octetString: 0x04,
  oid: 0x06,
  utf8String: 0x0c,
  sequence: 0x10,
  set: 0x11,
  utcTime: 0x17,
};

export function sequence(children: Buffer[]): Buffer {
  return tlv(UNIVERSAL | CONSTRUCTED | TAG.sequence, Buffer.concat(children));
}

function set(children: Buffer[]): Buffer {
  return tlv(UNIVERSAL | CONSTRUCTED | TAG.set, Buffer.concat(children));
}

export function contextTag(tagNumber: number, constructed: boolean, content: Buffer): Buffer {
  return tlv(CONTEXT | (constructed ? CONSTRUCTED : 0) | tagNumber, content);
}

export function octetString(content: Buffer): Buffer {
  return tlv(UNIVERSAL | TAG.octetString, content);
}

export function integer(value: number): Buffer {
  if (value === 0) return tlv(UNIVERSAL | TAG.integer, Buffer.from([0x00]));
  const bytes: number[] = [];
  let remaining = value;
  while (remaining > 0) {
    bytes.unshift(remaining & 0xff);
    remaining = Math.floor(remaining / 256);
  }
  if ((bytes[0] as number) & 0x80) bytes.unshift(0x00);
  return tlv(UNIVERSAL | TAG.integer, Buffer.from(bytes));
}

export function objectIdentifier(dotted: string): Buffer {
  const arcs = dotted.split(".").map(Number);
  const first = (arcs[0] as number) * 40 + (arcs[1] as number);
  const bytes: number[] = [first];
  for (const arc of arcs.slice(2)) {
    const group: number[] = [arc & 0x7f];
    let remaining = Math.floor(arc / 128);
    while (remaining > 0) {
      group.unshift((remaining & 0x7f) | 0x80);
      remaining = Math.floor(remaining / 128);
    }
    bytes.push(...group);
  }
  return tlv(UNIVERSAL | TAG.oid, Buffer.from(bytes));
}

function utf8String(value: string): Buffer {
  return tlv(UNIVERSAL | TAG.utf8String, Buffer.from(value, "utf8"));
}

function bitString(content: Buffer): Buffer {
  return tlv(UNIVERSAL | TAG.bitString, Buffer.concat([Buffer.from([0x00]), content]));
}

function utcTime(date: Date): Buffer {
  const pad = (n: number) => String(n).padStart(2, "0");
  const value =
    `${pad(date.getUTCFullYear() % 100)}${pad(date.getUTCMonth() + 1)}${pad(date.getUTCDate())}` +
    `${pad(date.getUTCHours())}${pad(date.getUTCMinutes())}${pad(date.getUTCSeconds())}Z`;
  return tlv(UNIVERSAL | TAG.utcTime, Buffer.from(value, "ascii"));
}

const COMMON_NAME_OID = "2.5.4.3";
const ECDSA_WITH_SHA256_OID = "1.2.840.10045.4.3.2";

function distinguishedName(commonName: string): Buffer {
  return sequence([set([sequence([objectIdentifier(COMMON_NAME_OID), utf8String(commonName)])])]);
}

function algorithmIdentifier(oid: string): Buffer {
  return sequence([objectIdentifier(oid)]);
}

/** `SEQUENCE { [1] EXPLICIT OCTET STRING(nonce) }` - the App Attest nonce extension's own value
 * shape (Apple's documentation; `src/auth/app-attest.ts`'s `verifyNonceExtension` decodes exactly
 * this). */
export function appAttestNonceExtensionValue(nonce: Buffer): Buffer {
  return sequence([contextTag(1, true, octetString(nonce))]);
}

export interface ExtensionSpec {
  readonly oid: string;
  readonly value: Buffer;
}

function extensionsBlock(extensions: readonly ExtensionSpec[]): Buffer {
  const entries = extensions.map((ext) =>
    sequence([objectIdentifier(ext.oid), octetString(ext.value)]),
  );
  // `[3] EXPLICIT Extensions`, where `Extensions ::= SEQUENCE OF Extension` - the context tag's
  // content is exactly *one* SEQUENCE (holding every Extension entry back to back), not a
  // SEQUENCE-of-a-SEQUENCE.
  return contextTag(3, true, sequence(entries));
}

export interface BuildCertificateOptions {
  readonly subjectCN: string;
  readonly issuerCN: string;
  readonly subjectPublicKey: KeyObject;
  readonly signingKey: KeyObject;
  readonly serialNumber: number;
  readonly notBefore: Date;
  readonly notAfter: Date;
  readonly extensions?: readonly ExtensionSpec[];
}

/** Builds and signs one DER X.509v3 certificate. `signingKey` is the *issuer's* private key (the
 * same key as `subjectPublicKey`'s owner, for a self-signed root). */
export function buildCertificate(options: BuildCertificateOptions): Buffer {
  const spki = options.subjectPublicKey.export({ type: "spki", format: "der" }) as Buffer;
  const tbsCertificate = sequence([
    contextTag(0, true, integer(2)), // version: v3
    integer(options.serialNumber),
    algorithmIdentifier(ECDSA_WITH_SHA256_OID),
    distinguishedName(options.issuerCN),
    sequence([utcTime(options.notBefore), utcTime(options.notAfter)]),
    distinguishedName(options.subjectCN),
    spki,
    ...(options.extensions && options.extensions.length > 0
      ? [extensionsBlock(options.extensions)]
      : []),
  ]);
  const signature = signWithKey("sha256", tbsCertificate, options.signingKey);
  return sequence([
    tbsCertificate,
    algorithmIdentifier(ECDSA_WITH_SHA256_OID),
    bitString(signature),
  ]);
}
