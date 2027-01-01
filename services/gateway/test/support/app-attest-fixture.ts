/**
 * Builds a full, self-contained App Attest attestation (a generated CA chain, a leaf certificate
 * carrying the real nonce extension, and the CBOR attestation object wrapping all three) for
 * `src/auth/app-attest.test.ts` to feed into the real, shipped `verifyAttestation` - exactly what
 * the TestFlight brief asks for ("tests can use a generated CA chain"). Every option defaults to
 * a value that makes `verifyAttestation` succeed; tests corrupt exactly one knob per case to
 * exercise one negative path at a time.
 */
import { createHash, generateKeyPairSync, type KeyObject } from "node:crypto";
import { computeKeyId, PRODUCTION_AAGUID } from "../../src/auth/app-attest";
import {
  buildAttestationObjectCbor,
  buildAttestedAuthData,
  buildCoseP256PublicKeyCbor,
  buildSampleExtensionsCbor,
} from "./cbor-encode";
import { appAttestNonceExtensionValue, buildCertificate } from "./der-encode";

/** Splits a P-256 `KeyObject`'s JWK coordinates into raw 32-byte X/Y buffers - shared by this
 * fixture's COSE-key encoding (`buildAttestedAuthData`'s `cosePublicKey`) and nothing else; the
 * actual keyId computation always goes through the real `computeKeyId` export, never this. */
function ecPoint(publicKey: KeyObject): { x: Buffer; y: Buffer } {
  const jwk = publicKey.export({ format: "jwk" }) as { x: string; y: string };
  return { x: Buffer.from(jwk.x, "base64url"), y: Buffer.from(jwk.y, "base64url") };
}

export const DEFAULT_TEST_APP_ID = "U7ZH28L48F.fm.svetim.homer";
export const DEFAULT_TEST_CHALLENGE =
  "v1.eyJub25jZSI6InRlc3Qtbm9uY2UiLCJleHAiOjk5OTk5OTk5OTk5OTl9.dGVzdC1zaWduYXR1cmU";

function daysFromNow(days: number): Date {
  return new Date(Date.now() + days * 24 * 60 * 60 * 1000);
}

export interface AttestationFixtureOptions {
  readonly appId?: string;
  readonly challenge?: string;
  readonly counter?: number;
  readonly aaguid?: Buffer;
  /** Overrides the base64 `keyId` field sent in the request - independent of the actual leaf
   * public key, so a test can make it mismatch `SHA256(publicKey)` deliberately. */
  readonly keyIdBase64Override?: string;
  /** Overrides authData's `credentialId` bytes independent of `keyIdBase64Override`. */
  readonly credentialIdOverride?: Buffer;
  /** Overrides the nonce bytes written into the leaf certificate's extension, independent of
   * what `verifyAttestation` will actually compute from authData/challenge. */
  readonly nonceOverride?: Buffer;
  readonly omitNonceExtension?: boolean;
  readonly rpIdHashOverride?: Buffer;
  readonly leafValidity?: { readonly notBefore: Date; readonly notAfter: Date };
  readonly fmt?: string;
  /** Fewer than 2 certificates in `attStmt.x5c` (the brief: "attStmt.x5c has... need at least
   * 2"). */
  readonly x5cTooShort?: boolean;
  /** Signs the chain against a *different*, generated root than the one returned as
   * `trustedRootPem` - simulates a chain that doesn't lead to the trusted root. */
  readonly untrustedChain?: boolean;
  readonly authDataOverride?: Buffer;
  /** Overrides the COSE-encoded public key embedded in authData right after `credentialId` -
   * independent of the leaf's actual key pair, so a test can make it malformed (security review
   * H1) without needing a full `authDataOverride`. Defaults to a real COSE encoding of the
   * leaf's own public key, matching what genuine authData carries. */
  readonly cosePublicKeyOverride?: Buffer;
  /** Appends a CBOR extensions map after the COSE key, with authData's ED flag set (security
   * review H1: "assertion authenticatorData may carry extensions" applies to attestation
   * authData too - Apple's doc lists extensions as optional trailing bytes on both). Omit for
   * the (also genuine) no-extensions case, which every other fixture call implicitly exercises. */
  readonly withExtensions?: boolean;
  /** Reuses a previously generated trusted root (`generateTestTrustedRoot`) instead of building
   * a fresh one - needed whenever a test must configure the gateway (`createApp`'s
   * `authTrustedRootPem`) with the *same* root a fixture built later will chain to, since the
   * app and the fixture can't both be built from one call when the fixture depends on a
   * challenge the app itself issued. Omit it for a fully self-contained, one-off fixture (most
   * unit tests on `verifyAttestation` directly, which pass `trustedRootPem` straight through). */
  readonly trustedRoot?: TestTrustedRoot;
  /** Security review R2 informational ("weak H2 regression test"): reuses a key pair the caller
   * already generated - and already knows the SPKI DER of - instead of a freshly generated one,
   * so a test can submit a `keyIdBase64Override`/`credentialIdOverride` derived from *this exact*
   * key (what the H2 bug's own exact failure mode needs) rather than from an unrelated key that
   * any correct *or* buggy derivation would reject as a mismatch either way. Omit it for the
   * (also genuine) fresh-key-per-fixture case every other test implicitly exercises. */
  readonly leafKeyPair?: { readonly publicKey: KeyObject; readonly privateKey: KeyObject };
}

export interface TestTrustedRoot {
  readonly keyPair: { readonly publicKey: KeyObject; readonly privateKey: KeyObject };
  readonly pem: string;
}

/** Builds one trusted root (key pair + self-signed cert + PEM) that a test can hand to both
 * `createApp({ authTrustedRootPem })` and every `buildAttestationFixture({ trustedRoot })` call
 * it then makes - so the gateway under test and the fixtures it's handed always agree on which
 * root is trusted, even though the gateway has to exist (to issue a real challenge) before any
 * fixture that needs that challenge can be built. */
export function generateTestTrustedRoot(): TestTrustedRoot {
  const keyPair = generateKeyPairSync("ec", { namedCurve: "P-256" });
  const der = buildCertificate({
    subjectCN: "Test Trusted Root",
    issuerCN: "Test Trusted Root",
    subjectPublicKey: keyPair.publicKey,
    signingKey: keyPair.privateKey,
    serialNumber: 1,
    notBefore: daysFromNow(-365),
    notAfter: daysFromNow(3650),
  });
  return { keyPair, pem: toPem(der) };
}

export interface AttestationFixture {
  readonly attestationBase64: string;
  readonly keyIdBase64: string;
  readonly challenge: string;
  readonly appId: string;
  /** The trust anchor to pass as `trustedRootPem` - always the *real* generated root, even when
   * `untrustedChain` makes the certificate chain itself lead somewhere else. */
  readonly trustedRootPem: string;
  readonly leafPrivateKey: KeyObject;
  readonly leafPublicKeySpkiDer: Buffer;
}

function toPem(der: Buffer): string {
  const base64 = der.toString("base64");
  const lines: string[] = [];
  for (let i = 0; i < base64.length; i += 64) lines.push(base64.slice(i, i + 64));
  return `-----BEGIN CERTIFICATE-----\n${lines.join("\n")}\n-----END CERTIFICATE-----\n`;
}

export function buildAttestationFixture(
  options: AttestationFixtureOptions = {},
): AttestationFixture {
  const appId = options.appId ?? DEFAULT_TEST_APP_ID;
  const challenge = options.challenge ?? DEFAULT_TEST_CHALLENGE;
  const counter = options.counter ?? 0;
  const aaguid = options.aaguid ?? PRODUCTION_AAGUID;

  const trustedRoot = options.trustedRoot ?? generateTestTrustedRoot();

  // `untrustedChain`: the leaf/intermediate chain this fixture signs is rooted in a *different*
  // generated key than `trustedRootPem` below ever returns - the root certificate itself is
  // never part of `x5c` (App Attest's own shape: `x5c` carries only the leaf and the
  // intermediate), so only a second root *key pair* is needed here, never a second root cert.
  const signingRoot = options.untrustedChain
    ? generateKeyPairSync("ec", { namedCurve: "P-256" })
    : trustedRoot.keyPair;

  const intermediate = generateKeyPairSync("ec", { namedCurve: "P-256" });
  const intermediateDer = buildCertificate({
    subjectCN: "Test Attestation CA",
    issuerCN: signingRoot === trustedRoot.keyPair ? "Test Trusted Root" : "Test Untrusted Root",
    subjectPublicKey: intermediate.publicKey,
    signingKey: signingRoot.privateKey,
    serialNumber: 2,
    notBefore: daysFromNow(-30),
    notAfter: daysFromNow(365),
  });

  const leaf = options.leafKeyPair ?? generateKeyPairSync("ec", { namedCurve: "P-256" });
  const leafPublicKeySpkiDer = leaf.publicKey.export({ type: "spki", format: "der" }) as Buffer;
  // Security review H2: derived the exact same way the real verifier does
  // (`computeKeyId` - SHA256 of the X9.62 uncompressed point), not by re-implementing the
  // computation here against the SPKI DER encoding (the mistake that let H2 through every test
  // before this fix).
  const computedKeyId = computeKeyId(leaf.publicKey);
  const keyIdBase64 = options.keyIdBase64Override ?? computedKeyId.toString("base64");
  const credentialId = options.credentialIdOverride ?? computedKeyId;
  const rpIdHash =
    options.rpIdHashOverride ?? createHash("sha256").update(Buffer.from(appId, "utf8")).digest();

  const { x: leafX, y: leafY } = ecPoint(leaf.publicKey);
  const cosePublicKey = options.cosePublicKeyOverride ?? buildCoseP256PublicKeyCbor(leafX, leafY);

  const authData =
    options.authDataOverride ??
    buildAttestedAuthData({
      rpIdHash,
      counter,
      aaguid,
      credentialId,
      cosePublicKey,
      ...(options.withExtensions ? { extensions: buildSampleExtensionsCbor() } : {}),
    });

  const clientDataHash = createHash("sha256").update(Buffer.from(challenge, "utf8")).digest();
  const computedNonce = createHash("sha256")
    .update(Buffer.concat([authData, clientDataHash]))
    .digest();
  const nonce = options.nonceOverride ?? computedNonce;

  const leafValidity = options.leafValidity ?? {
    notBefore: daysFromNow(-1),
    notAfter: daysFromNow(90),
  };
  const leafDer = buildCertificate({
    subjectCN: "Test App Attest Leaf",
    issuerCN: "Test Attestation CA",
    subjectPublicKey: leaf.publicKey,
    signingKey: intermediate.privateKey,
    serialNumber: 3,
    notBefore: leafValidity.notBefore,
    notAfter: leafValidity.notAfter,
    extensions: options.omitNonceExtension
      ? []
      : [{ oid: "1.2.840.113635.100.8.2", value: appAttestNonceExtensionValue(nonce) }],
  });

  const x5c = options.x5cTooShort ? [leafDer] : [leafDer, intermediateDer];
  const attestationObject = buildAttestationObjectCbor({
    leafDer,
    intermediateDer,
    authData,
    x5c,
    ...(options.fmt !== undefined ? { fmt: options.fmt } : {}),
  });

  return {
    attestationBase64: attestationObject.toString("base64"),
    keyIdBase64,
    challenge,
    appId,
    trustedRootPem: trustedRoot.pem,
    leafPrivateKey: leaf.privateKey,
    leafPublicKeySpkiDer,
  };
}
