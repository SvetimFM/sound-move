/**
 * Verifies an App Attest attestation the way Apple documents ("Validating apps that connect to
 * your server") and ADR-0008 decides: the certificate chain up to the pinned Apple App
 * Attestation root, the nonce extension, the key id, the app id hash, a zero counter, and the
 * environment (`aaguid`). `verifyAttestation` is the only export routes call; everything else
 * here is its machinery.
 */
import { createHash, type KeyObject, X509Certificate } from "node:crypto";
import {
  CborError,
  type CborLimits,
  decodeCborDocument,
  expectArray,
  expectBytes,
  expectMap,
  expectString,
  skipCborItem,
} from "./cbor";
import {
  DerError,
  type DerLimits,
  DerTag,
  findCertificateExtension,
  isUniversal,
  readTLV,
} from "./der";

export type AttestationRejectionReason =
  | "malformed"
  | "chain_invalid"
  | "nonce_invalid"
  | "key_id_invalid"
  | "app_id_invalid"
  | "counter_invalid"
  | "environment_invalid"
  | "credential_id_invalid";

export class AttestationError extends Error {
  readonly reason: AttestationRejectionReason;
  constructor(reason: AttestationRejectionReason, message: string) {
    super(message);
    this.name = "AttestationError";
    this.reason = reason;
  }
}

export interface AttestationResult {
  /** The attested key's public key, as the SubjectPublicKeyInfo DER taken straight from the
   * credential certificate - this is what gets embedded (base64) in the refresh credential and
   * later used to verify an assertion's signature. */
  readonly publicKeySpkiDer: Buffer;
  /** The raw key id bytes (decoded from the request's base64 `keyId`) - already proven equal to
   * both `SHA256(publicKeySpkiDer)` and authData's `credentialId` by the time this is returned. */
  readonly keyId: Buffer;
  /** Which App Attest environment authData's `aaguid` matched (security review L2) - "production"
   * unless `allowDevelopment` was true and the development `aaguid` matched. Carried forward
   * into the refresh credential (`./credentials.ts`'s `RefreshCredentialPayload.env`) so a
   * later refresh can reject a development credential once development stops being allowed. */
  readonly environment: "production" | "development";
}

export interface VerifyAttestationOptions {
  /** `AuthAttestRequest.attestation` - base64 CBOR. */
  readonly attestationBase64: string;
  /** `AuthAttestRequest.keyId` - base64. */
  readonly keyIdBase64: string;
  /** The exact challenge string the client attested over (its UTF-8 bytes, hashed, are App
   * Attest's `clientDataHash`) - already verified fresh and unreplayed by the caller
   * (`./challenge.ts`) before this is ever called. */
  readonly challenge: string;
  /** `GATEWAY_APP_ID` (env.ts) - the app id whose hash authData's `rpIdHash` must match. */
  readonly appId: string;
  readonly allowDevelopment: boolean;
  /** The trust anchor to verify the chain against - `APPLE_APP_ATTEST_ROOT_PEM` in production;
   * parameterized so tests can verify against a CA chain they generate themselves (TestFlight
   * brief: "The verifier takes the trust anchor as a parameter"). */
  readonly trustedRootPem: string;
}

// Apple's own CBOR objects are small and flat (module doc comment, ./cbor.ts) - these limits are
// generous for a genuine attestation (a handful of certificates, each a couple of KB) while still
// bounding a hostile one well below anything that could meaningfully stress this process.
const CBOR_LIMITS: CborLimits = {
  maxDepth: 8,
  maxStringBytes: 8192,
  maxContainerItems: 16,
  maxTotalItems: 512,
};
const DER_LIMITS: DerLimits = { maxDepth: 16, maxLength: 8192 };

/** `1.2.840.113635.100.8.2` - Apple's App Attest nonce extension OID (Apple's own
 * documentation). */
const APPLE_NONCE_EXTENSION_OID = "1.2.840.113635.100.8.2";

const AUTH_DATA_FIXED_PREFIX_LENGTH = 37; // rpIdHash(32) + flags(1) + counter(4)
const AAGUID_LENGTH = 16;
const CREDENTIAL_ID_LENGTH_FIELD_LENGTH = 2;
const AUTH_DATA_ATTESTED_HEADER_LENGTH =
  AUTH_DATA_FIXED_PREFIX_LENGTH + AAGUID_LENGTH + CREDENTIAL_ID_LENGTH_FIELD_LENGTH; // 55

/** authData flags byte (WebAuthn/App Attest): bit 6 - "attested credential data included".
 * Security review H1: attestation authData always carries this, so it's checked explicitly
 * rather than assumed. */
const AUTH_DATA_FLAG_ATTESTED_CREDENTIAL_DATA = 0x40;
/** authData flags byte: bit 7 - "extension data included". When set, a CBOR-encoded extensions
 * map follows whatever fixed/COSE-key structure authData otherwise has (security review H1:
 * Apple's newer validationCategory/bundleVersion checks ride in here - see L6 in the PR's threat
 * model for why this gateway only makes room for them today without reading them). */
const AUTH_DATA_FLAG_EXTENSION_DATA = 0x80;

/** `aaguid` for a production attestation: the ASCII bytes of "appattest", zero-padded to 16
 * bytes (Apple's own documentation). Exported for tests that build their own authData. */
export const PRODUCTION_AAGUID = Buffer.concat([
  Buffer.from("appattest", "ascii"),
  Buffer.alloc(7),
]);
/** `aaguid` for a development-allowed attestation: the ASCII bytes of "appattestdevelop" -
 * exactly 16 bytes, no padding needed. */
export const DEVELOPMENT_AAGUID = Buffer.from("appattestdevelop", "ascii");

/**
 * The Apple App Attestation Root CA (public; Apple publishes it at
 * https://www.apple.com/certificateauthority/Apple_App_Attestation_Root_CA.pem). Pinned by a
 * SHA-256 fingerprint test (`app-attest.test.ts`) so an accidental edit to this constant - not a
 * runtime check, since this constant *is* the trust anchor a production verify call is given -
 * fails CI rather than silently narrowing or widening trust.
 */
export const APPLE_APP_ATTEST_ROOT_PEM = `-----BEGIN CERTIFICATE-----
MIICITCCAaegAwIBAgIQC/O+DvHN0uD7jG5yH2IXmDAKBggqhkjOPQQDAzBSMSYw
JAYDVQQDDB1BcHBsZSBBcHAgQXR0ZXN0YXRpb24gUm9vdCBDQTETMBEGA1UECgwK
QXBwbGUgSW5jLjETMBEGA1UECAwKQ2FsaWZvcm5pYTAeFw0yMDAzMTgxODMyNTNa
Fw00NTAzMTUwMDAwMDBaMFIxJjAkBgNVBAMMHUFwcGxlIEFwcCBBdHRlc3RhdGlv
biBSb290IENBMRMwEQYDVQQKDApBcHBsZSBJbmMuMRMwEQYDVQQIDApDYWxpZm9y
bmlhMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAERTHhmLW07ATaFQIEVwTtT4dyctdh
NbJhFs/Ii2FdCgAHGbpphY3+d8qjuDngIN3WVhQUBHAoMeQ/cLiP1sOUtgjqK9au
Yen1mMEvRq9Sk3Jm5X8U62H+xTD3FE9TgS41o0IwQDAPBgNVHRMBAf8EBTADAQH/
MB0GA1UdDgQWBBSskRBTM72+aEH/pwyp5frq5eWKoTAOBgNVHQ8BAf8EBAMCAQYw
CgYIKoZIzj0EAwMDaAAwZQIwQgFGnByvsiVbpTKwSga0kP0e8EeDS4+sQmTvb7vn
53O5+FRXgeLhpJ06ysC5PrOyAjEAp5U4xDgEgllF7En3VcE3iexZZtKeYnpqtijV
oyFraWVIyd/dganmrduC1bmTBGwD
-----END CERTIFICATE-----
`;

/** Fingerprinted and asserted against in `app-attest.test.ts` - see `APPLE_APP_ATTEST_ROOT_PEM`'s
 * own doc comment. */
export const APPLE_APP_ATTEST_ROOT_FINGERPRINT_SHA256 =
  "1C:B9:82:3B:A2:8B:A6:AD:2D:33:A0:06:94:1D:E2:AE:4F:51:3E:F1:D4:E8:31:B9:F7:E0:FA:7B:62:42:C9:32";

interface ParsedAuthenticatorData {
  readonly rpIdHash: Buffer;
  readonly counter: number;
  readonly aaguid: Buffer;
  readonly credentialId: Buffer;
}

/** authData's structure for an *attestation* (unlike an assertion's - `./assertion.ts` - this
 * always carries `attestedCredentialData`): rpIdHash(32) + flags(1) + counter(4) + aaguid(16) +
 * credentialIdLength(2) + credentialId(credentialIdLength) + a COSE-encoded public key (Apple's
 * doc: "Encoded key (77 bytes)" for P-256, but this never hardcodes that length - it walks the
 * real CBOR item instead) + an optional CBOR extensions map when the ED flag is set.
 *
 * Security review H1: this used to require the buffer to end exactly at `credentialId`, which
 * rejected every genuine attestation (whose authData always carries the COSE key, and may carry
 * extensions, after it). The checks below use the documented layout instead of assuming
 * anything past `credentialId` doesn't exist: the AT flag must be set (attestation authData
 * always carries attested credential data), the COSE key is walked with the bounded CBOR
 * decoder (`skipCborItem` - not `decodeCborDocument`, since a COSE_Key's map keys are small
 * integers, not text strings), extensions are walked the same way only when the ED flag is set,
 * and anything left over after that is rejected as malformed - still fail-closed, just no
 * longer closed over the wrong shape. */
function parseAttestedAuthenticatorData(authData: Buffer): ParsedAuthenticatorData {
  if (authData.length < AUTH_DATA_ATTESTED_HEADER_LENGTH) {
    throw new AttestationError(
      "malformed",
      "authData is shorter than the fixed attested-credential header",
    );
  }
  const rpIdHash = authData.subarray(0, 32);
  const flags = authData[32] as number;
  const counter = authData.readUInt32BE(33);
  const aaguid = authData.subarray(37, 37 + AAGUID_LENGTH);
  const credentialIdLength = authData.readUInt16BE(37 + AAGUID_LENGTH);
  const credentialIdEnd = AUTH_DATA_ATTESTED_HEADER_LENGTH + credentialIdLength;
  if (authData.length < credentialIdEnd) {
    throw new AttestationError(
      "malformed",
      `authData is shorter than its declared credentialId length (expected at least ${credentialIdEnd} bytes, got ${authData.length})`,
    );
  }
  const credentialId = authData.subarray(AUTH_DATA_ATTESTED_HEADER_LENGTH, credentialIdEnd);

  if ((flags & AUTH_DATA_FLAG_ATTESTED_CREDENTIAL_DATA) === 0) {
    throw new AttestationError(
      "malformed",
      "authData flags do not have the attested-credential-data (AT) bit set",
    );
  }

  let offset: number;
  try {
    offset = credentialIdEnd + skipCborItem(authData.subarray(credentialIdEnd), CBOR_LIMITS);
  } catch (error) {
    if (error instanceof CborError) {
      throw new AttestationError(
        "malformed",
        `authData's COSE public key is malformed: ${error.message}`,
      );
    }
    throw error;
  }

  if ((flags & AUTH_DATA_FLAG_EXTENSION_DATA) !== 0) {
    try {
      offset += skipCborItem(authData.subarray(offset), CBOR_LIMITS);
    } catch (error) {
      if (error instanceof CborError) {
        throw new AttestationError(
          "malformed",
          `authData's extensions are malformed: ${error.message}`,
        );
      }
      throw error;
    }
  }

  if (offset !== authData.length) {
    throw new AttestationError(
      "malformed",
      `authData has ${authData.length - offset} trailing byte(s) after its COSE key/extensions`,
    );
  }

  return { rpIdHash, counter, aaguid, credentialId };
}

/** Parses the CBOR attestation object and pulls out `fmt`, the two-or-more-entry `attStmt.x5c`
 * certificate chain, and `authData` - every structural check short of the cryptographic ones
 * (chain, nonce, key id, ...) that follow in `verifyAttestation`. */
function parseAttestationObject(attestationDer: Buffer): {
  leafDer: Buffer;
  intermediateDer: Buffer;
  authData: Buffer;
} {
  const document = decodeCborDocument(attestationDer, CBOR_LIMITS);
  const map = expectMap(document, "$");
  const fmt = expectString(map.fmt, "fmt");
  if (fmt !== "apple-appattest") {
    throw new AttestationError("malformed", `attestation fmt "${fmt}" is not "apple-appattest"`);
  }
  const attStmt = expectMap(map.attStmt, "attStmt");
  const x5c = expectArray(attStmt.x5c, "attStmt.x5c");
  if (x5c.length < 2) {
    throw new AttestationError(
      "malformed",
      `attStmt.x5c has ${x5c.length} certificate(s); need at least 2`,
    );
  }
  const leafDer = expectBytes(x5c[0], "attStmt.x5c[0]");
  const intermediateDer = expectBytes(x5c[1], "attStmt.x5c[1]");
  const authData = expectBytes(map.authData, "authData");
  return { leafDer, intermediateDer, authData };
}

/** Parses and cryptographically verifies the leaf -> intermediate -> trusted-root chain: every
 * certificate within its validity window, each link's issuer/signature checked with
 * `node:crypto`'s own `X509Certificate` (SECURITY_BAR 5: "Signature and certificate checks use
 * the platform APIs"). Returns the parsed leaf certificate (its raw DER is also needed
 * separately, to read the nonce extension `node:crypto` has no accessor for - see
 * `findCertificateExtension`). */
function verifyChain(
  leafDer: Buffer,
  intermediateDer: Buffer,
  trustedRootPem: string,
  now: Date,
): X509Certificate {
  let leaf: X509Certificate;
  let intermediate: X509Certificate;
  let root: X509Certificate;
  try {
    leaf = new X509Certificate(leafDer);
    intermediate = new X509Certificate(intermediateDer);
    root = new X509Certificate(Buffer.from(trustedRootPem, "utf8"));
  } catch (error) {
    throw new AttestationError(
      "chain_invalid",
      `certificate failed to parse: ${(error as Error).message}`,
    );
  }

  for (const cert of [leaf, intermediate, root]) {
    if (now < cert.validFromDate || now > cert.validToDate) {
      throw new AttestationError(
        "chain_invalid",
        "a certificate in the chain is outside its validity window",
      );
    }
  }

  try {
    if (!leaf.checkIssued(intermediate) || !leaf.verify(intermediate.publicKey)) {
      throw new AttestationError(
        "chain_invalid",
        "leaf certificate was not issued and signed by the intermediate",
      );
    }
    if (!intermediate.checkIssued(root) || !intermediate.verify(root.publicKey)) {
      throw new AttestationError(
        "chain_invalid",
        "intermediate certificate was not issued and signed by the trusted root",
      );
    }
  } catch (error) {
    if (error instanceof AttestationError) throw error;
    throw new AttestationError(
      "chain_invalid",
      `chain signature check failed: ${(error as Error).message}`,
    );
  }

  return leaf;
}

/** Reads the App Attest nonce extension (`1.2.840.113635.100.8.2`) off the leaf certificate and
 * checks it equals `SHA256(authData ‖ SHA256(challenge))` (ADR-0008). The extension's value is
 * `SEQUENCE { [1] EXPLICIT OCTET STRING }` (Apple's own documentation) - unwrapped here with
 * `./der.ts`'s generic `readTLV`, one level at a time, rather than a dedicated schema type, since
 * it's exactly two nested TLVs. */
function verifyNonceExtension(leafDer: Buffer, authData: Buffer, challenge: string): void {
  let extensionOctets: Buffer | null;
  try {
    extensionOctets = findCertificateExtension(leafDer, APPLE_NONCE_EXTENSION_OID, DER_LIMITS);
  } catch (error) {
    throw new AttestationError(
      "nonce_invalid",
      `failed to read the nonce extension: ${(error as Error).message}`,
    );
  }
  if (!extensionOctets) {
    throw new AttestationError(
      "nonce_invalid",
      "leaf certificate has no App Attest nonce extension",
    );
  }

  let actualNonce: Buffer;
  try {
    const { node: sequence, next: sequenceEnd } = readTLV(extensionOctets, 0, DER_LIMITS, 0);
    if (
      sequenceEnd !== extensionOctets.length ||
      !isUniversal(sequence, DerTag.sequence) ||
      !sequence.constructed
    ) {
      throw new DerError("nonce extension value is not a single SEQUENCE");
    }
    const { node: wrapper, next: wrapperEnd } = readTLV(sequence.content, 0, DER_LIMITS, 1);
    if (
      wrapperEnd !== sequence.content.length ||
      wrapper.tagClass !== "context" ||
      wrapper.tagNumber !== 1 ||
      !wrapper.constructed
    ) {
      throw new DerError("nonce extension's SEQUENCE does not hold a single [1] EXPLICIT wrapper");
    }
    const { node: octetString, next: octetStringEnd } = readTLV(wrapper.content, 0, DER_LIMITS, 2);
    if (
      octetStringEnd !== wrapper.content.length ||
      !isUniversal(octetString, DerTag.octetString)
    ) {
      throw new DerError("nonce extension's [1] wrapper does not hold a single OCTET STRING");
    }
    actualNonce = octetString.content;
  } catch (error) {
    throw new AttestationError(
      "nonce_invalid",
      `nonce extension is malformed: ${(error as Error).message}`,
    );
  }

  const clientDataHash = createHash("sha256").update(Buffer.from(challenge, "utf8")).digest();
  const expectedNonce = createHash("sha256")
    .update(Buffer.concat([authData, clientDataHash]))
    .digest();
  if (actualNonce.length !== expectedNonce.length || !actualNonce.equals(expectedNonce)) {
    throw new AttestationError(
      "nonce_invalid",
      "nonce extension does not match SHA256(authData || SHA256(challenge))",
    );
  }
}

/**
 * `SHA256(0x04 || X || Y)` - Apple's own key id derivation ("Validating apps that connect to
 * your server": "Create the SHA256 hash of the public key in credCert with X9.62 uncompressed
 * point format, and verify that it matches the key identifier from your app"). Security review
 * H2: this used to hash the public key's SPKI DER encoding (91 bytes for P-256) instead of the
 * X9.62 uncompressed point (65 bytes: a 0x04 tag byte plus the 32-byte X and Y coordinates) -
 * `DCAppAttestService` on the device always hashes the latter, so every genuine attestation
 * failed this check. Exported so test fixtures derive a keyId the exact same way this verifier
 * does, rather than reimplementing the computation themselves and risking both sides sharing the
 * same mistake (this is exactly how H2 escaped every existing test before this fix). */
export function computeKeyId(publicKey: KeyObject): Buffer {
  const jwk = publicKey.export({ format: "jwk" }) as {
    kty?: string;
    crv?: string;
    x?: string;
    y?: string;
  };
  if (jwk.kty !== "EC" || jwk.crv !== "P-256" || !jwk.x || !jwk.y) {
    throw new AttestationError(
      "key_id_invalid",
      `credential certificate public key is not a P-256 EC key (kty=${jwk.kty ?? "?"}, crv=${jwk.crv ?? "?"})`,
    );
  }
  const x = Buffer.from(jwk.x, "base64url");
  const y = Buffer.from(jwk.y, "base64url");
  if (x.length !== 32 || y.length !== 32) {
    throw new AttestationError(
      "key_id_invalid",
      `credential certificate public key's coordinates are not 32 bytes each (x=${x.length}, y=${y.length})`,
    );
  }
  return createHash("sha256")
    .update(Buffer.concat([Buffer.from([0x04]), x, y]))
    .digest();
}

/** Verifies one App Attest attestation end to end (ADR-0008's own checklist) and returns the
 * attested public key and key id. Every failure throws `AttestationError` with a reason that
 * names exactly which check failed (SECURITY_BAR 10 - the gateway logs this reason as a distinct
 * outcome code, never the attestation bytes themselves) - there is no path that returns a
 * partial or "probably fine" result. */
export function verifyAttestation(options: VerifyAttestationOptions): AttestationResult {
  const keyId = Buffer.from(options.keyIdBase64, "base64");
  if (keyId.length === 0) {
    throw new AttestationError("malformed", "keyId decodes to zero bytes");
  }

  let attestationDer: Buffer;
  let leafDer: Buffer;
  let intermediateDer: Buffer;
  let authData: Buffer;
  try {
    attestationDer = Buffer.from(options.attestationBase64, "base64");
    ({ leafDer, intermediateDer, authData } = parseAttestationObject(attestationDer));
  } catch (error) {
    if (error instanceof AttestationError) throw error;
    if (error instanceof CborError) {
      throw new AttestationError("malformed", `attestation CBOR is malformed: ${error.message}`);
    }
    throw new AttestationError(
      "malformed",
      `attestation object is malformed: ${(error as Error).message}`,
    );
  }

  let parsedAuthData: ParsedAuthenticatorData;
  try {
    parsedAuthData = parseAttestedAuthenticatorData(authData);
  } catch (error) {
    if (error instanceof AttestationError) throw error;
    throw new AttestationError("malformed", `authData is malformed: ${(error as Error).message}`);
  }

  const leafCert = verifyChain(leafDer, intermediateDer, options.trustedRootPem, new Date());
  verifyNonceExtension(leafDer, authData, options.challenge);

  const publicKeySpkiDer = leafCert.publicKey.export({ type: "spki", format: "der" }) as Buffer;
  const computedKeyId = computeKeyId(leafCert.publicKey);
  if (!computedKeyId.equals(keyId)) {
    throw new AttestationError(
      "key_id_invalid",
      "SHA256(0x04 || X || Y of the credential certificate public key) does not equal keyId",
    );
  }

  const expectedRpIdHash = createHash("sha256").update(Buffer.from(options.appId, "utf8")).digest();
  if (!parsedAuthData.rpIdHash.equals(expectedRpIdHash)) {
    throw new AttestationError("app_id_invalid", "authData rpIdHash does not equal SHA256(appId)");
  }

  if (parsedAuthData.counter !== 0) {
    throw new AttestationError(
      "counter_invalid",
      `authData counter is ${parsedAuthData.counter}, expected 0`,
    );
  }

  const isProduction = parsedAuthData.aaguid.equals(PRODUCTION_AAGUID);
  const isAllowedDevelopment =
    options.allowDevelopment && parsedAuthData.aaguid.equals(DEVELOPMENT_AAGUID);
  if (!isProduction && !isAllowedDevelopment) {
    throw new AttestationError(
      "environment_invalid",
      options.allowDevelopment
        ? "authData aaguid is neither the production nor the development App Attest environment"
        : "authData aaguid is not the production App Attest environment (development is not allowed)",
    );
  }

  if (!parsedAuthData.credentialId.equals(keyId)) {
    throw new AttestationError(
      "credential_id_invalid",
      "authData credentialId does not equal keyId",
    );
  }

  return { publicKeySpkiDer, keyId, environment: isProduction ? "production" : "development" };
}
